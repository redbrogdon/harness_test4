#!/usr/bin/env python3
"""Polyglot two-speed workspace verification runner.

Discovers subprojects across `apps/`, `packages/`, `services/`, `agents/`, and
`firebase/`, then executes stack-specific formatting, static analysis, and test
commands in either `local` (iterative) or `strict` (Gate 3 / CI) mode.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from enum import Enum
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time


class VerifyMode(str, Enum):
    """Verification strictness level."""

    LOCAL = "local"
    STRICT = "strict"


class CheckStatus(str, Enum):
    """Outcome of a single verification step."""

    PASS = "PASS"
    WARN = "WARN"
    FAIL = "FAIL"
    SKIP = "SKIP"


class StackKind(str, Enum):
    """Supported monorepo subproject stacks."""

    FLUTTER = "flutter"
    DART = "dart"
    REACT_NODE = "react-node"
    PYTHON = "python"
    ADK_PYTHON = "adk-python"
    GO = "go"
    FIREBASE = "firebase"
    WORKSPACE = "workspace"
    HARNESS = "harness"


@dataclass(frozen=True)
class Subproject:
    """Discovered workspace component directory and its detected stack."""

    rel_path: str
    abs_path: Path
    stack: StackKind


@dataclass(frozen=True)
class CheckResult:
    """Recorded execution outcome for a single check."""

    target: str
    stack: StackKind
    check_name: str
    status: CheckStatus
    duration_sec: float
    note: str
    details: str = ""


_SECRET_FILE_PATTERNS: tuple[re.Pattern[str], ...] = (
    re.compile(r"^\.env(\..+)?$"),
    re.compile(r".*-firebase-adminsdk-.*\.json$"),
    re.compile(r"^service-account.*\.json$"),
)
_ALLOWED_ENV_TEMPLATES: frozenset[str] = frozenset(
    {
        ".env.example",
        ".env.sample",
        ".env.template",
        ".env.development",
        ".env.test",
    }
)
_BARE_TODO_PATTERN: re.Pattern[str] = re.compile(
    r"(?://|#)\s*TODO(?!\s*\([^)]+\))\b"
)
_IGNORED_SCAN_DIRS: frozenset[str] = frozenset(
    {
        ".git",
        ".dart_tool",
        ".next",
        ".swarm",
        ".venv",
        "__pycache__",
        "build",
        "coverage",
        "dist",
        "node_modules",
        "scratch",
        "vendor",
    }
)
_SOURCE_EXTENSIONS: frozenset[str] = frozenset(
    {".dart", ".ts", ".tsx", ".js", ".jsx", ".mjs", ".py", ".go", ".rules"}
)
_AI_SCAN_MANIFESTS: frozenset[str] = frozenset(
    {"pubspec.yaml", "pyproject.toml", "requirements.txt", "package.json"}
)
_DEPRECATED_AI_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("google-generativeai", re.compile(r"\bgoogle[-.]generativeai\b")),
    (
        "vertexai.generative_models",
        re.compile(r"\bvertexai\.(?:preview\.)?generative_models\b"),
    ),
    ("google_generative_ai", re.compile(r"\bgoogle_generative_ai\b")),
    ("firebase_vertexai", re.compile(r"\bfirebase_vertexai\b")),
    ("@google/generative-ai", re.compile(r"@google/generative-ai\b")),
    ("firebase/vertexai", re.compile(r"['\"]firebase/vertexai['\"]")),
    (
        "retired gemini-1.x/pro",
        re.compile(r"\bgemini-(?:1\.[05](?:-[A-Za-z0-9._-]+)?|pro(?:-vision)?)\b"),
    ),
)


def resolve_workspace_root(explicit_root: str | None) -> Path:
    """Resolve the repository root directory from CLI flag or script path."""
    if explicit_root:
        return Path(explicit_root).resolve()
    # Located at _agents/skills/verify-codebase/scripts/verify_workspace.py
    script_path = Path(__file__).resolve()
    if len(script_path.parents) >= 5 and script_path.parents[3].name == "_agents":
        return script_path.parents[4]
    return Path.cwd().resolve()


def is_flutter_pubspec(pubspec_path: Path) -> bool:
    """Return True if a pubspec.yaml declares a dependency on the Flutter SDK."""
    if not pubspec_path.is_file():
        return False
    content = pubspec_path.read_text(encoding="utf-8", errors="replace")
    return bool(re.search(r"^\s*flutter\s*:", content, re.MULTILINE))


def detect_subproject_stack(category: str, directory: Path) -> StackKind | None:
    """Identify the technology stack of a candidate subproject directory."""
    pubspec = directory / "pubspec.yaml"
    package_json = directory / "package.json"
    pyproject = directory / "pyproject.toml"
    requirements = directory / "requirements.txt"
    go_mod = directory / "go.mod"

    if category == "agents":
        if pyproject.is_file() or requirements.is_file():
            return StackKind.ADK_PYTHON
        return None

    if pubspec.is_file():
        if is_flutter_pubspec(pubspec):
            return StackKind.FLUTTER
        return StackKind.DART

    if pyproject.is_file():
        return StackKind.PYTHON

    if go_mod.is_file():
        return StackKind.GO

    if package_json.is_file():
        return StackKind.REACT_NODE

    return None


def matches_only_filters(rel_path: str, only_filters: list[str]) -> bool:
    """Return True when no filter is set or `rel_path` overlaps an `--only` filter."""
    if not only_filters:
        return True
    normalized = rel_path.strip("/")
    for raw_filter in only_filters:
        cleaned = raw_filter.strip().strip("/")
        if not cleaned:
            continue
        if (
            normalized == cleaned
            or normalized.startswith(f"{cleaned}/")
            or cleaned.startswith(f"{normalized}/")
        ):
            return True
    return False


def discover_subprojects(
    root: Path,
    only_filters: list[str],
) -> list[Subproject]:
    """Scan standard monorepo component directories and return active subprojects."""
    discovered: list[Subproject] = []

    for category in ("apps", "packages", "services", "agents"):
        parent = root / category
        if not parent.is_dir():
            continue
        for child in sorted(parent.iterdir()):
            if not child.is_dir() or child.name.startswith("."):
                continue
            rel_path = f"{category}/{child.name}"
            if not matches_only_filters(rel_path, only_filters):
                continue
            stack = detect_subproject_stack(category, child)
            if stack is not None:
                discovered.append(
                    Subproject(rel_path=rel_path, abs_path=child, stack=stack)
                )

    firebase_dir = root / "firebase"
    if firebase_dir.is_dir() and matches_only_filters("firebase", only_filters):
        has_firebase_files = any(
            (firebase_dir / marker).exists()
            for marker in (
                "firebase.json",
                "firestore.rules",
                "storage.rules",
                "package.json",
            )
        )
        if has_firebase_files:
            discovered.append(
                Subproject(
                    rel_path="firebase",
                    abs_path=firebase_dir,
                    stack=StackKind.FIREBASE,
                )
            )

    return discovered


def run_process(
    command: list[str],
    cwd: Path,
    *,
    allow_nonzero_as_warn: bool = False,
) -> tuple[CheckStatus, float, str, str]:
    """Execute a subprocess command and return status, duration, summary, and details."""
    binary = command[0]
    if shutil.which(binary) is None:
        return (
            CheckStatus.FAIL,
            0.0,
            f"Required CLI '{binary}' not found on PATH",
            "",
        )

    start = time.monotonic()
    completed = subprocess.run(
        command,
        cwd=str(cwd),
        capture_output=True,
        text=True,
        check=False,
    )
    elapsed = time.monotonic() - start

    if completed.returncode == 0:
        return (CheckStatus.PASS, elapsed, first_meaningful_line(completed.stdout), "")

    combined = f"{completed.stdout}\n{completed.stderr}".strip()
    summary = first_meaningful_line(combined) or f"Exit code {completed.returncode}"
    status = CheckStatus.WARN if allow_nonzero_as_warn else CheckStatus.FAIL
    return (status, elapsed, summary, combined)


def run_process_check(
    *,
    target: str,
    stack: StackKind,
    check_name: str,
    command: list[str],
    cwd: Path,
    allow_nonzero_as_warn: bool = False,
) -> CheckResult:
    """Run `command` in `cwd` and build a `CheckResult` with failure diagnostics."""
    status, elapsed, note, details = run_process(
        command,
        cwd,
        allow_nonzero_as_warn=allow_nonzero_as_warn,
    )
    return CheckResult(
        target=target,
        stack=stack,
        check_name=check_name,
        status=status,
        duration_sec=elapsed,
        note=note,
        details=details,
    )


def first_meaningful_line(output: str) -> str:
    """Extract a concise, single-line diagnostic from command output."""
    lines = [line.strip() for line in output.splitlines() if line.strip()]
    if not lines:
        return "ok"
    chosen = lines[-1] if len(lines) > 1 else lines[0]
    if len(chosen) > 78:
        return f"{chosen[:75]}..."
    return chosen


def has_tests_in_dir(directory: Path, test_folder: str = "test") -> bool:
    """Return True if a test directory exists and contains at least one file."""
    candidate = directory / test_folder
    if not candidate.is_dir():
        return False
    return any(path.is_file() for path in candidate.rglob("*"))


_UNGUARDED_WEB_INCOMPATIBLE_IMPORT: re.Pattern[str] = re.compile(
    r"^\s*import\s+['\"]dart:(?:io|html|ffi)['\"]\s*(?:as\s+\w+\s*)?;"
)
_FLUTTER_BUILD_HELPER_RE: re.Pattern[str] = re.compile(
    r"^\s*(?:@override\s+)?Widget\s+_build[A-Za-z0-9_]*\s*\("
)
_DOMAIN_UI_IMPORT_RE: re.Pattern[str] = re.compile(
    r"^\s*import\s+['\"]package:(?:"
    r"flutter/(?:material|widgets|cupertino|rendering|painting|services|gestures|scheduler)\.dart"
    r"|material_ui/)"
)
_DEPRECATED_MATERIAL_IMPORT_RE: re.Pattern[str] = re.compile(
    r"^\s*import\s+['\"]package:flutter/material\.dart['\"]"
)
_RAW_HEX_COLOR_RE: re.Pattern[str] = re.compile(r"\bColor\(\s*0[xX][0-9a-fA-F]+\s*\)")
_DART_IMPORT_EXPORT_RE: re.Pattern[str] = re.compile(
    r"^\s*(?:import|export)\s+['\"]([^'\"]+)['\"]"
)
_PUBSPEC_NAME_RE: re.Pattern[str] = re.compile(
    r"^\s*name\s*:\s*([A-Za-z0-9_]+)\s*$",
    re.MULTILINE,
)
_SHARED_UI_DIRS: frozenset[str] = frozenset({"core", "shared"})
_DRAFT_SPEC_STATUS_RE: re.Pattern[str] = re.compile(
    r"^\s*[-*]?\s*\*\*Status:\*\*.*?(?:Draft|In Progress|WIP)\b",
    re.IGNORECASE | re.MULTILINE,
)
_SPEC_TBD_RE: re.Pattern[str] = re.compile(r"\b(?:TBD|TODO)\b")


def strip_dart_comments_and_strings(source: str) -> str:
    """Replace Dart comments and string literals with spaces while preserving newlines."""
    out: list[str] = []
    idx = 0
    length = len(source)

    while idx < length:
        char = source[idx]
        nxt = source[idx + 1] if idx + 1 < length else ""

        # Line comment `// ...`
        if char == "/" and nxt == "/":
            idx += 2
            while idx < length and source[idx] != "\n":
                idx += 1
            continue

        # Block comment `/* ... */` (supports Dart nested block comments)
        if char == "/" and nxt == "*":
            depth = 1
            idx += 2
            while idx < length and depth > 0:
                if source[idx] == "\n":
                    out.append("\n")
                    idx += 1
                    continue
                if source[idx : idx + 2] == "/*":
                    depth += 1
                    idx += 2
                    continue
                if source[idx : idx + 2] == "*/":
                    depth -= 1
                    idx += 2
                    continue
                idx += 1
            out.append(" ")
            continue

        # Raw or standard single/triple-quoted string literals
        is_raw = char == "r" and nxt in ("'", '"')
        if is_raw or char in ("'", '"'):
            quote_start = idx + 1 if is_raw else idx
            quote = source[quote_start]
            is_triple = source[quote_start : quote_start + 3] == quote * 3
            delim = quote * 3 if is_triple else quote
            idx = quote_start + len(delim)
            out.append(" ")
            while idx < length:
                if source[idx] == "\n":
                    out.append("\n")
                    idx += 1
                    continue
                if not is_raw and source[idx] == "\\":
                    idx += 2
                    continue
                if source[idx : idx + len(delim)] == delim:
                    idx += len(delim)
                    break
                idx += 1
            out.append(" ")
            continue

        out.append(char)
        idx += 1

    return "".join(out)


def find_nested_ternaries_in_dart(source: str) -> list[int]:
    """Return 1-based line numbers where nested Dart ternary expressions appear."""
    cleaned = strip_dart_comments_and_strings(source)
    nested_lines: list[int] = []
    # Each stack item tracks `[bracket_depth, seen_colon]` for an open ternary.
    ternary_stack: list[list[object]] = []
    depth = 0
    line_no = 1
    length = len(cleaned)

    for idx, char in enumerate(cleaned):
        if char == "\n":
            line_no += 1
            continue

        if char in "([{":
            depth += 1
            continue

        if char in ")]}":
            while ternary_stack:
                top_depth = int(ternary_stack[-1][0])
                seen_colon = bool(ternary_stack[-1][1])
                if top_depth > depth or (top_depth == depth and seen_colon):
                    ternary_stack.pop()
                else:
                    break
            depth = max(0, depth - 1)
            continue

        if char == ";":
            while ternary_stack and int(ternary_stack[-1][0]) >= depth:
                ternary_stack.pop()
            continue

        if char == ",":
            while (
                ternary_stack
                and int(ternary_stack[-1][0]) == depth
                and bool(ternary_stack[-1][1])
            ):
                ternary_stack.pop()
            continue

        if char == ":":
            if (
                ternary_stack
                and int(ternary_stack[-1][0]) == depth
                and not bool(ternary_stack[-1][1])
            ):
                ternary_stack[-1][1] = True
            continue

        if char == "?":
            prev_char = cleaned[idx - 1] if idx > 0 else ""
            next_char = cleaned[idx + 1] if idx + 1 < length else ""
            # Formatted Dart ternaries have whitespace on both sides of `?`,
            # cleanly excluding nullable types (`String?`), null-aware operators
            # (`?.`, `??`, `?[`), and null-aware collection elements (`[?x]`).
            if not (prev_char.isspace() and next_char.isspace()):
                continue
            if ternary_stack and line_no not in nested_lines:
                nested_lines.append(line_no)
            ternary_stack.append([depth, False])

    return nested_lines


def scan_flutter_web_imports_in_file(
    dart_file: Path,
    *,
    app_dir: Path,
) -> list[str]:
    """Return `rel:line` entries for unguarded Web-breaking imports in one Dart file."""
    try:
        lines = dart_file.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return []
    rel = dart_file.relative_to(app_dir).as_posix()
    offenders: list[str] = []
    for line_no, line in enumerate(lines, start=1):
        if _UNGUARDED_WEB_INCOMPATIBLE_IMPORT.match(line):
            offenders.append(f"{rel}:{line_no}")
    return offenders


def read_dart_package_name(app_dir: Path) -> str | None:
    """Extract the `name:` field from `pubspec.yaml`, or return None."""
    pubspec_path = app_dir / "pubspec.yaml"
    if not pubspec_path.is_file():
        return None
    text = pubspec_path.read_text(encoding="utf-8", errors="replace")
    match = _PUBSPEC_NAME_RE.search(text)
    return match.group(1) if match else None


def resolve_local_dart_import(
    uri: str,
    *,
    source_file: Path,
    app_dir: Path,
    package_name: str | None,
) -> Path | None:
    """Resolve a local `lib/` Dart import/export URI to a file path inside `app_dir/lib`."""
    if not uri or uri.startswith("dart:"):
        return None
    lib_dir = (app_dir / "lib").resolve(strict=False)
    if uri.startswith("package:"):
        if not package_name:
            return None
        prefix = f"package:{package_name}/"
        if not uri.startswith(prefix):
            return None
        candidate = (lib_dir / uri.removeprefix(prefix)).resolve(strict=False)
    else:
        candidate = (source_file.parent / uri).resolve(strict=False)

    try:
        candidate.relative_to(lib_dir)
    except ValueError:
        return None
    return candidate


def _ui_slice_name(rel_from_app: str) -> str | None:
    """Return `<slice>` for `lib/ui/<slice>/...` paths, or None."""
    parts = Path(rel_from_app).parts
    if len(parts) >= 3 and parts[0] == "lib" and parts[1] == "ui":
        return parts[2]
    return None


def scan_flutter_dart_file(
    dart_file: Path,
    *,
    app_dir: Path,
    uses_material_ui: bool,
    has_design_system: bool,
    package_name: str | None = None,
) -> list[str]:
    """Scan one Flutter `lib/` Dart file for deterministic craftsmanship violations."""
    try:
        source = dart_file.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return []

    rel = dart_file.relative_to(app_dir).as_posix()
    cleaned = strip_dart_comments_and_strings(source)
    is_domain = rel.startswith("lib/domain/")
    is_feature_ui = rel.startswith("lib/ui/") and not rel.startswith("lib/ui/core/themes/")
    source_ui_slice = _ui_slice_name(rel)
    resolved_pkg = package_name if package_name is not None else read_dart_package_name(app_dir)
    resolved_app_dir = app_dir.resolve(strict=False)
    issues: list[str] = []

    for line_no, raw_line in enumerate(source.splitlines(), start=1):
        stripped = raw_line.strip()
        if not stripped or stripped.startswith("//"):
            continue
        if _FLUTTER_BUILD_HELPER_RE.match(raw_line):
            issues.append(f"{rel}:{line_no} (Widget _build*() helper banned; use StatelessWidget)")
        if is_domain and _DOMAIN_UI_IMPORT_RE.match(raw_line):
            issues.append(f"{rel}:{line_no} (Flutter/UI import forbidden inside lib/domain/)")
        if uses_material_ui and _DEPRECATED_MATERIAL_IMPORT_RE.match(raw_line):
            issues.append(f"{rel}:{line_no} (use package:material_ui/material_ui.dart)")

        if source_ui_slice is not None:
            imp_match = _DART_IMPORT_EXPORT_RE.match(raw_line)
            if imp_match:
                target_path = resolve_local_dart_import(
                    imp_match.group(1),
                    source_file=dart_file.resolve(strict=False),
                    app_dir=resolved_app_dir,
                    package_name=resolved_pkg,
                )
                if target_path is not None:
                    target_rel = target_path.relative_to(resolved_app_dir).as_posix()
                    target_slice = _ui_slice_name(target_rel)
                    if (
                        target_slice is not None
                        and target_slice != source_ui_slice
                        and target_slice not in _SHARED_UI_DIRS
                    ):
                        if source_ui_slice in _SHARED_UI_DIRS:
                            issues.append(
                                f"{rel}:{line_no} (lib/ui/{source_ui_slice}/ must not import "
                                f"feature slice 'lib/ui/{target_slice}/')"
                            )
                        else:
                            issues.append(
                                f"{rel}:{line_no} (cross-feature UI import 'lib/ui/{target_slice}/' "
                                "banned; move shared widgets to lib/ui/shared/, use widget slots, "
                                "or inject navigation callbacks)"
                            )

    if has_design_system and is_feature_ui:
        for line_no, clean_line in enumerate(cleaned.splitlines(), start=1):
            if _RAW_HEX_COLOR_RE.search(clean_line):
                issues.append(
                    f"{rel}:{line_no} (raw Color(0x...) outside lib/ui/core/themes/)"
                )

    for nested_line in find_nested_ternaries_in_dart(source):
        issues.append(f"{rel}:{nested_line} (nested ternary expression banned)")

    return issues


def find_dart_import_cycles(app_dir: Path, *, package_name: str | None = None) -> list[str]:
    """Detect circular `import`/`export` dependencies across `app_dir/lib/**/*.dart`."""
    lib_dir = (app_dir / "lib").resolve(strict=False)
    if not lib_dir.is_dir():
        return []

    resolved_app_dir = app_dir.resolve(strict=False)
    resolved_pkg = package_name if package_name is not None else read_dart_package_name(app_dir)
    all_files = sorted(p.resolve(strict=False) for p in lib_dir.rglob("*.dart"))
    known_files = set(all_files)
    adjacency: dict[Path, list[Path]] = {}

    for dart_file in all_files:
        try:
            lines = dart_file.read_text(encoding="utf-8", errors="replace").splitlines()
        except OSError:
            continue
        neighbors: list[Path] = []
        for raw_line in lines:
            stripped = raw_line.strip()
            if not stripped or stripped.startswith("//"):
                continue
            imp_match = _DART_IMPORT_EXPORT_RE.match(raw_line)
            if not imp_match:
                continue
            target = resolve_local_dart_import(
                imp_match.group(1),
                source_file=dart_file,
                app_dir=resolved_app_dir,
                package_name=resolved_pkg,
            )
            if target is not None and target in known_files and target not in neighbors:
                neighbors.append(target)
        adjacency[dart_file] = neighbors

    # 3-color DFS: 0 = unvisited, 1 = on active stack, 2 = finished.
    state: dict[Path, int] = {node: 0 for node in all_files}
    stack: list[Path] = []
    stack_pos: dict[Path, int] = {}
    reported_keys: set[tuple[str, ...]] = set()
    cycles: list[str] = []

    def dfs(node: Path) -> None:
        state[node] = 1
        stack_pos[node] = len(stack)
        stack.append(node)
        for nxt in adjacency.get(node, ()):
            nxt_state = state.get(nxt, 0)
            if nxt_state == 0:
                dfs(nxt)
            elif nxt_state == 1:
                cycle_nodes = stack[stack_pos[nxt] :]
                rels = [p.relative_to(resolved_app_dir).as_posix() for p in cycle_nodes]
                # Canonicalize rotation so each cycle is reported once.
                min_idx = min(range(len(rels)), key=rels.__getitem__)
                canonical = tuple(rels[min_idx:] + rels[:min_idx])
                if canonical not in reported_keys:
                    reported_keys.add(canonical)
                    chain = " -> ".join([*canonical, canonical[0]])
                    cycles.append(f"circular import: {chain}")
        stack.pop()
        stack_pos.pop(node, None)
        state[node] = 2

    for node in all_files:
        if state[node] == 0:
            dfs(node)

    return cycles


def check_flutter_craftsmanship(
    app_dir: Path,
    root: Path,
    mode: VerifyMode,
) -> tuple[CheckStatus, float, str, str]:
    """Mechanically enforce deterministic Flutter craftsmanship and layer rules."""
    start = time.monotonic()
    lib_dir = app_dir / "lib"
    if not lib_dir.is_dir():
        return (CheckStatus.SKIP, 0.0, "No lib/ directory found", "")

    pubspec_path = app_dir / "pubspec.yaml"
    pubspec_text = (
        pubspec_path.read_text(encoding="utf-8", errors="replace")
        if pubspec_path.is_file()
        else ""
    )
    uses_material_ui = bool(re.search(r"^\s*material_ui\s*:", pubspec_text, re.MULTILINE))
    has_design_system = (root / "docs" / "design-system.md").is_file()
    package_name = read_dart_package_name(app_dir)

    issues: list[str] = []
    for dart_file in sorted(lib_dir.rglob("*.dart")):
        issues.extend(
            scan_flutter_dart_file(
                dart_file,
                app_dir=app_dir,
                uses_material_ui=uses_material_ui,
                has_design_system=has_design_system,
                package_name=package_name,
            )
        )

    issues.extend(find_dart_import_cycles(app_dir, package_name=package_name))

    elapsed = time.monotonic() - start
    if issues:
        status = CheckStatus.FAIL if mode == VerifyMode.STRICT else CheckStatus.WARN
        return (
            status,
            elapsed,
            f"{len(issues)} craftsmanship violation(s): {issues[0]}",
            "\n".join(issues),
        )
    return (
        CheckStatus.PASS,
        elapsed,
        "Zero _build*(), nested ternaries, domain/cross-feature leaks, cycles, or stray hex colors",
        "",
    )


def check_locked_specs_hygiene(
    root: Path,
    mode: VerifyMode,
    only_filters: list[str],
) -> CheckResult | None:
    """Flag unresolved `TBD` or `TODO` placeholders inside locked `docs/specs/` files."""
    specs_dir = root / "docs" / "specs"
    if not specs_dir.is_dir():
        return None
    if only_filters and not matches_only_filters("docs/specs", only_filters):
        return None

    spec_files = sorted(specs_dir.rglob("*.md"))
    if not spec_files:
        return None

    start = time.monotonic()
    hits: list[str] = []
    for spec_file in spec_files:
        try:
            content = spec_file.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        if _DRAFT_SPEC_STATUS_RE.search(content):
            continue

        rel = spec_file.relative_to(root).as_posix()
        in_fence = False
        for line_no, line in enumerate(content.splitlines(), start=1):
            if line.lstrip().startswith(("```", "~~~")):
                in_fence = not in_fence
                continue
            if in_fence:
                continue
            if _SPEC_TBD_RE.search(line):
                hits.append(f"{rel}:{line_no}")

    elapsed = time.monotonic() - start
    if hits:
        return CheckResult(
            target="docs/specs",
            stack=StackKind.WORKSPACE,
            check_name="specs-hygiene",
            status=CheckStatus.FAIL if mode == VerifyMode.STRICT else CheckStatus.WARN,
            duration_sec=elapsed,
            note=f"Unresolved TBD/TODO in locked specs: {', '.join(hits[:3])}",
            details="\n".join(hits),
        )
    return CheckResult(
        target="docs/specs",
        stack=StackKind.WORKSPACE,
        check_name="specs-hygiene",
        status=CheckStatus.PASS,
        duration_sec=elapsed,
        note=f"Zero TBD/TODO placeholders across {len(spec_files)} locked spec(s)",
    )


def check_flutter_web_import_safety(app_dir: Path) -> tuple[CheckStatus, float, str]:
    """Fail if `web/` exists and `lib/` contains unguarded `dart:io`/`html`/`ffi` imports."""
    start = time.monotonic()
    lib_dir = app_dir / "lib"
    if not (app_dir / "web").is_dir() or not lib_dir.is_dir():
        return (CheckStatus.SKIP, 0.0, "No web/ target directory")

    offenders: list[str] = []
    for dart_file in sorted(lib_dir.rglob("*.dart")):
        try:
            lines = dart_file.read_text(encoding="utf-8", errors="replace").splitlines()
        except OSError:
            continue
        for line_no, line in enumerate(lines, start=1):
            if _UNGUARDED_WEB_INCOMPATIBLE_IMPORT.match(line):
                rel = dart_file.relative_to(app_dir).as_posix()
                offenders.append(f"{rel}:{line_no}")
                if len(offenders) >= 3:
                    break
        if len(offenders) >= 3:
            break

    elapsed = time.monotonic() - start
    if offenders:
        return (
            CheckStatus.FAIL,
            elapsed,
            f"Unguarded Web-breaking import(s): {', '.join(offenders)}",
        )
    return (CheckStatus.PASS, elapsed, "Zero unguarded dart:io/html/ffi imports in lib/")


def check_flutter_matrix_coverage(app_dir: Path) -> tuple[CheckStatus, float, str]:
    """Verify Flutter test suite includes multi-viewport/orientation `pumpScreenMatrix` usage."""
    start = time.monotonic()
    test_dir = app_dir / "test"
    if not test_dir.is_dir():
        return (CheckStatus.FAIL, 0.0, "Missing test/ directory for Flutter client")

    uses_matrix = False
    for dart_test in test_dir.rglob("*_test.dart"):
        try:
            content = dart_test.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        if "pumpScreenMatrix" in content:
            uses_matrix = True
            break

    elapsed = time.monotonic() - start
    if not uses_matrix:
        return (
            CheckStatus.FAIL,
            elapsed,
            "No *_test.dart calls pumpScreenMatrix (multi-size/orientation harness required)",
        )
    return (
        CheckStatus.PASS,
        elapsed,
        "Multi-viewport & orientation pumpScreenMatrix verified in widget tests",
    )


def verify_dart_or_flutter(
    subproject: Subproject,
    mode: VerifyMode,
    *,
    root: Path,
    skip_web_build: bool = False,
) -> list[CheckResult]:
    """Run formatting, static analysis, multi-viewport tests, and web build checks."""
    results: list[CheckResult] = []
    is_flutter = subproject.stack == StackKind.FLUTTER

    format_cmd = (
        ["dart", "format", "."]
        if mode == VerifyMode.LOCAL
        else ["dart", "format", "--output=none", "--set-exit-if-changed", "."]
    )
    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name="format",
            command=format_cmd,
            cwd=subproject.abs_path,
        )
    )

    analyze_bin = "flutter" if is_flutter else "dart"
    analyze_flag = (
        "--no-fatal-warnings" if mode == VerifyMode.LOCAL else "--fatal-warnings"
    )
    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name="analyze",
            command=[analyze_bin, "analyze", analyze_flag],
            cwd=subproject.abs_path,
        )
    )

    if not has_tests_in_dir(subproject.abs_path, "test"):
        results.append(
            CheckResult(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="test",
                status=CheckStatus.FAIL if mode == VerifyMode.STRICT else CheckStatus.SKIP,
                duration_sec=0.0,
                note="No test/ files found",
            )
        )
        return results

    test_cmd = ["flutter", "test"] if is_flutter else ["dart", "test"]
    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name="test",
            command=test_cmd,
            cwd=subproject.abs_path,
        )
    )

    if is_flutter:
        craft_status, craft_sec, craft_note, craft_details = (
            check_flutter_craftsmanship(subproject.abs_path, root, mode)
        )
        results.append(
            CheckResult(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="flutter-craft",
                status=craft_status,
                duration_sec=craft_sec,
                note=craft_note,
                details=craft_details,
            )
        )

    if is_flutter and mode == VerifyMode.STRICT:
        mat_status, mat_sec, mat_note = check_flutter_matrix_coverage(subproject.abs_path)
        results.append(
            CheckResult(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="viewport-matrix",
                status=mat_status,
                duration_sec=mat_sec,
                note=mat_note,
            )
        )

        if (subproject.abs_path / "web").is_dir():
            imp_status, imp_sec, imp_note = check_flutter_web_import_safety(
                subproject.abs_path
            )
            results.append(
                CheckResult(
                    target=subproject.rel_path,
                    stack=subproject.stack,
                    check_name="web-imports",
                    status=imp_status,
                    duration_sec=imp_sec,
                    note=imp_note,
                )
            )
            if skip_web_build:
                results.append(
                    CheckResult(
                        target=subproject.rel_path,
                        stack=subproject.stack,
                        check_name="build-web",
                        status=CheckStatus.SKIP,
                        duration_sec=0.0,
                        note="Skipped via --skip-web-build (omit for final Gate 3 / CI)",
                    )
                )
            else:
                results.append(
                    run_process_check(
                        target=subproject.rel_path,
                        stack=subproject.stack,
                        check_name="build-web",
                        command=["flutter", "build", "web", "--no-pub"],
                        cwd=subproject.abs_path,
                    )
                )

    return results


def load_package_json_scripts(directory: Path) -> dict[str, str]:
    """Read the `scripts` map from `package.json`, returning empty dict on error."""
    pkg_path = directory / "package.json"
    if not pkg_path.is_file():
        return {}
    try:
        parsed = json.loads(pkg_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {}
    scripts = parsed.get("scripts", {})
    if not isinstance(scripts, dict):
        return {}
    return {str(k): str(v) for k, v in scripts.items()}


def has_playwright_config(directory: Path) -> bool:
    """Return True if a Playwright configuration file exists in `directory`."""
    return any(
        (directory / candidate).is_file()
        for candidate in (
            "playwright.config.ts",
            "playwright.config.mts",
            "playwright.config.js",
        )
    )


def verify_react_node(
    subproject: Subproject,
    mode: VerifyMode,
) -> list[CheckResult]:
    """Run Prettier, TypeScript, ESLint, Vitest, and Playwright viewport matrix."""
    results: list[CheckResult] = []
    scripts = load_package_json_scripts(subproject.abs_path)

    prettier_flag = "--write" if mode == VerifyMode.LOCAL else "--check"
    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name="prettier",
            command=["npx", "--no-install", "prettier", prettier_flag, "."],
            cwd=subproject.abs_path,
        )
    )

    if (subproject.abs_path / "tsconfig.json").is_file():
        results.append(
            run_process_check(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="typecheck",
                command=["npx", "--no-install", "tsc", "--noEmit"],
                cwd=subproject.abs_path,
            )
        )

    eslint_cmd = ["npx", "--no-install", "eslint", "."]
    if mode == VerifyMode.STRICT:
        eslint_cmd.append("--max-warnings=0")
    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name="eslint",
            command=eslint_cmd,
            cwd=subproject.abs_path,
            allow_nonzero_as_warn=(mode == VerifyMode.LOCAL),
        )
    )

    if "test" not in scripts:
        results.append(
            CheckResult(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="test",
                status=CheckStatus.SKIP,
                duration_sec=0.0,
                note="No 'test' script in package.json",
            )
        )
    else:
        test_script = scripts["test"]
        test_cmd = (
            ["npm", "test", "--", "--run"]
            if "vitest" in test_script and "--run" not in test_script
            else ["npm", "test"]
        )
        results.append(
            run_process_check(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="test",
                command=test_cmd,
                cwd=subproject.abs_path,
            )
        )

    if mode == VerifyMode.STRICT and (
        has_playwright_config(subproject.abs_path) or "test:e2e" in scripts
    ):
        e2e_cmd = (
            ["npm", "run", "test:e2e"]
            if "test:e2e" in scripts
            else ["npx", "--no-install", "playwright", "test"]
        )
        results.append(
            run_process_check(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="playwright-matrix",
                command=e2e_cmd,
                cwd=subproject.abs_path,
            )
        )

    return results


def pyproject_mentions_tool(pyproject_path: Path, tool_name: str) -> bool:
    """Return True if `pyproject.toml` configures or depends on `tool_name`."""
    if not pyproject_path.is_file():
        return False
    text = pyproject_path.read_text(encoding="utf-8", errors="replace")
    return tool_name in text


def verify_python(
    subproject: Subproject,
    mode: VerifyMode,
) -> list[CheckResult]:
    """Run Ruff format/lint, optional typechecker, and pytest for Python/ADK targets."""
    results: list[CheckResult] = []
    pyproject = subproject.abs_path / "pyproject.toml"

    fmt_cmd = (
        ["uv", "run", "ruff", "format", "."]
        if mode == VerifyMode.LOCAL
        else ["uv", "run", "ruff", "format", "--check", "."]
    )
    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name="ruff-format",
            command=fmt_cmd,
            cwd=subproject.abs_path,
        )
    )

    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name="ruff-check",
            command=["uv", "run", "ruff", "check", "."],
            cwd=subproject.abs_path,
            allow_nonzero_as_warn=(mode == VerifyMode.LOCAL),
        )
    )

    for checker in ("pyright", "mypy"):
        if pyproject_mentions_tool(pyproject, checker):
            results.append(
                run_process_check(
                    target=subproject.rel_path,
                    stack=subproject.stack,
                    check_name=checker,
                    command=["uv", "run", checker],
                    cwd=subproject.abs_path,
                )
            )
            break

    has_pytests = has_tests_in_dir(subproject.abs_path, "tests") or any(
        subproject.abs_path.rglob("test_*.py")
    )
    if not has_pytests:
        results.append(
            CheckResult(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="pytest",
                status=CheckStatus.SKIP,
                duration_sec=0.0,
                note="No tests/ or test_*.py files found",
            )
        )
        return results

    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name="pytest",
            command=["uv", "run", "pytest"],
            cwd=subproject.abs_path,
        )
    )
    return results


def verify_go(subproject: Subproject, mode: VerifyMode) -> list[CheckResult]:
    """Run gofmt, govet/golangci-lint, and go test for Go Cloud Run services."""
    results: list[CheckResult] = []

    if mode == VerifyMode.LOCAL:
        results.append(
            run_process_check(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="gofmt",
                command=["gofmt", "-w", "."],
                cwd=subproject.abs_path,
            )
        )
    else:
        fmt_status, fmt_sec, fmt_note, fmt_details = check_gofmt_clean(
            subproject.abs_path
        )
        results.append(
            CheckResult(
                target=subproject.rel_path,
                stack=subproject.stack,
                check_name="gofmt",
                status=fmt_status,
                duration_sec=fmt_sec,
                note=fmt_note,
                details=fmt_details,
            )
        )

    if mode == VerifyMode.STRICT and shutil.which("golangci-lint") is not None:
        lint_cmd = ["golangci-lint", "run"]
        lint_name = "golangci-lint"
    else:
        lint_cmd = ["go", "vet", "./..."]
        lint_name = "go-vet"
    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name=lint_name,
            command=lint_cmd,
            cwd=subproject.abs_path,
        )
    )

    test_cmd = (
        ["go", "test", "./..."]
        if mode == VerifyMode.LOCAL
        else ["go", "test", "-race", "./..."]
    )
    results.append(
        run_process_check(
            target=subproject.rel_path,
            stack=subproject.stack,
            check_name="go-test",
            command=test_cmd,
            cwd=subproject.abs_path,
        )
    )
    return results


def check_gofmt_clean(directory: Path) -> tuple[CheckStatus, float, str, str]:
    """Verify `gofmt -l .` returns zero unformatted Go files."""
    if shutil.which("gofmt") is None:
        return (CheckStatus.FAIL, 0.0, "Required CLI 'gofmt' not found on PATH", "")
    start = time.monotonic()
    completed = subprocess.run(
        ["gofmt", "-l", "."],
        cwd=str(directory),
        capture_output=True,
        text=True,
        check=False,
    )
    elapsed = time.monotonic() - start
    if completed.returncode != 0:
        combined = f"{completed.stdout}\n{completed.stderr}".strip()
        return (CheckStatus.FAIL, elapsed, first_meaningful_line(combined), combined)
    unformatted = [line.strip() for line in completed.stdout.splitlines() if line.strip()]
    if unformatted:
        return (
            CheckStatus.FAIL,
            elapsed,
            f"Unformatted Go files: {', '.join(unformatted[:3])}",
            "\n".join(unformatted),
        )
    return (CheckStatus.PASS, elapsed, "All Go files formatted", "")


def verify_firebase(subproject: Subproject, mode: VerifyMode) -> list[CheckResult]:
    """Validate Firebase security rules baseline and run rules tests when configured."""
    results: list[CheckResult] = []
    start = time.monotonic()
    open_rule_issues: list[str] = []

    for rules_name in ("firestore.rules", "storage.rules"):
        rules_file = subproject.abs_path / rules_name
        if not rules_file.is_file():
            continue
        text = rules_file.read_text(encoding="utf-8", errors="replace")
        if re.search(r"allow\s+read,\s*write\s*:\s*if\s+true\s*;", text):
            open_rule_issues.append(f"{rules_name} contains open 'if true' rule")

    elapsed = time.monotonic() - start
    if open_rule_issues:
        results.append(
            CheckResult(
                target=subproject.rel_path,
                stack=StackKind.FIREBASE,
                check_name="rules-guard",
                status=CheckStatus.FAIL,
                duration_sec=elapsed,
                note="; ".join(open_rule_issues),
                details="\n".join(open_rule_issues),
            )
        )
    else:
        results.append(
            CheckResult(
                target=subproject.rel_path,
                stack=StackKind.FIREBASE,
                check_name="rules-guard",
                status=CheckStatus.PASS,
                duration_sec=elapsed,
                note="No wide-open 'allow read, write: if true' rules detected",
            )
        )

    scripts = load_package_json_scripts(subproject.abs_path)
    if "test" in scripts:
        if not (subproject.abs_path / "node_modules").is_dir():
            results.append(
                CheckResult(
                    target=subproject.rel_path,
                    stack=StackKind.FIREBASE,
                    check_name="rules-test",
                    status=(
                        CheckStatus.FAIL
                        if mode == VerifyMode.STRICT
                        else CheckStatus.SKIP
                    ),
                    duration_sec=0.0,
                    note="firebase/node_modules missing; run 'npm --prefix firebase install'",
                )
            )
            return results

        if os.environ.get("FIRESTORE_EMULATOR_HOST"):
            rules_cmd = ["npm", "test"]
            rules_cwd = subproject.abs_path
        elif shutil.which("firebase") is not None:
            rules_cmd = [
                "firebase",
                "emulators:exec",
                "--project",
                "demo-app",
                "--only",
                "firestore",
                "npm --prefix firebase test",
            ]
            rules_cwd = subproject.abs_path.parent
        else:
            rules_cmd = ["npm", "test"]
            rules_cwd = subproject.abs_path

        results.append(
            run_process_check(
                target=subproject.rel_path,
                stack=StackKind.FIREBASE,
                check_name="rules-test",
                command=rules_cmd,
                cwd=rules_cwd,
            )
        )
    elif mode == VerifyMode.STRICT:
        results.append(
            CheckResult(
                target=subproject.rel_path,
                stack=StackKind.FIREBASE,
                check_name="rules-test",
                status=CheckStatus.SKIP,
                duration_sec=0.0,
                note="No firebase/package.json rules test suite configured",
            )
        )
    return results


def check_dart_pub_workspace(
    root: Path,
    subprojects: list[Subproject],
    mode: VerifyMode,
    only_filters: list[str],
) -> CheckResult | None:
    """Verify root Dart Pub Workspace config when 2+ Dart/Flutter packages coexist."""
    if only_filters:
        return None
    dart_subs = [
        sub for sub in subprojects if sub.stack in (StackKind.FLUTTER, StackKind.DART)
    ]
    if len(dart_subs) < 2:
        return None

    start = time.monotonic()
    issues: list[str] = []
    root_pubspec = root / "pubspec.yaml"
    if not root_pubspec.is_file():
        issues.append("missing root pubspec.yaml with 'workspace:'")
    else:
        root_text = root_pubspec.read_text(encoding="utf-8", errors="replace")
        if not re.search(r"^\s*workspace\s*:", root_text, re.MULTILINE):
            issues.append("root pubspec.yaml lacks 'workspace:' list")

    for sub in dart_subs:
        member_pubspec = sub.abs_path / "pubspec.yaml"
        member_text = member_pubspec.read_text(encoding="utf-8", errors="replace")
        if not re.search(r"^\s*resolution\s*:\s*workspace\b", member_text, re.MULTILINE):
            issues.append(f"{sub.rel_path}/pubspec.yaml lacks 'resolution: workspace'")

    elapsed = time.monotonic() - start
    if issues:
        return CheckResult(
            target="pubspec.yaml",
            stack=StackKind.WORKSPACE,
            check_name="pub-workspace",
            status=CheckStatus.FAIL if mode == VerifyMode.STRICT else CheckStatus.WARN,
            duration_sec=elapsed,
            note="; ".join(issues[:2]),
        )
    return CheckResult(
        target="pubspec.yaml",
        stack=StackKind.WORKSPACE,
        check_name="pub-workspace",
        status=CheckStatus.PASS,
        duration_sec=elapsed,
        note=f"Dart Pub Workspace links {len(dart_subs)} packages cleanly",
    )


def check_ai_sdk_freshness(
    root: Path,
    mode: VerifyMode,
    only_filters: list[str],
) -> CheckResult | None:
    """Scan app/service/agent code and manifests for deprecated AI SDKs & retired models."""
    scan_roots = [
        root / folder
        for folder in ("apps", "packages", "services", "agents")
        if (root / folder).is_dir()
    ]
    if not scan_roots:
        return None

    start = time.monotonic()
    hits: list[str] = []
    scannable_exts = _SOURCE_EXTENSIONS | {".yaml", ".yml", ".json"}

    for scan_root in scan_roots:
        for dirpath, dirnames, filenames in os.walk(scan_root):
            dirnames[:] = [d for d in dirnames if d not in _IGNORED_SCAN_DIRS]
            current_dir = Path(dirpath)
            for filename in filenames:
                file_path = current_dir / filename
                if (
                    filename not in _AI_SCAN_MANIFESTS
                    and file_path.suffix not in scannable_exts
                ):
                    continue
                rel_file = file_path.relative_to(root).as_posix()
                if not matches_only_filters(rel_file, only_filters):
                    continue
                find_deprecated_ai_usages(file_path, rel_file, hits)
                if len(hits) >= 4:
                    break
            if len(hits) >= 4:
                break

    elapsed = time.monotonic() - start
    if hits:
        return CheckResult(
            target="workspace",
            stack=StackKind.WORKSPACE,
            check_name="ai-sdk-freshness",
            status=CheckStatus.FAIL if mode == VerifyMode.STRICT else CheckStatus.WARN,
            duration_sec=elapsed,
            note=f"Deprecated AI SDK/model: {', '.join(hits[:3])}",
        )
    return CheckResult(
        target="workspace",
        stack=StackKind.WORKSPACE,
        check_name="ai-sdk-freshness",
        status=CheckStatus.PASS,
        duration_sec=elapsed,
        note="Zero deprecated Gemini/Vertex SDKs or retired gemini-1.x/pro models",
    )


def find_deprecated_ai_usages(file_path: Path, rel_file: str, sink: list[str]) -> None:
    """Append `file:line (label)` entries for deprecated AI SDKs or retired models."""
    try:
        lines = file_path.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return

    for line_num, raw_line in enumerate(lines, start=1):
        stripped = raw_line.strip()
        if not stripped or stripped.startswith(("//", "#", "*")):
            continue
        for label, pattern in _DEPRECATED_AI_PATTERNS:
            if pattern.search(stripped):
                sink.append(f"{rel_file}:{line_num} ({label})")
                if len(sink) >= 4:
                    return
                break


def run_strict_workspace_audits(
    root: Path,
    subprojects: list[Subproject],
    only_filters: list[str],
) -> list[CheckResult]:
    """Run secret hygiene, ownerless TODO, and docs ledger checks in strict mode."""
    results: list[CheckResult] = []
    start = time.monotonic()

    secret_hits: list[str] = []
    bare_todos: list[str] = []
    scan_roots = [
        root / folder
        for folder in ("apps", "packages", "services", "agents", "firebase")
        if (root / folder).is_dir()
    ]

    for scan_root in scan_roots:
        for dirpath, dirnames, filenames in os.walk(scan_root):
            dirnames[:] = [d for d in dirnames if d not in _IGNORED_SCAN_DIRS]
            current_dir = Path(dirpath)
            for filename in filenames:
                file_path = current_dir / filename
                rel_file = file_path.relative_to(root).as_posix()
                if not matches_only_filters(rel_file, only_filters):
                    continue
                if filename not in _ALLOWED_ENV_TEMPLATES and any(
                    pat.match(filename) for pat in _SECRET_FILE_PATTERNS
                ):
                    secret_hits.append(rel_file)
                if file_path.suffix in _SOURCE_EXTENSIONS:
                    find_bare_todos(file_path, rel_file, bare_todos)

    elapsed = time.monotonic() - start
    results.append(
        CheckResult(
            target="workspace",
            stack=StackKind.WORKSPACE,
            check_name="secret-scan",
            status=CheckStatus.FAIL if secret_hits else CheckStatus.PASS,
            duration_sec=elapsed,
            note=(
                f"Potential secret/env files: {', '.join(secret_hits[:3])}"
                if secret_hits
                else "Zero stray .env or service-account key files in source trees"
            ),
        )
    )
    results.append(
        CheckResult(
            target="workspace",
            stack=StackKind.WORKSPACE,
            check_name="todo-hygiene",
            status=CheckStatus.FAIL if bare_todos else CheckStatus.PASS,
            duration_sec=elapsed,
            note=(
                f"Context-free TODOs: {', '.join(bare_todos[:3])}"
                if bare_todos
                else "Zero bare TODO comments (use TODO(owner): context)"
            ),
        )
    )

    if subprojects and not only_filters:
        progress_file = root / "docs" / "PROGRESS.md"
        has_progress = progress_file.is_file()
        results.append(
            CheckResult(
                target="docs/PROGRESS.md",
                stack=StackKind.WORKSPACE,
                check_name="docs-ledger",
                status=CheckStatus.PASS if has_progress else CheckStatus.WARN,
                duration_sec=0.0,
                note=(
                    "Milestone ledger present"
                    if has_progress
                    else "docs/PROGRESS.md missing for initialized workspace"
                ),
            )
        )
    return results


def find_bare_todos(file_path: Path, rel_file: str, sink: list[str]) -> None:
    """Append `file:line` references for context-free `TODO` comments to `sink`."""
    if len(sink) >= 5:
        return
    try:
        lines = file_path.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return
    for line_num, line in enumerate(lines, start=1):
        if _BARE_TODO_PATTERN.search(line):
            sink.append(f"{rel_file}:{line_num}")
            if len(sink) >= 5:
                return


def check_harness_json_and_roster(root: Path) -> CheckResult:
    """Validate `_agents/` JSON files and 1-to-1 persona coverage in `permissions.json`."""
    start = time.monotonic()
    agents_dir = root / "_agents"
    issues: list[str] = []

    json_candidates = [
        agents_dir / "permissions.json",
        agents_dir / "hooks.json",
        agents_dir / "plugins.json",
        *sorted((agents_dir / "mcp_plugins").glob("*/*.json")),
        *sorted((agents_dir / "skills").glob("*/resources/*.json")),
    ]
    permissions_data: dict[str, object] = {}
    for json_file in json_candidates:
        if not json_file.is_file():
            issues.append(f"missing {json_file.relative_to(root).as_posix()}")
            continue
        try:
            parsed = json.loads(json_file.read_text(encoding="utf-8"))
            if json_file.name == "permissions.json" and isinstance(parsed, dict):
                permissions_data = parsed
        except json.JSONDecodeError as exc:
            issues.append(f"{json_file.relative_to(root).as_posix()}: {exc.msg}")

    persona_files = {p.stem for p in (agents_dir / "agents").glob("*.md")}
    policy_agents_raw = permissions_data.get("agents")
    policy_agents = (
        set(policy_agents_raw.keys()) if isinstance(policy_agents_raw, dict) else set()
    )
    missing_in_policy = sorted(persona_files - policy_agents)
    extra_in_policy = sorted(policy_agents - persona_files)
    if missing_in_policy:
        issues.append(f"missing in permissions.json: {', '.join(missing_in_policy)}")
    if extra_in_policy:
        issues.append(f"unknown persona in permissions.json: {', '.join(extra_in_policy)}")

    elapsed = time.monotonic() - start
    if issues:
        return CheckResult(
            target="_agents",
            stack=StackKind.HARNESS,
            check_name="harness-json",
            status=CheckStatus.FAIL,
            duration_sec=elapsed,
            note="; ".join(issues[:2]),
        )
    return CheckResult(
        target="_agents",
        stack=StackKind.HARNESS,
        check_name="harness-json",
        status=CheckStatus.PASS,
        duration_sec=elapsed,
        note=f"All JSON configs valid; {len(persona_files)} personas synced in permissions.json",
    )


_WRITE_AGENT_TOOLS: frozenset[str] = frozenset(
    {
        "write_to_file",
        "replace_file_content",
        "multi_replace_file_content",
    }
)
# Verified Antigravity Markdown-agent built-in tool registry names.
# Dynamic MCP tools (e.g., call_mcp_tool/list_resources/read_resource) are
# injected automatically via enabled _agents/plugins.json servers and must NOT
# appear in YAML `tools:` frontmatter.
_MCP_DYNAMIC_TOOL_NAMES: frozenset[str] = frozenset(
    {
        "call_mcp_tool",
        "list_resources",
        "read_resource",
    }
)
_KNOWN_AGENT_TOOLS: frozenset[str] = frozenset(
    {
        "view_file",
        "list_dir",
        "grep_search",
        "find_by_name",
        "write_to_file",
        "replace_file_content",
        "multi_replace_file_content",
        "run_command",
        "manage_task",
        "send_message",
        "invoke_subagent",
        "define_subagent",
        "manage_subagents",
        "run_workflow",
        "schedule",
        "ask_question",
        "ask_permission",
        "search_web",
        "read_url_content",
        "generate_image",
    }
)


def parse_frontmatter_metadata(
    md_path: Path,
) -> tuple[set[str], dict[str, str], dict[str, list[str]]] | None:
    """Parse top-level keys, scalar values, and simple YAML string lists from frontmatter."""
    text = md_path.read_text(encoding="utf-8", errors="replace")
    if not text.startswith("---\n"):
        return None
    end_idx = text.find("\n---\n", 4)
    if end_idx == -1:
        return None

    keys: set[str] = set()
    scalars: dict[str, str] = {}
    lists: dict[str, list[str]] = {}
    active_list_key: str | None = None

    for line in text[4:end_idx].splitlines():
        key_match = re.match(r"^([A-Za-z0-9_-]+)\s*:(.*)$", line)
        if key_match:
            key = key_match.group(1)
            raw_val = key_match.group(2).strip()
            keys.add(key)
            if not raw_val:
                active_list_key = key
                lists.setdefault(key, [])
                continue
            active_list_key = None
            if raw_val.startswith("[") and raw_val.endswith("]"):
                inner = raw_val[1:-1].strip()
                items = [
                    tok.strip().strip("\"'")
                    for tok in inner.split(",")
                    if tok.strip()
                ]
                lists[key] = items
            else:
                scalars[key] = raw_val.strip("\"'")
            continue

        if active_list_key is not None:
            item_match = re.match(r"^\s+-\s+(.+?)\s*$", line)
            if item_match:
                lists[active_list_key].append(item_match.group(1).strip("\"'"))
            elif line.strip():
                active_list_key = None

    return (keys, scalars, lists)


def _validate_agent_tools_against_policy(
    *,
    rel: str,
    persona_name: str,
    scalars: dict[str, str],
    lists: dict[str, list[str]],
    policy_agents: dict[str, object],
    issues: list[str],
) -> None:
    """Cross-check an agent persona's YAML `tools:` list against registry & policy."""
    declared_tools = set(lists.get("tools", []))
    if not declared_tools:
        issues.append(f"{rel}: missing or empty 'tools' list in frontmatter")
        return

    unknown_tools = sorted(declared_tools - _KNOWN_AGENT_TOOLS)
    if unknown_tools:
        mcp_hint = (
            " (MCP server tools are injected via _agents/plugins.json, not YAML tools:)"
            if set(unknown_tools) & _MCP_DYNAMIC_TOOL_NAMES
            else ""
        )
        issues.append(
            f"{rel}: unregistered tool name(s) {', '.join(unknown_tools)}{mcp_hint}"
        )

    policy_raw = policy_agents.get(persona_name)
    if not isinstance(policy_raw, dict):
        return

    allow_write = bool(policy_raw.get("allowFileWrite", False))
    allow_cmds = bool(policy_raw.get("allowCommands", False))
    cmd_policy = scalars.get("commandExecutionPolicy", "").lower()

    declared_write_tools = sorted(declared_tools & _WRITE_AGENT_TOOLS)
    if not allow_write and declared_write_tools:
        issues.append(
            f"{rel}: read-only persona declares write tool(s) {', '.join(declared_write_tools)}"
        )
    if allow_write:
        missing_write = sorted(
            {"write_to_file", "replace_file_content"} - declared_tools
        )
        if missing_write:
            issues.append(
                f"{rel}: write-capable persona omits tool(s) {', '.join(missing_write)}"
            )

    if (not allow_cmds or cmd_policy == "off") and "run_command" in declared_tools:
        issues.append(f"{rel}: non-command persona must not declare 'run_command'")
    if allow_cmds and cmd_policy != "off" and "run_command" not in declared_tools:
        issues.append(f"{rel}: command-enabled persona omits 'run_command'")


