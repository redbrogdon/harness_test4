#!/usr/bin/env python3
"""PostToolUse fast craftsmanship guard for Flutter `apps/*/lib/**/*.dart` edits.

Runs deterministic single-file checks (~10ms) immediately after a file write or
edit succeeds—reusing the canonical scanner from `verify_workspace.py`—so
builders receive immediate feedback on:
- `Widget _build*()` helper methods
- Nested ternary expressions
- Flutter/UI imports inside `lib/domain/`
- Cross-feature UI imports (`lib/ui/<a/>` -> `lib/ui/<b/>` or `lib/ui/{core,shared}/` -> feature)
- Deprecated `package:flutter/material.dart` imports when `material_ui` is active
- Raw `Color(0x...)` literals in `lib/ui/` outside `lib/ui/core/themes/`
- Unguarded `dart:io` / `dart:html` / `dart:ffi` imports when `web/` exists

Emits `{}` (untouched tool output) on clean edits, non-Flutter files, or failed
tool calls, and `{"overwriteResult": ...}` only when violations are detected.
"""

from __future__ import annotations

import json
from pathlib import Path
import re
import sys
from typing import Any

_AGENTS_DIR = Path(__file__).resolve().parents[1]
_VERIFY_SCRIPTS_DIR = _AGENTS_DIR / "skills" / "verify-codebase" / "scripts"
if str(_VERIFY_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_VERIFY_SCRIPTS_DIR))

import verify_workspace as vw  # noqa: E402


def _extract_target_path(args: dict[str, Any], candidate_roots: list[Path]) -> Path | None:
    """Resolve the edited file path from tool arguments, or return None."""
    raw_target = str(
        args.get("Path")
        or args.get("TargetFile")
        or args.get("AbsolutePath")
        or ""
    ).strip()
    if not raw_target or not raw_target.endswith(".dart"):
        return None

    candidate = Path(raw_target).expanduser()
    if candidate.is_absolute():
        return candidate.resolve(strict=False)

    for root in candidate_roots:
        resolved = (root / candidate).resolve(strict=False)
        if resolved.is_file():
            return resolved
    return None


def _resolve_flutter_app_context(
    target_file: Path,
    candidate_roots: list[Path],
) -> tuple[Path, Path] | None:
    """Return `(workspace_root, app_dir)` if `target_file` lives in `apps/*/lib/`."""
    for root in candidate_roots:
        resolved_root = root.resolve(strict=False)
        try:
            rel_parts = target_file.relative_to(resolved_root).parts
        except ValueError:
            continue
        if len(rel_parts) < 4 or rel_parts[0] != "apps" or rel_parts[2] != "lib":
            continue
        app_dir = resolved_root / "apps" / rel_parts[1]
        if vw.is_flutter_pubspec(app_dir / "pubspec.yaml"):
            return (resolved_root, app_dir)
    return None


def _collect_candidate_roots(payload: dict[str, Any]) -> list[Path]:
    """Build ordered workspace root candidates from the hook payload and script path."""
    roots: list[Path] = []
    seen: set[Path] = set()

    raw_paths: list[str] = []
    workspace_paths = payload.get("workspacePaths")
    if isinstance(workspace_paths, list):
        raw_paths.extend(str(item) for item in workspace_paths if item)
    cwd_raw = payload.get("cwd")
    if cwd_raw:
        raw_paths.append(str(cwd_raw))

    for raw in raw_paths:
        resolved = Path(raw).expanduser().resolve(strict=False)
        if resolved not in seen:
            seen.add(resolved)
            roots.append(resolved)

    fallback_root = _AGENTS_DIR.parent.resolve(strict=False)
    if fallback_root not in seen:
        roots.append(fallback_root)
    return roots


def evaluate_post_tool_payload(payload: dict[str, Any]) -> dict[str, Any]:
    """Inspect a `PostToolUse` hook payload and return `{}` or `overwriteResult`."""
    # Never hide or overwrite an actual tool error from the model.
    if payload.get("error"):
        return {}

    tool_call = payload.get("toolCall")
    if not isinstance(tool_call, dict):
        return {}
    args = tool_call.get("args")
    if not isinstance(args, dict):
        return {}

    candidate_roots = _collect_candidate_roots(payload)
    target_file = _extract_target_path(args, candidate_roots)
    if target_file is None or not target_file.is_file():
        return {}

    app_context = _resolve_flutter_app_context(target_file, candidate_roots)
    if app_context is None:
        return {}
    workspace_root, app_dir = app_context

    pubspec_text = (app_dir / "pubspec.yaml").read_text(
        encoding="utf-8",
        errors="replace",
    )
    uses_material_ui = bool(
        re.search(r"^\s*material_ui\s*:", pubspec_text, re.MULTILINE)
    )
    has_design_system = (workspace_root / "docs" / "design-system.md").is_file()

    issues = vw.scan_flutter_dart_file(
        target_file,
        app_dir=app_dir,
        uses_material_ui=uses_material_ui,
        has_design_system=has_design_system,
    )
    if (app_dir / "web").is_dir():
        for web_hit in vw.scan_flutter_web_imports_in_file(
            target_file,
            app_dir=app_dir,
        ):
            issues.append(
                f"{web_hit} (unguarded Web-breaking dart:io/html/ffi import in lib/)"
            )

    if not issues:
        return {}

    rel_from_root = target_file.relative_to(workspace_root).as_posix()
    bullets = "\n".join(f"- {issue}" for issue in issues)
    return {
        "overwriteResult": (
            f"Edit applied to {rel_from_root}, but PostToolUse Flutter "
            f"craftsmanship check found {len(issues)} violation(s) — fix "
            f"immediately:\n{bullets}"
        )
    }


def main() -> int:
    """Read hook JSON from stdin and emit a fail-open JSON response on stdout."""
    try:
        raw_input = sys.stdin.read().strip()
        payload = json.loads(raw_input) if raw_input else {}
        result = (
            evaluate_post_tool_payload(payload)
            if isinstance(payload, dict)
            else {}
        )
    except Exception:
        # Workspace PostToolUse hooks always fail open on unexpected errors.
        result = {}
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
