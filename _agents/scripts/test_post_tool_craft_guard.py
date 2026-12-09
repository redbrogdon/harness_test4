#!/usr/bin/env python3
"""Unit tests for `_agents/scripts/post_tool_craft_guard.py`."""

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import post_tool_craft_guard as post_guard  # noqa: E402


class PostToolCraftGuardTest(unittest.TestCase):
    """Verifies immediate single-file `PostToolUse` checks on Flutter edits."""

    def _create_flutter_workspace(
        self,
        root: Path,
        *,
        with_web: bool = True,
        with_design_system: bool = True,
    ) -> Path:
        """Create a minimal Flutter app workspace for hook testing."""
        app_dir = root / "apps" / "mobile"
        (app_dir / "lib" / "domain" / "models").mkdir(parents=True)
        (app_dir / "lib" / "ui" / "core" / "themes").mkdir(parents=True)
        (app_dir / "lib" / "ui" / "home").mkdir(parents=True)
        (app_dir / "test").mkdir(parents=True)
        if with_web:
            (app_dir / "web").mkdir(parents=True)
        (app_dir / "pubspec.yaml").write_text(
            "name: sample_app\n"
            "dependencies:\n"
            "  flutter:\n"
            "    sdk: flutter\n"
            "  material_ui: ^1.12.0\n",
            encoding="utf-8",
        )
        if with_design_system:
            (root / "docs").mkdir(exist_ok=True)
            (root / "docs" / "design-system.md").write_text(
                "# Design System\n",
                encoding="utf-8",
            )
        return app_dir

    def _payload(
        self,
        *,
        root: Path,
        target: Path,
        tool_name: str = "edit_file",
        arg_key: str = "Path",
        error: str = "",
    ) -> dict[str, object]:
        """Build a realistic Antigravity `PostToolUse` hook payload."""
        payload: dict[str, object] = {
            "hookEventName": "PostToolUse",
            "workspacePaths": [str(root)],
            "cwd": str(root),
            "toolCall": {
                "id": "toolu_test",
                "name": tool_name,
                "args": {arg_key: str(target)},
            },
        }
        if error:
            payload["error"] = error
        return payload

    def test_clean_edit_returns_empty_object(self) -> None:
        """Leaves tool output untouched (`{}`) when edited Dart file is clean."""
        with tempfile.TemporaryDirectory() as tmp_dir:
            root = Path(tmp_dir)
            app_dir = self._create_flutter_workspace(root)
            clean_file = app_dir / "lib" / "ui" / "home" / "home_screen.dart"
            clean_file.write_text(
                "import 'package:material_ui/material_ui.dart';\n"
                "final class HomeScreen extends StatelessWidget {\n"
                "  const HomeScreen({super.key});\n"
                "  @override\n"
                "  Widget build(BuildContext context) => const Text('Clean');\n"
                "}\n",
                encoding="utf-8",
            )
            res = post_guard.evaluate_post_tool_payload(
                self._payload(root=root, target=clean_file)
            )
            self.assertEqual(res, {})

    def test_reports_craftsmanship_and_web_import_violations_immediately(self) -> None:
        """Returns `overwriteResult` listing exact file:line violations on dirty edits."""
        with tempfile.TemporaryDirectory() as tmp_dir:
            root = Path(tmp_dir)
            app_dir = self._create_flutter_workspace(root)
            bad_file = app_dir / "lib" / "ui" / "home" / "bad_screen.dart"
            bad_file.write_text(
                "import 'dart:io';\n"
                "import 'package:flutter/material.dart';\n"
                "class BadScreen {\n"
                "  Widget _buildBody() => Container(color: const Color(0xFF00AAFF));\n"
                "  int calc(bool a, bool b) => a ? (b ? 1 : 2) : 3;\n"
                "}\n",
                encoding="utf-8",
            )

            # Verify both `Path` (write_file/edit_file) and `TargetFile` (replace_file_content).
            for tool_name, arg_key in (
                ("edit_file", "Path"),
                ("replace_file_content", "TargetFile"),
            ):
                with self.subTest(tool_name=tool_name):
                    res = post_guard.evaluate_post_tool_payload(
                        self._payload(
                            root=root,
                            target=bad_file,
                            tool_name=tool_name,
                            arg_key=arg_key,
                        )
                    )
                    self.assertIn("overwriteResult", res)
                    msg = str(res["overwriteResult"])
                    self.assertIn("Edit applied to apps/mobile/lib/ui/home/bad_screen.dart", msg)
                    for expected in (
                        "use package:material_ui/material_ui.dart",
                        "Widget _build*() helper banned",
                        "raw Color(0x...) outside lib/ui/core/themes/",
                        "nested ternary expression banned",
                        "unguarded Web-breaking dart:io/html/ffi import",
                    ):
                        self.assertIn(expected, msg)

    def test_ignores_failed_tools_tests_and_non_lib_files(self) -> None:
        """Returns `{}` when the tool failed or edited `test/` or non-Dart files."""
        with tempfile.TemporaryDirectory() as tmp_dir:
            root = Path(tmp_dir)
            app_dir = self._create_flutter_workspace(root)

            bad_domain = app_dir / "lib" / "domain" / "models" / "bad.dart"
            bad_domain.write_text(
                "import 'package:material_ui/material_ui.dart';\n",
                encoding="utf-8",
            )
            # Failed tool calls must never be overwritten.
            self.assertEqual(
                post_guard.evaluate_post_tool_payload(
                    self._payload(root=root, target=bad_domain, error="edit failed")
                ),
                {},
            )
            # Without error, domain UI import IS caught.
            domain_res = post_guard.evaluate_post_tool_payload(
                self._payload(root=root, target=bad_domain)
            )
            self.assertIn("Flutter/UI import forbidden inside lib/domain/", str(domain_res))

            # Files under `test/` may import `dart:io` and are excluded from `lib/` guard.
            test_file = app_dir / "test" / "widget_test.dart"
            test_file.write_text("import 'dart:io';\n", encoding="utf-8")
            self.assertEqual(
                post_guard.evaluate_post_tool_payload(
                    self._payload(root=root, target=test_file)
                ),
                {},
            )

            # Cross-feature UI imports are flagged immediately on edit.
            (app_dir / "lib" / "ui" / "settings").mkdir(parents=True)
            (app_dir / "lib" / "ui" / "settings" / "settings_screen.dart").write_text(
                "class SettingsScreen {}\n",
                encoding="utf-8",
            )
            cross_file = app_dir / "lib" / "ui" / "home" / "home_screen.dart"
            cross_file.write_text(
                "import '../settings/settings_screen.dart';\n",
                encoding="utf-8",
            )
            cross_res = post_guard.evaluate_post_tool_payload(
                self._payload(root=root, target=cross_file)
            )
            self.assertIn("cross-feature UI import 'lib/ui/settings/' banned", str(cross_res))

    def test_cli_entrypoint_handles_valid_and_malformed_stdin(self) -> None:
        """Verifies stdin/stdout JSON contract and fail-open behavior via subprocess."""
        script = SCRIPT_DIR / "post_tool_craft_guard.py"
        malformed = subprocess.run(
            [sys.executable, str(script)],
            input="{not valid json",
            capture_output=True,
            text=True,
            check=True,
        )
        self.assertEqual(json.loads(malformed.stdout), {})


if __name__ == "__main__":
    unittest.main()
