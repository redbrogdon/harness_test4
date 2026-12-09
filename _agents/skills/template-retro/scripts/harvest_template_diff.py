#!/usr/bin/env python3
"""Harvests feedback notes and _agents/ diffs from a cloned project repository.

Compares a cloned project's `_agents/` directory against the base starter
template's `_agents/` directory, extracts `docs/TEMPLATE_FEEDBACK.md` if
present, and flags potential project-name or absolute-path leaks before changes
are backported into the base template.
"""

from __future__ import annotations

import argparse
from dataclasses import asdict, dataclass
import difflib
import filecmp
import json
import re
import sys
from pathlib import Path

IGNORED_RELATIVE_PATHS: frozenset[str] = frozenset(
    {
        # Each initialized project enables its own stack-specific MCP plugins.
        "plugins.json",
        # Deleted alongside TEMPLATE_PLAN.md during kickoff-new-project in app clones.
        "scripts/harness_sandbox.py",
    }
)

IGNORED_PART_NAMES: frozenset[str] = frozenset(
    {
        "__pycache__",
        ".DS_Store",
        ".pytest_cache",
        ".ruff_cache",
    }
)

ABSOLUTE_HOME_PATTERN: re.Pattern[str] = re.compile(r"/(?:Users|home)/[A-Za-z0-9._-]+")


@dataclass(frozen=True)
class LeakWarning:
    """Represents a potential project-specific or machine-path leak in a file."""

    relative_path: str
    line_number: int
    reason: str
    snippet: str


@dataclass(frozen=True)
class HarvestReport:
    """Structured summary of upstreamable changes from a cloned project."""

    project_root: str
    template_root: str
    feedback_doc_path: str | None
    feedback_doc_content: str | None
    added_files: list[str]
    modified_files: list[str]
    removed_files: list[str]
    unified_diffs: dict[str, str]
    leak_warnings: list[LeakWarning]


def should_ignore_path(relative_path: Path) -> bool:
    """Returns True when an `_agents/` path is project-local or ephemeral cache.

    Args:
        relative_path: Path relative to the `_agents/` directory.

    Returns:
        True if the file should be excluded from template comparison.
    """
    posix_rel = relative_path.as_posix()
    if posix_rel in IGNORED_RELATIVE_PATHS:
        return True
    if relative_path.suffix in {".pyc", ".pyo"}:
        return True
    return any(part in IGNORED_PART_NAMES for part in relative_path.parts)


def collect_agents_files(agents_dir: Path) -> dict[str, Path]:
    """Collects non-ignored files under an `_agents/` directory.

    Args:
        agents_dir: Absolute path to an `_agents/` directory.

    Returns:
        Mapping of POSIX relative path strings to absolute `Path` objects.
    """
    if not agents_dir.is_dir():
        return {}

    collected: dict[str, Path] = {}
    for candidate in sorted(agents_dir.rglob("*")):
        if candidate.is_dir():
            continue
        rel = candidate.relative_to(agents_dir)
        if should_ignore_path(rel):
            continue
        collected[rel.as_posix()] = candidate
    return collected


def build_unified_diff(
    *,
    template_file: Path | None,
    project_file: Path,
    relative_path: str,
) -> str:
    """Generates a unified diff from template baseline to cloned project file.

    Args:
        template_file: Baseline file in the template repo, or None if newly added.
        project_file: Updated or newly created file in the cloned project.
        relative_path: Path relative to `_agents/` for diff headers.

    Returns:
        Unified diff text, or a binary notice if UTF-8 decoding fails.
    """
    try:
        project_lines = project_file.read_text(encoding="utf-8").splitlines(keepends=True)
        template_lines = (
            template_file.read_text(encoding="utf-8").splitlines(keepends=True)
            if template_file is not None
            else []
        )
    except UnicodeDecodeError:
        return f"Binary file _agents/{relative_path} differs\n"

    from_label = f"template/_agents/{relative_path}" if template_file else "/dev/null"
    to_label = f"project/_agents/{relative_path}"
    diff_iter = difflib.unified_diff(
        template_lines,
        project_lines,
        fromfile=from_label,
        tofile=to_label,
    )
    return "".join(diff_iter)


