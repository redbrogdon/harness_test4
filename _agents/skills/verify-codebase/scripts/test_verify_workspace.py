#!/usr/bin/env python3
"""Unit tests for deterministic checks in `verify_workspace.py`.

Validates Dart nested-ternary detection (including null-safety false-positive
guards), Flutter craftsmanship & layer checks (`_build*()`, domain UI imports,
deprecated `material.dart`, raw `Color(0x...)`), and locked-spec `TBD` hygiene.
"""

from __future__ import annotations

from pathlib import Path
import sys
import tempfile
import unittest

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import verify_workspace as vw  # noqa: E402


class NestedTernaryScannerTest(unittest.TestCase):
    """Verifies `find_nested_ternaries_in_dart` catches nesting without false positives."""

    def test_allows_single_and_sibling_ternaries_and_null_safety(self) -> None:
        """Accepts nullable types, null-aware ops, sibling ternaries, and strings."""
        clean_dart = """
        // a ? b ? c : d : e (comment must be ignored)
        /* multi-line
           x ? y ? 1 : 2 : 3 */
        final String? maybeTitle = item?.title ?? 'fallback';
        final void Function()? callback = enabled ? onTap : null;
        final List<int?> values = <int?>[?nullableInt];
        final String literal = 'isReady ? (a ? b : c) : d';
        final Widget icon = Row(
          children: <Widget>[
            Icon(isDone ? Icons.check : Icons.close, color: active ? c1 : c2),
            Text(count == 1 ? '1 day' : '$count days'),
          ],
        );
        """
        self.assertEqual(vw.find_nested_ternaries_in_dart(clean_dart), [])

    def test_detects_nested_ternary_in_then_and_else_branches(self) -> None:
        """Flags parenthesized, chained else-branch, and widget-arg nested ternaries."""
        nested_dart = """
        final int a = flag1 ? (flag2 ? 1 : 2) : 3;
        final int b = flag1 ? 1 : flag2 ? 2 : 3;
        final Widget w = isDone
            ? Icon(Icons.check, color: isDark ? white : black)
            : const SizedBox.shrink();
        """
        lines = vw.find_nested_ternaries_in_dart(nested_dart)
        self.assertEqual(lines, [2, 3, 5])