def check_harness_frontmatter(root: Path) -> CheckResult:
    """Verify required YAML frontmatter and `tools:` policy alignment in `_agents/`."""
    start = time.monotonic()
    agents_dir = root / "_agents"
    issues: list[str] = []

    policy_agents: dict[str, object] = {}
    permissions_file = agents_dir / "permissions.json"
    if permissions_file.is_file():
        try:
            parsed = json.loads(permissions_file.read_text(encoding="utf-8"))
            if isinstance(parsed, dict) and isinstance(parsed.get("agents"), dict):
                policy_agents = parsed["agents"]
        except json.JSONDecodeError:
            pass

    agent_files = set(sorted((agents_dir / "agents").glob("*.md")))
    checks: list[tuple[Path, tuple[str, ...]]] = [
        *[
            (p, ("name", "description", "tools"))
            for p in sorted((agents_dir / "agents").glob("*.md"))
        ],
        *[(p, ("trigger",)) for p in sorted((agents_dir / "rules").glob("*.md"))],
        *[
            (p, ("name", "description"))
            for p in sorted((agents_dir / "skills").glob("*/SKILL.md"))
        ],
    ]
    for md_file, required_keys in checks:
        rel = md_file.relative_to(root).as_posix()
        meta = parse_frontmatter_metadata(md_file)
        if meta is None:
            issues.append(f"{rel}: missing YAML frontmatter block")
            continue
        keys, scalars, lists = meta
        missing = [k for k in required_keys if k not in keys]
        if missing:
            issues.append(f"{rel}: missing frontmatter key(s) {', '.join(missing)}")
            continue
        if md_file in agent_files:
            _validate_agent_tools_against_policy(
                rel=rel,
                persona_name=md_file.stem,
                scalars=scalars,
                lists=lists,
                policy_agents=policy_agents,
                issues=issues,
            )

    elapsed = time.monotonic() - start
    if issues:
        return CheckResult(
            target="_agents",
            stack=StackKind.HARNESS,
            check_name="harness-frontmatter",
            status=CheckStatus.FAIL,
            duration_sec=elapsed,
            note="; ".join(issues[:2]),
            details="\n".join(issues),
        )
    return CheckResult(
        target="_agents",
        stack=StackKind.HARNESS,
        check_name="harness-frontmatter",
        status=CheckStatus.PASS,
        duration_sec=elapsed,
        note=(
            f"Validated frontmatter & tools policy across "
            f"{len(checks)} agent, rule, and skill files"
        ),
    )