def scan_file_for_leaks(
    *,
    file_path: Path,
    relative_path: str,
    project_slug: str,
    skip_slug_check: bool = False,
) -> list[LeakWarning]:
    """Scans a candidate `_agents/` file for hardcoded paths or project slugs.

    Args:
        file_path: Absolute path to the candidate file in the cloned project.
        relative_path: Path relative to `_agents/` for reporting.
        project_slug: Directory name of the cloned project to check for leaks.
        skip_slug_check: True when self-testing the base harness repository itself.

    Returns:
        List of `LeakWarning` entries found in the file.
    """
    try:
        lines = file_path.read_text(encoding="utf-8").splitlines()
    except UnicodeDecodeError:
        return []

    warnings: list[LeakWarning] = []
    normalized_slug = project_slug.lower()
    slug_pattern: re.Pattern[str] | None = None
    if not skip_slug_check and len(normalized_slug) >= 4:
        slug_pattern = re.compile(
            rf"(?<![A-Za-z0-9]){re.escape(normalized_slug)}(?![A-Za-z0-9])",
            re.IGNORECASE,
        )

    for idx, line in enumerate(lines, start=1):
        if ABSOLUTE_HOME_PATTERN.search(line):
            warnings.append(
                LeakWarning(
                    relative_path=f"_agents/{relative_path}",
                    line_number=idx,
                    reason="Hardcoded user home path",
                    snippet=line.strip()[:120],
                )
            )
        if slug_pattern is not None and slug_pattern.search(line):
            warnings.append(
                LeakWarning(
                    relative_path=f"_agents/{relative_path}",
                    line_number=idx,
                    reason=f"References project name '{project_slug}'",
                    snippet=line.strip()[:120],
                )
            )
    return warnings


def build_harvest_report(
    *,
    project_root: Path,
    template_root: Path,
    include_diffs: bool,
) -> HarvestReport:
    """Compares a cloned project against the base harness and builds a report.

    Args:
        project_root: Root directory of the cloned project repository.
        template_root: Root directory of the base harness repository.
        include_diffs: Whether to compute unified text diffs for added/modified files.

    Returns:
        Populated `HarvestReport` instance.

    Raises:
        FileNotFoundError: If `project_root` or `template_root/_agents` is missing.
    """
    if not project_root.is_dir():
        raise FileNotFoundError(f"Project directory does not exist: {project_root}")

    template_agents = template_root / "_agents"
    if not template_agents.is_dir():
        raise FileNotFoundError(f"Template _agents/ directory missing: {template_agents}")

    feedback_file = project_root / "docs" / "TEMPLATE_FEEDBACK.md"
    feedback_path_str = str(feedback_file) if feedback_file.is_file() else None
    feedback_content = (
        feedback_file.read_text(encoding="utf-8") if feedback_file.is_file() else None
    )

    template_files = collect_agents_files(template_agents)
    project_files = collect_agents_files(project_root / "_agents")

    added = sorted(set(project_files) - set(template_files))
    removed = sorted(set(template_files) - set(project_files))
    modified = sorted(
        rel
        for rel in (set(project_files) & set(template_files))
        if not filecmp.cmp(template_files[rel], project_files[rel], shallow=False)
    )

    diffs: dict[str, str] = {}
    leaks: list[LeakWarning] = []
    project_slug = project_root.name
    skip_slug_check = (
        project_root.resolve() == template_root.resolve()
        or project_slug.lower() == template_root.name.lower()
    )

    for rel in added:
        leaks.extend(
            scan_file_for_leaks(
                file_path=project_files[rel],
                relative_path=rel,
                project_slug=project_slug,
                skip_slug_check=skip_slug_check,
            )
        )
        if include_diffs:
            diffs[rel] = build_unified_diff(
                template_file=None,
                project_file=project_files[rel],
                relative_path=rel,
            )

    for rel in modified:
        leaks.extend(
            scan_file_for_leaks(
                file_path=project_files[rel],
                relative_path=rel,
                project_slug=project_slug,
                skip_slug_check=skip_slug_check,
            )
        )
        if include_diffs:
            diffs[rel] = build_unified_diff(
                template_file=template_files[rel],
                project_file=project_files[rel],
                relative_path=rel,
            )

    return HarvestReport(
        project_root=str(project_root),
        template_root=str(template_root),
        feedback_doc_path=feedback_path_str,
        feedback_doc_content=feedback_content,
        added_files=added,
        modified_files=modified,
        removed_files=removed,
        unified_diffs=diffs,
        leak_warnings=leaks,
    )


