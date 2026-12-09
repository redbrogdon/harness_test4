#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.11"
# dependencies = [
#   "pillow>=10.0.0",
# ]
# ///
"""Cross-platform image transcoding, Lanczos resizing, and Flutter icon generator.

Converts source images into PNG, WebP, or JPEG across one or more target
resolutions (`original` or `<width>x<height>`), exports cross-platform Flutter
launcher icon sets (`--preset flutter-launcher-icon`), and validates binary file
headers so filename extensions always match encoded bytes.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from enum import Enum
from pathlib import Path
import re
from statistics import median
import sys
from typing import Any

try:
    from PIL import Image, ImageColor, ImageDraw
except ImportError:  # Allows pure-Python helper tests without Pillow installed.
    Image = None  # type: ignore[assignment]
    ImageColor = None  # type: ignore[assignment]
    ImageDraw = None  # type: ignore[assignment]


class ImageFormat(str, Enum):
    """Supported output image encodings."""

    PNG = "png"
    WEBP = "webp"
    JPEG = "jpeg"

    @property
    def pillow_format(self) -> str:
        """Return the canonical format identifier expected by `PIL.Image.save`."""
        return self.value.upper()

    @property
    def extension(self) -> str:
        """Return the canonical lowercase file extension including leading dot."""
        if self == ImageFormat.JPEG:
            return ".jpg"
        return f".{self.value}"


@dataclass(frozen=True)
class ResizeTarget:
    """Single output specification mapping a target resolution to a directory."""

    label: str
    dimensions: tuple[int, int] | None
    output_dir: Path


_DIMENSION_RE: re.Pattern[str] = re.compile(r"^(\d+)x(\d+)$", re.IGNORECASE)
_PNG_MAGIC: bytes = b"\x89PNG\r\n\x1a\n"
_JPEG_MAGIC: bytes = b"\xff\xd8\xff"
_KNOWN_IMAGE_EXTENSIONS: frozenset[str] = frozenset(
    {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".ico", ".tif", ".tiff"}
)

_ANDROID_LEGACY_MIPMAPS: tuple[tuple[str, int], ...] = (
    ("mipmap-mdpi", 48),
    ("mipmap-hdpi", 72),
    ("mipmap-xhdpi", 96),
    ("mipmap-xxhdpi", 144),
    ("mipmap-xxxhdpi", 192),
)
_ANDROID_ADAPTIVE_MIPMAPS: tuple[tuple[str, int], ...] = (
    ("mipmap-mdpi", 108),
    ("mipmap-hdpi", 162),
    ("mipmap-xhdpi", 216),
    ("mipmap-xxhdpi", 324),
    ("mipmap-xxxhdpi", 432),
)
_ANDROID_ADAPTIVE_ICON_XML: str = (
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
    '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
    "</adaptive-icon>\n"
)
_IOS_APP_ICONS: tuple[tuple[str, int], ...] = (
    ("Icon-App-20x20@1x", 20),
    ("Icon-App-20x20@2x", 40),
    ("Icon-App-20x20@3x", 60),
    ("Icon-App-29x29@1x", 29),
    ("Icon-App-29x29@2x", 58),
    ("Icon-App-29x29@3x", 87),
    ("Icon-App-40x40@1x", 40),
    ("Icon-App-40x40@2x", 80),
    ("Icon-App-40x40@3x", 120),
    ("Icon-App-60x60@2x", 120),
    ("Icon-App-60x60@3x", 180),
    ("Icon-App-76x76@1x", 76),
    ("Icon-App-76x76@2x", 152),
    ("Icon-App-83.5x83.5@2x", 167),
    ("Icon-App-1024x1024@1x", 1024),
)
_MACOS_APP_ICON_SIZES: tuple[int, ...] = (16, 32, 64, 128, 256, 512, 1024)
_MACOS_HIG_INSET_RATIO: float = 844 / 1024
_MACOS_HIG_CORNER_RATIO: float = 0.2237
_WEB_MASKABLE_SAFE_RATIO: float = 0.80


def _require_pillow() -> None:
    """Guard image manipulation paths when Pillow is unavailable."""
    if Image is None or ImageColor is None or ImageDraw is None:
        raise RuntimeError(
            "Pillow is required for image processing. Run via `uv run` to use "
            "the embedded PEP 723 Pillow dependency."
        )


def parse_resize_target(spec: str) -> ResizeTarget:
    """Parse a `--target <WxH|original>:<out_dir>` CLI argument."""
    if ":" not in spec:
        raise ValueError(
            f"Invalid --target '{spec}'. Expected '<WxH|original>:<out_dir>'."
        )
    size_part, dir_part = spec.split(":", maxsplit=1)
    size_token = size_part.strip().lower()
    out_dir = Path(dir_part.strip())

    if not dir_part.strip():
        raise ValueError(f"Missing output directory in --target '{spec}'.")

    if size_token == "original":
        return ResizeTarget(label="original", dimensions=None, output_dir=out_dir)

    match = _DIMENSION_RE.match(size_token)
    if match is None:
        raise ValueError(
            f"Invalid size '{size_part}' in --target '{spec}'. "
            "Use 'original' or '<width>x<height>' (e.g., '200x200')."
        )

    width = int(match.group(1))
    height = int(match.group(2))
    if width <= 0 or height <= 0:
        raise ValueError(f"Dimensions must be positive integers in '{spec}'.")

    return ResizeTarget(
        label=f"{width}x{height}",
        dimensions=(width, height),
        output_dir=out_dir,
    )


def sanitize_stem(raw_name: str) -> str:
    """Normalize `--name`, stripping directory segments and known image extensions.

    Preserves internal decimal tokens (such as `Icon-App-83.5x83.5@2x`) so iOS
    and retina icon stems are never silently truncated.
    """
    leaf = Path(raw_name.strip()).name
    if not leaf or leaf in {".", ".."} or leaf.lower() in _KNOWN_IMAGE_EXTENSIONS:
        raise ValueError(f"Output --name '{raw_name}' resolved to an empty filename.")
    suffix = Path(leaf).suffix.lower()
    if suffix in _KNOWN_IMAGE_EXTENSIONS:
        stem = leaf[: -len(suffix)]
    else:
        stem = leaf
    if not stem or stem in {".", ".."}:
        raise ValueError(f"Output --name '{raw_name}' resolved to an empty filename.")
    return stem


def _flatten_opaque_rgb(image: Any, *, bg_rgb: tuple[int, int, int]) -> Any:
    """Composite `image` onto an opaque RGB background (stripping any alpha)."""
    _require_pillow()
    if image.mode == "RGB":
        return image.copy()
    rgba_image = image.convert("RGBA")
    background = Image.new("RGB", rgba_image.size, bg_rgb)
    background.paste(rgba_image, mask=rgba_image.getchannel("A"))
    return background


def prepare_color_mode(image: Any, fmt: ImageFormat, bg_hex: str) -> Any:
    """Convert image color mode safely for the requested output encoding."""
    _require_pillow()
    if fmt != ImageFormat.JPEG:
        return image
    if image.mode == "RGB":
        return image
    rgb_color = ImageColor.getrgb(bg_hex)
    return _flatten_opaque_rgb(image, bg_rgb=(rgb_color[0], rgb_color[1], rgb_color[2]))


def has_valid_magic_bytes(file_path: Path, fmt: ImageFormat) -> bool:
    """Verify binary magic-byte signatures match the declared output format."""
    try:
        with file_path.open("rb") as handle:
            header = handle.read(16)
    except OSError:
        return False

    if fmt == ImageFormat.PNG:
        return header.startswith(_PNG_MAGIC)
    if fmt == ImageFormat.JPEG:
        return header.startswith(_JPEG_MAGIC)
    if fmt == ImageFormat.WEBP:
        return len(header) >= 12 and header[:4] == b"RIFF" and header[8:12] == b"WEBP"
    return False


def save_single_target(
    source_image: Any,
    target: ResizeTarget,
    *,
    stem: str,
    fmt: ImageFormat,
    quality: int,
    bg_hex: str,
) -> Path:
    """Resize with Lanczos if needed, encode to `fmt`, and verify magic bytes."""
    _require_pillow()
    target.output_dir.mkdir(parents=True, exist_ok=True)
    dest_path = target.output_dir / f"{stem}{fmt.extension}"

    working = (
        source_image.copy()
        if target.dimensions is None
        else source_image.resize(target.dimensions, Image.Resampling.LANCZOS)
    )
    prepared = prepare_color_mode(working, fmt, bg_hex)

    save_kwargs: dict[str, int | bool] = {}
    if fmt == ImageFormat.PNG:
        save_kwargs["optimize"] = True
    else:
        save_kwargs["quality"] = quality

    prepared.save(dest_path, format=fmt.pillow_format, **save_kwargs)

    if not has_valid_magic_bytes(dest_path, fmt):
        raise RuntimeError(
            f"Magic-byte verification failed after saving '{dest_path}'."
        )
    return dest_path


def process_image_targets(
    input_path: Path,
    targets: list[ResizeTarget],
    *,
    output_name: str,
    fmt: ImageFormat,
    quality: int,
    bg_hex: str,
) -> list[tuple[Path, tuple[int, int]]]:
    """Open `input_path` once and generate all requested target outputs."""
    _require_pillow()
    if not input_path.is_file():
        raise FileNotFoundError(f"Input image does not exist: {input_path}")

    stem = sanitize_stem(output_name)
    written: list[tuple[Path, tuple[int, int]]] = []

    with Image.open(input_path) as raw_img:
        raw_img.load()
        for target in targets:
            dest = save_single_target(
                raw_img,
                target,
                stem=stem,
                fmt=fmt,
                quality=quality,
                bg_hex=bg_hex,
            )
            final_dims = target.dimensions if target.dimensions else raw_img.size
            written.append((dest, final_dims))

    return written


def _sample_corner_bg_rgb(image: Any) -> tuple[int, int, int]:
    """Sample median RGB from the four outer corners for seamless icon padding."""
    rgb = image.convert("RGB")
    width, height = rgb.size
    corners = [
        rgb.getpixel((0, 0)),
        rgb.getpixel((width - 1, 0)),
        rgb.getpixel((0, height - 1)),
        rgb.getpixel((width - 1, height - 1)),
    ]
    return (
        int(median(px[0] for px in corners)),
        int(median(px[1] for px in corners)),
        int(median(px[2] for px in corners)),
    )


def _resolve_launcher_bg_rgb(
    source_image: Any,
    bg_color: str | None,
) -> tuple[int, int, int]:
    """Resolve launcher background RGB from explicit hex or corner sampling."""
    if not bg_color or bg_color.strip().lower() == "auto":
        return _sample_corner_bg_rgb(source_image)
    rgb = ImageColor.getrgb(bg_color.strip())
    return (rgb[0], rgb[1], rgb[2])


def _render_centered_canvas(
    image: Any,
    *,
    size: int,
    scale: float,
    bg_rgba: tuple[int, int, int, int],
) -> Any:
    """Scale `image` into a centered safe zone on a `(size, size)` RGBA canvas."""
    inner_size = max(1, round(size * scale))
    resized = image.convert("RGBA").resize(
        (inner_size, inner_size),
        Image.Resampling.LANCZOS,
    )
    canvas = Image.new("RGBA", (size, size), bg_rgba)
    offset = (size - inner_size) // 2
    canvas.paste(resized, (offset, offset), mask=resized.getchannel("A"))
    return canvas


def _render_macos_hig_squircle(image: Any, *, size: int) -> Any:
    """Render a macOS HIG-padded rounded-square icon on a transparent canvas."""
    # Supersample 4x before downsampling so curved corners stay anti-aliased.
    hi_size = max(size * 4, 256)
    inner_size = max(1, round(hi_size * _MACOS_HIG_INSET_RATIO))
    radius = max(1, round(inner_size * _MACOS_HIG_CORNER_RATIO))

    artwork = image.convert("RGBA").resize(
        (inner_size, inner_size),
        Image.Resampling.LANCZOS,
    )
    mask = Image.new("L", (inner_size, inner_size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, inner_size - 1, inner_size - 1),
        radius=radius,
        fill=255,
    )

    clipped = Image.new("RGBA", (inner_size, inner_size), (0, 0, 0, 0))
    clipped.paste(artwork, (0, 0), mask=mask)

    hi_canvas = Image.new("RGBA", (hi_size, hi_size), (0, 0, 0, 0))
    offset = (hi_size - inner_size) // 2
    hi_canvas.paste(clipped, (offset, offset), mask=clipped.getchannel("A"))
    return hi_canvas.resize((size, size), Image.Resampling.LANCZOS)


def _save_verified_png(
    image: Any,
    dest_path: Path,
    *,
    expected_size: tuple[int, int],
    require_opaque: bool = False,
) -> Path:
    """Save an optimized PNG and verify header, pixel dimensions, and opacity."""
    dest_path.parent.mkdir(parents=True, exist_ok=True)
    image.save(dest_path, format="PNG", optimize=True)

    if not has_valid_magic_bytes(dest_path, ImageFormat.PNG):
        raise RuntimeError(f"PNG header check failed for '{dest_path}'.")

    with Image.open(dest_path) as saved:
        if saved.size != expected_size:
            raise RuntimeError(
                f"Dimension mismatch for '{dest_path}': expected "
                f"{expected_size}, got {saved.size}."
            )
        if require_opaque and saved.mode != "RGB":
            raise RuntimeError(
                f"Expected opaque RGB icon at '{dest_path}', got mode '{saved.mode}'."
            )
    return dest_path


def _generate_android_launcher_icons(
    *,
    base_rgba: Any,
    foreground_rgba: Any,
    bg_rgb: tuple[int, int, int],
    foreground_scale: float,
    res_dir: Path,
) -> list[tuple[Path, tuple[int, int]]]:
    """Generate Android legacy mipmaps, adaptive foreground/background, and XML."""
    written: list[tuple[Path, tuple[int, int]]] = []
    for folder, size in _ANDROID_LEGACY_MIPMAPS:
        legacy = base_rgba.resize((size, size), Image.Resampling.LANCZOS)
        dest = _save_verified_png(
            legacy,
            res_dir / folder / "ic_launcher.png",
            expected_size=(size, size),
        )
        written.append((dest, (size, size)))

    for folder, size in _ANDROID_ADAPTIVE_MIPMAPS:
        bg_img = Image.new("RGB", (size, size), bg_rgb)
        bg_dest = _save_verified_png(
            bg_img,
            res_dir / folder / "ic_launcher_background.png",
            expected_size=(size, size),
            require_opaque=True,
        )
        written.append((bg_dest, (size, size)))

        fg_img = _render_centered_canvas(
            foreground_rgba,
            size=size,
            scale=foreground_scale,
            bg_rgba=(0, 0, 0, 0),
        )
        fg_dest = _save_verified_png(
            fg_img,
            res_dir / folder / "ic_launcher_foreground.png",
            expected_size=(size, size),
        )
        written.append((fg_dest, (size, size)))

    xml_path = res_dir / "mipmap-anydpi-v26" / "ic_launcher.xml"
    xml_path.parent.mkdir(parents=True, exist_ok=True)
    xml_path.write_text(_ANDROID_ADAPTIVE_ICON_XML, encoding="utf-8")
    written.append((xml_path, (0, 0)))
    return written


def _generate_ios_launcher_icons(
    *,
    opaque_source: Any,
    appiconset_dir: Path,
) -> list[tuple[Path, tuple[int, int]]]:
    """Generate opaque RGB iOS AppIcon PNGs (including decimal `83.5x83.5@2x`)."""
    written: list[tuple[Path, tuple[int, int]]] = []
    for raw_stem, size in _IOS_APP_ICONS:
        stem = sanitize_stem(raw_stem)
        resized = opaque_source.resize((size, size), Image.Resampling.LANCZOS)
        dest = _save_verified_png(
            resized,
            appiconset_dir / f"{stem}.png",
            expected_size=(size, size),
            require_opaque=True,
        )
        written.append((dest, (size, size)))
    return written


def _generate_macos_launcher_icons(
    *,
    opaque_source: Any,
    appiconset_dir: Path,
) -> list[tuple[Path, tuple[int, int]]]:
    """Generate macOS HIG-padded rounded-square launcher icons (`16`..`1024`)."""
    written: list[tuple[Path, tuple[int, int]]] = []
    for size in _MACOS_APP_ICON_SIZES:
        squircle = _render_macos_hig_squircle(opaque_source, size=size)
        dest = _save_verified_png(
            squircle,
            appiconset_dir / f"app_icon_{size}.png",
            expected_size=(size, size),
        )
        written.append((dest, (size, size)))
    return written


def _generate_web_launcher_icons(
    *,
    base_rgba: Any,
    bg_rgb: tuple[int, int, int],
    web_dir: Path,
) -> list[tuple[Path, tuple[int, int]]]:
    """Generate Flutter Web `favicon.png`, standard PWA icons, and maskable icons."""
    written: list[tuple[Path, tuple[int, int]]] = []
    standard_targets = (
        (web_dir / "favicon.png", 32),
        (web_dir / "icons" / "Icon-192.png", 192),
        (web_dir / "icons" / "Icon-512.png", 512),
    )
    for dest_path, size in standard_targets:
        resized = base_rgba.resize((size, size), Image.Resampling.LANCZOS)
        dest = _save_verified_png(resized, dest_path, expected_size=(size, size))
        written.append((dest, (size, size)))

    bg_rgba = (bg_rgb[0], bg_rgb[1], bg_rgb[2], 255)
    for size in (192, 512):
        maskable = _render_centered_canvas(
            base_rgba,
            size=size,
            scale=_WEB_MASKABLE_SAFE_RATIO,
            bg_rgba=bg_rgba,
        )
        dest = _save_verified_png(
            maskable,
            web_dir / "icons" / f"Icon-maskable-{size}.png",
            expected_size=(size, size),
        )
        written.append((dest, (size, size)))
    return written


def generate_flutter_launcher_icons(
    input_path: Path,
    app_dir: Path,
    *,
    foreground_input: Path | None = None,
    bg_color: str | None = None,
    foreground_scale: float = 0.72,
) -> list[tuple[Path, tuple[int, int]]]:
    """Generate cross-platform Flutter launcher icons for all enabled platforms."""
    _require_pillow()
    if not input_path.is_file():
        raise FileNotFoundError(f"Input icon does not exist: {input_path}")
    if not app_dir.is_dir():
        raise FileNotFoundError(f"Flutter app directory does not exist: {app_dir}")
    if not 0.4 <= foreground_scale <= 1.0:
        raise ValueError("--foreground-scale must be between 0.4 and 1.0.")
    if foreground_input is not None and not foreground_input.is_file():
        raise FileNotFoundError(
            f"Adaptive foreground icon does not exist: {foreground_input}"
        )

    with Image.open(input_path) as raw_img:
        raw_img.load()
        base_rgba = raw_img.convert("RGBA")
        bg_rgb = _resolve_launcher_bg_rgb(raw_img, bg_color)
        opaque_source = _flatten_opaque_rgb(raw_img, bg_rgb=bg_rgb)

    if foreground_input is not None:
        with Image.open(foreground_input) as fg_img:
            fg_img.load()
            foreground_rgba = fg_img.convert("RGBA")
    else:
        foreground_rgba = base_rgba

    written: list[tuple[Path, tuple[int, int]]] = []

    android_res = app_dir / "android" / "app" / "src" / "main" / "res"
    if android_res.is_dir():
        written.extend(
            _generate_android_launcher_icons(
                base_rgba=base_rgba,
                foreground_rgba=foreground_rgba,
                bg_rgb=bg_rgb,
                foreground_scale=foreground_scale,
                res_dir=android_res,
            )
        )

    ios_icons = (
        app_dir / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    )
    if ios_icons.is_dir():
        written.extend(
            _generate_ios_launcher_icons(
                opaque_source=opaque_source,
                appiconset_dir=ios_icons,
            )
        )

    macos_icons = (
        app_dir / "macos" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    )
    if macos_icons.is_dir():
        written.extend(
            _generate_macos_launcher_icons(
                opaque_source=opaque_source,
                appiconset_dir=macos_icons,
            )
        )

    web_dir = app_dir / "web"
    if web_dir.is_dir():
        written.extend(
            _generate_web_launcher_icons(
                base_rgba=base_rgba,
                bg_rgb=bg_rgb,
                web_dir=web_dir,
            )
        )

    if not written:
        raise ValueError(
            "No Flutter platform icon directories (android/ios/macos/web) "
            f"found under '{app_dir}'."
        )
    return written


def verify_directory_assets(
    directory: Path,
    fmt: ImageFormat,
    *,
    expected_count: int | None = None,
) -> int:
    """Validate asset count and binary headers for all matching files in `directory`."""
    if not directory.is_dir():
        print(f"Error: target directory does not exist: {directory}", file=sys.stderr)
        return 1

    allowed_suffixes = (
        {".jpg", ".jpeg"} if fmt == ImageFormat.JPEG else {fmt.extension}
    )
    candidates = sorted(
        path
        for path in directory.iterdir()
        if path.is_file() and path.suffix.lower() in allowed_suffixes
    )

    invalid = [
        path.name for path in candidates if not has_valid_magic_bytes(path, fmt)
    ]
    if invalid:
        print(
            f"FAIL: {len(invalid)} file(s) in {directory} failed {fmt.value.upper()} "
            f"header check: {', '.join(invalid)}",
            file=sys.stderr,
        )
        return 1

    if expected_count is not None and len(candidates) != expected_count:
        print(
            f"FAIL: Expected {expected_count} {fmt.value.upper()} file(s) in "
            f"{directory}, found {len(candidates)}.",
            file=sys.stderr,
        )
        return 1

    print(
        f"PASS: Verified {len(candidates)} valid {fmt.value.upper()} asset(s) in {directory}."
    )
    return 0


def build_parser() -> argparse.ArgumentParser:
    """Construct the CLI argument parser for processing, presets, or verifying assets."""
    parser = argparse.ArgumentParser(
        description=(
            "Transcode, resize, and generate cross-platform image assets "
            "using Pillow Lanczos."
        ),
    )
    parser.add_argument(
        "--input",
        type=Path,
        help="Source image file path produced by generate_image.",
    )
    parser.add_argument(
        "--name",
        type=str,
        help="Base filename/slug for generated output files (extension applied automatically).",
    )
    parser.add_argument(
        "--format",
        choices=[f.value for f in ImageFormat],
        default=ImageFormat.PNG.value,
        help="Output image format: png (default), webp, or jpeg.",
    )
    parser.add_argument(
        "--quality",
        type=int,
        default=90,
        help="Encoder quality (1-100) for webp and jpeg outputs (default: 90).",
    )
    parser.add_argument(
        "--bg-color",
        type=str,
        default=None,
        help=(
            "Hex background color (default: '#FFFFFF' for JPEG flattening, or "
            "'auto' corner-pixel sampling for --preset flutter-launcher-icon)."
        ),
    )
    parser.add_argument(
        "--target",
        action="append",
        default=[],
        metavar="SPEC",
        help="Repeatable output spec '<WxH|original>:<out_dir>' (e.g., 200x200:apps/web/public/thumbs).",
    )
    parser.add_argument(
        "--preset",
        choices=["flutter-launcher-icon"],
        default=None,
        help="Run a built-in multi-platform asset preset (e.g., flutter-launcher-icon).",
    )
    parser.add_argument(
        "--app-dir",
        type=Path,
        default=None,
        help="Flutter app directory (e.g., apps/mobile) required with --preset flutter-launcher-icon.",
    )
    parser.add_argument(
        "--foreground-input",
        type=Path,
        default=None,
        help="Optional transparent foreground image for Android adaptive icons.",
    )
    parser.add_argument(
        "--foreground-scale",
        type=float,
        default=0.72,
        help="Safe-zone scale factor (0.4-1.0, default: 0.72) for Android adaptive foreground.",
    )
    parser.add_argument(
        "--verify-dir",
        type=Path,
        default=None,
        help="Verify binary headers (and optional --expected-count) of existing assets in a directory.",
    )
    parser.add_argument(
        "--expected-count",
        type=int,
        default=None,
        help="Expected asset file count when running with --verify-dir.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint supporting asset transcoding, Flutter icon presets, and verification."""
    parser = build_parser()
    args = parser.parse_args(argv if argv is not None else sys.argv[1:])
    fmt = ImageFormat(args.format)

    if not 1 <= args.quality <= 100:
        print("Error: --quality must be between 1 and 100.", file=sys.stderr)
        return 1

    if args.verify_dir is not None:
        return verify_directory_assets(
            args.verify_dir,
            fmt,
            expected_count=args.expected_count,
        )

    if args.preset == "flutter-launcher-icon":
        if args.input is None or args.app_dir is None:
            parser.error(
                "--input and --app-dir are required with --preset flutter-launcher-icon."
            )
        try:
            written = generate_flutter_launcher_icons(
                args.input,
                args.app_dir,
                foreground_input=args.foreground_input,
                bg_color=args.bg_color,
                foreground_scale=args.foreground_scale,
            )
        except (FileNotFoundError, ValueError, RuntimeError, OSError) as exc:
            print(f"Error: {exc}", file=sys.stderr)
            return 1

        for path, (width, height) in written:
            if width == 0 and height == 0:
                print(f"Wrote {path} (XML)")
            else:
                print(f"Wrote {path} ({width}x{height}, PNG)")
        print(f"Generated {len(written)} verified Flutter launcher icon file(s).")
        return 0

    if args.input is None or not args.name or not args.target:
        parser.error(
            "--input, --name, and at least one --target are required unless "
            "--verify-dir or --preset is used."
        )

    try:
        targets = [parse_resize_target(raw) for raw in args.target]
        written = process_image_targets(
            args.input,
            targets,
            output_name=args.name,
            fmt=fmt,
            quality=args.quality,
            bg_hex=args.bg_color or "#FFFFFF",
        )
    except (FileNotFoundError, ValueError, RuntimeError, OSError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1

    for path, (width, height) in written:
        print(f"Wrote {path} ({width}x{height}, {fmt.value.upper()})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