_MD_LINK_RE: re.Pattern[str] = re.compile(r"\[[^\]]+\]\(([^)\s]+)\)")
_INLINE_AGENT_PATH_RE: re.Pattern[str] = re.compile(r"`(_agents/[A-Za-z0-9_./-]+)`")
_SCRIPT_CALL_RE: re.Pattern[str] = re.compile(
    r"\bpython3\s+(_agents/[A-Za-z0-9_./-]+\.py)\b"
)


def check_harness_links(root: Path) -> CheckResult:
    """Verify markdown links and `_agents/...` path references in base harness docs."""
    start = time.monotonic()
    md_files = [
        p
        for p in (root / "README.md", root / "AGENTS.md", root / "TEMPLATE_PLAN.md")
        if p.is_file()
    ] + sorted((root / "_agents").rglob("*.md"))

    broken: list[str] = []
    for md_file in md_files:
        rel_doc = md_file.relative_to(root).as_posix()
        lines = md_file.read_text(encoding="utf-8", errors="replace").splitlines()
        in_fence = False
        for line_no, line in enumerate(lines, start=1):
            stripped = line.lstrip()
            if stripped.startswith(("```", "~~~")):
                in_fence = not in_fence
                continue

            for script_match in _SCRIPT_CALL_RE.finditer(line):
                script_rel = script_match.group(1)
                if not (root / script_rel).is_file():
                    broken.append(f"{rel_doc}:{line_no} -> {script_rel}")

            if in_fence:
                continue

            is_resource_template = (
                "/resources/" in rel_doc or rel_doc.endswith(".template.md")
            )
            for link_match in _MD_LINK_RE.finditer(line):
                raw_target = link_match.group(1).split("#", 1)[0]
                if not raw_target or raw_target.startswith(("http://", "https://", "mailto:")):
                    continue
                if raw_target.startswith(("file://", "/Users/", "/home/")):
                    broken.append(f"{rel_doc}:{line_no} machine-local link ({raw_target})")
                    continue
                if is_resource_template and not raw_target.startswith("_agents/"):
                    continue
                if any(tok in raw_target for tok in ("<", ">", "{", "}", "*", "...")):
                    continue
                resolved = (md_file.parent / raw_target).resolve()
                root_resolved = (root / raw_target).resolve()
                if not resolved.exists() and not root_resolved.exists():
                    broken.append(f"{rel_doc}:{line_no} -> {raw_target}")

            for inline_match in _INLINE_AGENT_PATH_RE.finditer(line):
                agent_rel = inline_match.group(1)
                if "..." in agent_rel:
                    continue
                if not (root / agent_rel).exists():
                    broken.append(f"{rel_doc}:{line_no} -> {agent_rel}")

            if len(broken) >= 4:
                break
        if len(broken) >= 4:
            break

    elapsed = time.monotonic() - start
    if broken:
        return CheckResult(
            target="_agents",
            stack=StackKind.HARNESS,
            check_name="harness-links",
            status=CheckStatus.FAIL,
            duration_sec=elapsed,
            note="; ".join(broken[:2]),
        )
    return CheckResult(
        target="_agents",
        stack=StackKind.HARNESS,
        check_name="harness-links",
        status=CheckStatus.PASS,
        duration_sec=elapsed,
        note=f"All relative links and _agents/ paths valid across {len(md_files)} docs",
    )


