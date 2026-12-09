#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.11"
# dependencies = [
#   "pillow>=10.0.0",
# ]
# ///
"""Unit tests for `_agents/skills/image-asset-generator/scripts/process_images.py`."""

from __future__ import annotations

import contextlib
import io
from pathlib import Path
import sys
import tempfile
import unittest

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import process_images as pi  # noqa: E402

HAS_PILLOW: bool = pi.Image is not None


class SanitizeAndParserTest(unittest.TestCase):
    """Pure-Python tests for stem normalization and CLI target parsing."""

    def test_sanitize_stem_preserves_decimal_dimensions(self) -> None:
        """Preserves decimal tokens like `Icon-App-83.5x83.5@2x` without truncating."""
        self.assertEqual(
            pi.sanitize_stem("Icon-App-83.5x83.5@2x"),
            "Icon-App-83.5x83.5@2x",
        )
        self.assertEqual(
            pi.sanitize_stem("Icon-App-83.5x83.5@2x.png"),
            "Icon-App-83.5x83.5@2x",
        )
        self.assertEqual(
            pi.sanitize_stem("nested/dir/hero.v2.WEBP"),
            "hero.v2",
        )
        self.assertEqual(pi.sanitize_stem("icon_basic"), "icon_basic")

        for invalid in ("", "   ", ".", "..", ".png", ".WEBP"):
            with self.subTest(invalid=invalid):
                with self.assertRaises(ValueError):
                    pi.sanitize_stem(invalid)

    def test_parse_resize_target_handles_original_and_dimensions(self) -> None:
        """Parses valid target specs and rejects malformed dimensions."""
        orig = pi.parse_resize_target("original:apps/mobile/assets/full")
        self.assertIsNone(orig.dimensions)
        self.assertEqual(orig.output_dir, Path("apps/mobile/assets/full"))

        thumb = pi.parse_resize_target("200x200:apps/web/public/thumbs")
        self.assertEqual(thumb.dimensions, (200, 200))
        self.assertEqual(thumb.label, "200x200")

        for bad in ("200x200", "0x100:out", "bad:out", "100x100:"):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    pi.parse_resize_target(bad)


@unittest.skipUnless(HAS_PILLOW, "Pillow not installed in current Python runtime")
class PillowProcessingTest(unittest.TestCase):
    """End-to-end Pillow transcoding and Flutter launcher icon preset tests."""

    def _create_source_rgba_png(self, path: Path, size: int = 512) -> None:
        """Create a deterministic square RGBA PNG with a colored border and mark."""
        assert pi.Image is not None
        assert pi.ImageDraw is not None
        img = pi.Image.new("RGBA", (size, size), (106, 40, 212, 255))
        draw = pi.ImageDraw.Draw(img)
        margin = size // 4
        draw.ellipse(
            (margin, margin, size - margin, size - margin),
            fill=(255, 255, 255, 255),
        )
        img.save(path, format="PNG")

    def test_process_image_targets_preserves_decimal_name_and_headers(self) -> None:
        """Writes `Icon-App-83.5x83.5@2x.png` with valid PNG headers and dimensions."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / "source.png"
            out_dir = root / "out"
            self._create_source_rgba_png(src, size=256)

            written = pi.process_image_targets(
                src,
                [pi.parse_resize_target(f"167x167:{out_dir}")],
                output_name="Icon-App-83.5x83.5@2x",
                fmt=pi.ImageFormat.PNG,
                quality=90,
                bg_hex="#FFFFFF",
            )
            self.assertEqual(len(written), 1)
            out_path, dims = written[0]
            self.assertEqual(out_path.name, "Icon-App-83.5x83.5@2x.png")
            self.assertEqual(dims, (167, 167))
            with contextlib.redirect_stdout(io.StringIO()):
                status = pi.verify_directory_assets(
                    out_dir, pi.ImageFormat.PNG, expected_count=1
                )
            self.assertEqual(status, 0)

    def test_flutter_launcher_icon_preset_generates_all_platforms(self) -> None:
        """Generates verified Android adaptive/legacy, opaque iOS, macOS, and Web icons."""
        assert pi.Image is not None
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / "master_icon.png"
            self._create_source_rgba_png(src, size=512)

            app_dir = root / "apps" / "mobile"
            (app_dir / "android" / "app" / "src" / "main" / "res").mkdir(parents=True)
            (
                app_dir / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
            ).mkdir(parents=True)
            (
                app_dir / "macos" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
            ).mkdir(parents=True)
            (app_dir / "web").mkdir(parents=True)

            stdout_buf = io.StringIO()
            with contextlib.redirect_stdout(stdout_buf):
                exit_code = pi.main(
                    [
                        "--preset",
                        "flutter-launcher-icon",
                        "--input",
                        str(src),
                        "--app-dir",
                        str(app_dir),
                    ]
                )
            self.assertEqual(exit_code, 0)
            self.assertIn("Generated 43 verified Flutter launcher icon file(s).", stdout_buf.getvalue())

            # Android legacy + adaptive + v26 XML.
            xml_path = (
                app_dir
                / "android"
                / "app"
                / "src"
                / "main"
                / "res"
                / "mipmap-anydpi-v26"
                / "ic_launcher.xml"
            )
            self.assertTrue(xml_path.is_file())
            xml_text = xml_path.read_text(encoding="utf-8")
            self.assertIn("@mipmap/ic_launcher_background", xml_text)
            self.assertIn("@mipmap/ic_launcher_foreground", xml_text)

            bg_xxxhdpi = (
                app_dir
                / "android"
                / "app"
                / "src"
                / "main"
                / "res"
                / "mipmap-xxxhdpi"
                / "ic_launcher_background.png"
            )
            with pi.Image.open(bg_xxxhdpi) as bg_img:
                self.assertEqual(bg_img.size, (432, 432))
                self.assertEqual(bg_img.mode, "RGB")
                # Auto-sampled corner background matches source #6A28D4.
                self.assertEqual(bg_img.getpixel((0, 0)), (106, 40, 212))

            # iOS opaque RGB icons including decimal 83.5x83.5@2x.
            ios_835 = (
                app_dir
                / "ios"
                / "Runner"
                / "Assets.xcassets"
                / "AppIcon.appiconset"
                / "Icon-App-83.5x83.5@2x.png"
            )
            self.assertTrue(ios_835.is_file())
            with pi.Image.open(ios_835) as ios_img:
                self.assertEqual(ios_img.size, (167, 167))
                self.assertEqual(ios_img.mode, "RGB")

            # macOS HIG squircle icon retains transparent outer padding.
            macos_512 = (
                app_dir
                / "macos"
                / "Runner"
                / "Assets.xcassets"
                / "AppIcon.appiconset"
                / "app_icon_512.png"
            )
            with pi.Image.open(macos_512) as mac_img:
                self.assertEqual(mac_img.size, (512, 512))
                self.assertEqual(mac_img.mode, "RGBA")
                self.assertEqual(mac_img.getpixel((0, 0))[3], 0)

            # Web favicon + maskable icons.
            self.assertTrue((app_dir / "web" / "favicon.png").is_file())
            self.assertTrue(
                (app_dir / "web" / "icons" / "Icon-maskable-512.png").is_file()
            )


if __name__ == "__main__":
    unittest.main()