def format_markdown_report(report: HarvestReport) -> str:
    """Formats a `HarvestReport` into human- and agent-readable Markdown.

    Args:
        report: Completed harvest report.

    Returns:
        Formatted Markdown report string.
    """
    lines: list[str] = [
        "# Template Harvest Report",
        f"- **Source Project:** `{report.project_root}`",
        f"- **Target Template:** `{report.template_root}`",
        "",
        "## 1. `_agents/` Directory Delta",
        f"- **Added in project ({len(report.added_files)}):** "
        + (", ".join(f"`_agents/{p}`" for p in report.added_files) or "None"),
        f"- **Modified in project ({len(report.modified_files)}):** "
        + (", ".join(f"`_agents/{p}`" for p in report.modified_files) or "None"),
        f"- **Removed in project ({len(report.removed_files)}):** "
        + (", ".join(f"`_agents/{p}`" for p in report.removed_files) or "None"),
        "",
    ]

    if report.leak_warnings:
        lines.append("## 2. Sanitization Warnings (Strip Before Upstreaming)")
        for warning in report.leak_warnings:
            lines.append(
                f"- `{warning.relative_path}:{warning.line_number}` — "
                f"**{warning.reason}**: `{warning.snippet}`"
            )
        lines.append("")
    else:
        lines.extend(
            [
                "## 2. Sanitization Warnings",
                "- Zero hardcoded paths or project-slug leaks detected in changed `_agents/` files.",
                "",
            ]
        )

    lines.append("## 3. Captured `docs/TEMPLATE_FEEDBACK.md`")
    if report.feedback_doc_content:
        lines.extend(["", report.feedback_doc_content.rstrip(), ""])
    else:
        lines.extend(["- No `docs/TEMPLATE_FEEDBACK.md` file found in source project.", ""])

    if report.unified_diffs:
        lines.append("## 4. Unified `_agents/` Diffs")
        for rel, diff_text in report.unified_diffs.items():
            lines.extend(
                [
                    f"### `_agents/{rel}`",
                    "```diff",
                    diff_text.rstrip(),
                    "```",
                    "",
                ]
            )

    return "\n".join(lines)


def parse_args(argv: list[str]) -> argparse.Namespace:
    """Parses CLI arguments for the template diff harvester.

    Args:
        argv: Command-line arguments excluding the program name.

    Returns:
        Parsed `argparse.Namespace`.
    """
    default_template_root = Path(__file__).resolve().parents[4]
    parser = argparse.ArgumentParser(
        description="Harvest docs/TEMPLATE_FEEDBACK.md and _agents/ diffs from a cloned project."
    )
    parser.add_argument(
        "--project",
        required=True,
        type=Path,
        help="Path to the cloned project repository to harvest improvements from.",
    )
    parser.add_argument(
        "--template-root",
        type=Path,
        default=default_template_root,
        help="Path to the base starter template root (defaults to current repo root).",
    )
    parser.add_argument(
        "--show-diffs",
        action="store_true",
        help="Include unified diffs for added and modified _agents/ files.",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        dest="as_json",
        help="Emit machine-readable JSON output instead of Markdown.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint for harvesting template improvements.

    Args:
        argv: Optional argument list override for testing.

    Returns:
        Process exit code (`0` on success, `1` on invalid paths).
    """
    args = parse_args(argv if argv is not None else sys.argv[1:])
    try:
        report = build_harvest_report(
            project_root=args.project.expanduser().resolve(),
            template_root=args.template_root.expanduser().resolve(),
            include_diffs=bool(args.show_diffs),
        )
    except FileNotFoundError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    if args.as_json:
        print(json.dumps(asdict(report), indent=2))
        return 0

    print(format_markdown_report(report))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