_MAX_DETAIL_LINES: int = 25


def run_harness_self_checks(root: Path) -> list[CheckResult]:
    """Run `_agents/` config, frontmatter, guard unit tests, and template self-checks."""
    results: list[CheckResult] = [
        check_harness_json_and_roster(root),
        check_harness_frontmatter(root),
    ]

    guard_tests = root / "_agents" / "scripts" / "test_pre_tool_guard.py"
    if guard_tests.is_file():
        results.append(
            run_process_check(
                target="_agents/scripts",
                stack=StackKind.HARNESS,
                check_name="guard-tests",
                command=[sys.executable, str(guard_tests)],
                cwd=root,
            )
        )

    post_guard_tests = root / "_agents" / "scripts" / "test_post_tool_craft_guard.py"
    if post_guard_tests.is_file():
        results.append(
            run_process_check(
                target="_agents/scripts",
                stack=StackKind.HARNESS,
                check_name="post-guard-tests",
                command=[sys.executable, str(post_guard_tests)],
                cwd=root,
            )
        )

    image_tests = (
        root
        / "_agents"
        / "skills"
        / "image-asset-generator"
        / "scripts"
        / "test_process_images.py"
    )
    if image_tests.is_file():
        image_cmd = (
            ["uv", "run", str(image_tests)]
            if shutil.which("uv")
            else [sys.executable, str(image_tests)]
        )
        results.append(
            run_process_check(
                target="_agents/skills/image-asset-generator",
                stack=StackKind.HARNESS,
                check_name="image-script-tests",
                command=image_cmd,
                cwd=root,
            )
        )

    verify_tests = (
        root
        / "_agents"
        / "skills"
        / "verify-codebase"
        / "scripts"
        / "test_verify_workspace.py"
    )
    if verify_tests.is_file():
        results.append(
            run_process_check(
                target="_agents/skills/verify-codebase",
                stack=StackKind.HARNESS,
                check_name="verifier-tests",
                command=[sys.executable, str(verify_tests)],
                cwd=root,
            )
        )

    issue_queue_tests = (
        root
        / "_agents"
        / "skills"
        / "github-issue-factory"
        / "scripts"
        / "test_issue_queue.py"
    )
    if issue_queue_tests.is_file():
        results.append(
            run_process_check(
                target="_agents/skills/github-issue-factory",
                stack=StackKind.HARNESS,
                check_name="issue-factory-tests",
                command=[sys.executable, str(issue_queue_tests)],
                cwd=root,
            )
        )

    if (root / "TEMPLATE_PLAN.md").is_file():
        results.append(check_harness_links(root))
        retro_script = (
            root
            / "_agents"
            / "skills"
            / "template-retro"
            / "scripts"
            / "harvest_template_diff.py"
        )
        if retro_script.is_file():
            start = time.monotonic()
            completed = subprocess.run(
                [sys.executable, str(retro_script), "--project", "."],
                cwd=str(root),
                capture_output=True,
                text=True,
                check=False,
            )
            elapsed = time.monotonic() - start
            combined = f"{completed.stdout}\n{completed.stderr}".strip()
            leak_free = (
                completed.returncode == 0
                and "Zero hardcoded paths or project-slug leaks detected"
                in completed.stdout
            )
            results.append(
                CheckResult(
                    target="_agents",
                    stack=StackKind.HARNESS,
                    check_name="retro-self-check",
                    status=CheckStatus.PASS if leak_free else CheckStatus.FAIL,
                    duration_sec=elapsed,
                    note=(
                        "Zero template leaks in harvest_template_diff.py"
                        if leak_free
                        else first_meaningful_line(combined)
                    ),
                    details="" if leak_free else combined,
                )
            )
    return results