class FlutterCraftsmanshipCheckTest(unittest.TestCase):
    """Verifies `check_flutter_craftsmanship` rules in `local` and `strict` modes."""

    def _scaffold_app(self, root: Path, *, with_design_system: bool = True) -> Path:
        """Create a minimal Flutter app layout inside `root`."""
        app_dir = root / "apps" / "mobile"
        (app_dir / "lib" / "domain" / "models").mkdir(parents=True)
        (app_dir / "lib" / "ui" / "core" / "themes").mkdir(parents=True)
        (app_dir / "lib" / "ui" / "home").mkdir(parents=True)
        (app_dir / "pubspec.yaml").write_text(
            "name: sample_app\ndependencies:\n  flutter:\n    sdk: flutter\n  material_ui: ^1.12.0\n",
            encoding="utf-8",
        )
        if with_design_system:
            (root / "docs").mkdir(exist_ok=True)
            (root / "docs" / "design-system.md").write_text(
                "# Design System\n",
                encoding="utf-8",
            )
        return app_dir

    def test_clean_flutter_app_passes_strict(self) -> None:
        """Passes when theme hex colors stay in `themes/` and domain stays pure Dart."""
        with tempfile.TemporaryDirectory() as tmp_dir:
            root = Path(tmp_dir)
            app_dir = self._scaffold_app(root)
            (app_dir / "lib" / "domain" / "models" / "item.dart").write_text(
                "final class const Item({required final String id}) { this; }\n",
                encoding="utf-8",
            )
            (app_dir / "lib" / "ui" / "core" / "themes" / "palette.dart").write_text(
                "import 'package:material_ui/material_ui.dart';\nconst Color brand = Color(0xFF2A5D52);\n",
                encoding="utf-8",
            )
            (app_dir / "lib" / "ui" / "home" / "home_screen.dart").write_text(
                "import 'package:material_ui/material_ui.dart';\n"
                "final class HomeScreen extends StatelessWidget {\n"
                "  const HomeScreen({super.key});\n"
                "  @override\n"
                "  Widget build(BuildContext context) => const Text('Hello');\n"
                "}\n",
                encoding="utf-8",
            )

            status, _, _, details = vw.check_flutter_craftsmanship(
                app_dir,
                root,
                vw.VerifyMode.STRICT,
            )
            self.assertEqual(status, vw.CheckStatus.PASS, details)

    def test_flags_all_deterministic_violations(self) -> None:
        """Flags `_build*()`, domain UI imports, `material.dart`, raw hex, and nested ternary."""
        with tempfile.TemporaryDirectory() as tmp_dir:
            root = Path(tmp_dir)
            app_dir = self._scaffold_app(root)
            (app_dir / "lib" / "domain" / "models" / "bad.dart").write_text(
                "import 'package:material_ui/material_ui.dart';\n",
                encoding="utf-8",
            )
            (app_dir / "lib" / "ui" / "home" / "bad_screen.dart").write_text(
                "import 'package:flutter/material.dart';\n"
                "class BadScreen {\n"
                "  Widget _buildHeader() => Container(color: const Color(0xFF123456));\n"
                "  int score(bool a, bool b) => a ? (b ? 1 : 2) : 3;\n"
                "}\n",
                encoding="utf-8",
            )

            local_status, _, _, local_details = vw.check_flutter_craftsmanship(
                app_dir,
                root,
                vw.VerifyMode.LOCAL,
            )
            strict_status, _, _, strict_details = vw.check_flutter_craftsmanship(
                app_dir,
                root,
                vw.VerifyMode.STRICT,
            )
            self.assertEqual(local_status, vw.CheckStatus.WARN)
            self.assertEqual(strict_status, vw.CheckStatus.FAIL)
            for snippet in (
                "Flutter/UI import forbidden inside lib/domain/",
                "use package:material_ui/material_ui.dart",
                "Widget _build*() helper banned",
                "raw Color(0x...) outside lib/ui/core/themes/",
                "nested ternary expression banned",
            ):
                self.assertIn(snippet, strict_details)
                self.assertIn(snippet, local_details)

    def test_flags_cross_feature_ui_imports_and_import_cycles(self) -> None:
        """Blocks sibling feature UI imports, core->feature imports, and cycles."""
        with tempfile.TemporaryDirectory() as tmp_dir:
            root = Path(tmp_dir)
            app_dir = self._scaffold_app(root)
            (app_dir / "lib" / "ui" / "shared").mkdir(parents=True)
            (app_dir / "lib" / "ui" / "profile").mkdir(parents=True)
            (app_dir / "lib" / "domain" / "models" / "a.dart").write_text(
                "import 'b.dart';\n",
                encoding="utf-8",
            )
            (app_dir / "lib" / "domain" / "models" / "b.dart").write_text(
                "import 'package:sample_app/domain/models/a.dart';\n",
                encoding="utf-8",
            )
            # Allowed: feature importing lib/ui/shared/
            (app_dir / "lib" / "ui" / "shared" / "badge.dart").write_text(
                "import '../home/home_screen.dart';\n",  # Forbidden: shared -> feature
                encoding="utf-8",
            )
            (app_dir / "lib" / "ui" / "profile" / "profile_screen.dart").write_text(
                "import '../shared/badge.dart';\n",
                encoding="utf-8",
            )
            # Forbidden: sibling feature import via package URI
            (app_dir / "lib" / "ui" / "home" / "home_screen.dart").write_text(
                "import 'package:sample_app/ui/profile/profile_screen.dart';\n",
                encoding="utf-8",
            )

            status, _, _, details = vw.check_flutter_craftsmanship(
                app_dir,
                root,
                vw.VerifyMode.STRICT,
            )
            self.assertEqual(status, vw.CheckStatus.FAIL)
            self.assertIn("cross-feature UI import 'lib/ui/profile/' banned", details)
            self.assertIn(
                "lib/ui/shared/ must not import feature slice 'lib/ui/home/'",
                details,
            )
            self.assertIn(
                "circular import: lib/domain/models/a.dart -> lib/domain/models/b.dart -> lib/domain/models/a.dart",
                details,
            )


class LockedSpecsHygieneTest(unittest.TestCase):
    """Verifies `check_locked_specs_hygiene` checks locked specs while ignoring drafts."""

    def test_ignores_draft_specs_and_flags_locked_tbd(self) -> None:
        """Skips `Status: Draft` specs and fails locked specs containing `TBD`."""
        with tempfile.TemporaryDirectory() as tmp_dir:
            root = Path(tmp_dir)
            draft_dir = root / "docs" / "specs" / "draft-feat"
            locked_dir = root / "docs" / "specs" / "locked-feat"
            draft_dir.mkdir(parents=True)
            locked_dir.mkdir(parents=True)

            (draft_dir / "contract.md").write_text(
                "# Contract\n- **Status:** `Draft`\nSchema: TBD\n",
                encoding="utf-8",
            )
            (locked_dir / "contract.md").write_text(
                "# Contract\n- **Status:** `Locked`\n```text\nTBD inside fence ok\n```\nError code: TBD\n",
                encoding="utf-8",
            )

            result = vw.check_locked_specs_hygiene(root, vw.VerifyMode.STRICT, [])
            self.assertIsNotNone(result)
            assert result is not None
            self.assertEqual(result.status, vw.CheckStatus.FAIL)
            self.assertIn("docs/specs/locked-feat/contract.md:6", result.details)
            self.assertNotIn("draft-feat", result.details)


if __name__ == "__main__":
    unittest.main()