def dispatch_subproject(
    subproject: Subproject,
    mode: VerifyMode,
    *,
    root: Path,
    skip_web_build: bool = False,
) -> list[CheckResult]:
    """Route a discovered subproject to its stack-specific verifier."""
    if subproject.stack in (StackKind.FLUTTER, StackKind.DART):
        return verify_dart_or_flutter(
            subproject,
            mode,
            root=root,
            skip_web_build=skip_web_build,
        )
    if subproject.stack == StackKind.REACT_NODE:
        return verify_react_node(subproject, mode)
    if subproject.stack in (StackKind.PYTHON, StackKind.ADK_PYTHON):
        return verify_python(subproject, mode)
    if subproject.stack == StackKind.GO:
        return verify_go(subproject, mode)
    if subproject.stack == StackKind.FIREBASE:
        return verify_firebase(subproject, mode)
    return []


def print_failure_details(results: list[CheckResult], *, verbose: bool = False) -> None:
    """Print captured stdout/stderr excerpts for failed or warned checks."""
    detailed = [
        r
        for r in results
        if r.status in (CheckStatus.FAIL, CheckStatus.WARN) and r.details.strip()
    ]
    if not detailed:
        return

    print("\n=== Failure & Warning Details ===")
    for item in detailed:
        print(f"\n[{item.status.value}] {item.target} :: {item.check_name}")
        lines = [line.rstrip() for line in item.details.splitlines() if line.strip()]
        if not verbose and len(lines) > _MAX_DETAIL_LINES:
            for line in lines[:_MAX_DETAIL_LINES]:
                print(f"  {line}")
            remaining = len(lines) - _MAX_DETAIL_LINES
            print(
                f"  ... ({remaining} more line(s); re-run with --verbose for full output)"
            )
            continue
        for line in lines:
            print(f"  {line}")


def print_summary_table(
    results: list[CheckResult],
    mode: VerifyMode,
    *,
    verbose: bool = False,
) -> None:
    """Render an aligned pass/fail verification summary table to stdout."""
    print(f"\n=== Workspace Verification Summary (mode: {mode.value}) ===")
    if not results:
        print("No initialized subprojects matched. Workspace template is clean.")
        return

    headers = ("Target", "Stack", "Check", "Status", "Time", "Notes")
    rows = [
        (
            r.target,
            r.stack.value,
            r.check_name,
            r.status.value,
            f"{r.duration_sec:.2f}s",
            r.note,
        )
        for r in results
    ]
    widths = [
        max(len(headers[idx]), *(len(row[idx]) for row in rows))
        for idx in range(len(headers) - 1)
    ]

    header_line = " | ".join(
        headers[i].ljust(widths[i]) for i in range(len(widths))
    ) + f" | {headers[-1]}"
    divider_line = "-+-".join("-" * w for w in widths) + "-+-" + ("-" * 24)
    print(header_line)
    print(divider_line)
    for row in rows:
        prefix = " | ".join(row[i].ljust(widths[i]) for i in range(len(widths)))
        print(f"{prefix} | {row[-1]}")

    counts = {
        status: sum(1 for r in results if r.status == status)
        for status in CheckStatus
    }
    print(
        f"\nTotals: {counts[CheckStatus.PASS]} passed, "
        f"{counts[CheckStatus.WARN]} warnings, "
        f"{counts[CheckStatus.SKIP]} skipped, "
        f"{counts[CheckStatus.FAIL]} failed."
    )
    print_failure_details(results, verbose=verbose)


def parse_args(argv: list[str]) -> argparse.Namespace:
    """Parse command-line options for `verify_workspace.py`."""
    parser = argparse.ArgumentParser(
        description="Polyglot two-speed workspace verification runner.",
    )
    parser.add_argument(
        "--mode",
        choices=[m.value for m in VerifyMode],
        default=VerifyMode.LOCAL.value,
        help="Verification speed: 'local' (auto-format, warnings allowed) or 'strict' (Gate 3 / CI).",
    )
    parser.add_argument(
        "--only",
        action="append",
        default=[],
        metavar="PATH",
        help="Restrict verification to one or more workspace-relative paths (e.g., apps/mobile).",
    )
    parser.add_argument(
        "--root",
        default=None,
        metavar="DIR",
        help="Optional workspace root directory override.",
    )
    parser.add_argument(
        "--verbose",
        action="store_true",
        help="Print full untruncated stdout/stderr details for failed or warned checks.",
    )
    parser.add_argument(
        "--skip-web-build",
        action="store_true",
        help="Skip 'flutter build web' during mid-loop strict passes (omit for final Gate 3 / CI).",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    """Entrypoint returning 0 when all required checks pass, or 1 on failure."""
    args = parse_args(argv if argv is not None else sys.argv[1:])
    mode = VerifyMode(args.mode)
    root = resolve_workspace_root(args.root)

    if not root.is_dir():
        print(f"Error: workspace root does not exist: {root}", file=sys.stderr)
        return 1

    subprojects = discover_subprojects(root, args.only)
    all_results: list[CheckResult] = []

    for subproject in subprojects:
        all_results.extend(
            dispatch_subproject(
                subproject,
                mode,
                root=root,
                skip_web_build=args.skip_web_build,
            )
        )

    pub_ws_result = check_dart_pub_workspace(root, subprojects, mode, args.only)
    if pub_ws_result is not None:
        all_results.append(pub_ws_result)

    ai_sdk_result = check_ai_sdk_freshness(root, mode, args.only)
    if ai_sdk_result is not None:
        all_results.append(ai_sdk_result)

    specs_result = check_locked_specs_hygiene(root, mode, args.only)
    if specs_result is not None:
        all_results.append(specs_result)

    is_base_harness = (root / "TEMPLATE_PLAN.md").is_file()
    if (root / "_agents").is_dir() and not args.only and (
        mode == VerifyMode.STRICT or is_base_harness
    ):
        all_results.extend(run_harness_self_checks(root))

    if mode == VerifyMode.STRICT:
        all_results.extend(run_strict_workspace_audits(root, subprojects, args.only))

    print_summary_table(all_results, mode, verbose=args.verbose)
    has_failures = any(r.status == CheckStatus.FAIL for r in all_results)
    return 1 if has_failures else 0


if __name__ == "__main__":
    sys.exit(main())
