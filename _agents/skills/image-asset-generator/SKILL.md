---
name: image-asset-generator
description: >-
  Self-contained batch workflow for interviewing users on visual style,
  generating custom UI illustrations/icons/photos in safe batches of 5-10, and
  transcoding/resizing them cross-platform using Pillow and Lanczos resampling.
---

# Image Asset Generator

Generate visually cohesive batches of custom UI images, icons, avatars, or product photography and convert/resize them cleanly into monorepo client directories (`apps/<name>/assets/...` or `apps/<name>/public/...`) without relying on OS-specific utilities.

---

## Workflow

### Phase 1: Visual & Technical Interview
Before calling `generate_image`, briefly interview the user (using `ask_question` or concise direct questions) to lock visual consistency and output targets across the entire batch:

1. **Aesthetic & Style Anchor:**
   - **Style / Medium:** Studio photography, 3D clay/isometric render, flat vector illustration, minimalist line icon, pixel art, etc.
   - **Lighting:** Soft diffused daylight, dramatic rim/key light, crisp studio flat lighting.
   - **Color Palette:** Brand colors, moody dark-slate, warm pastel, high-contrast vibrant, or monochromatic.
   - **Background:** Solid studio white, dark textured slate, warm wood, or clean isolated neutral backdrop.
2. **Technical Output Specs:**
   - **Format:** `png` (default for crisp UI assets/alpha), `webp` (recommended for lightweight web/mobile photos), or `jpeg`.
   - **Target Resolutions:** e.g., `original` (`1024x1024`), `512x512` (`2.0x` Retina), `200x200` thumbnails, or Flutter `1.0x`/`2.0x`/`3.0x` density folders.
3. **Asset Inventory:**
   - Obtain the exact item list and canonical slugs (either provided directly by the user or read from an existing seed file, enum, or `docs/specs/<feature>/ux.md`).
4. **Monorepo Target Directories:**
   - **Flutter (`apps/<flutter-app>/`):** e.g., `apps/mobile/assets/images/full` and `apps/mobile/assets/images/thumbs` (remember to register new asset directories under `flutter.assets` in `apps/<flutter-app>/pubspec.yaml`).
   - **React (`apps/<react-app>/`):** e.g., `apps/web/public/assets/images` (static URL references) or `apps/web/src/assets/images` (bundled imports).

---

### Phase 2: Batch Generation (5–10 Assets per Batch)
To prevent API rate limits or tool timeouts, generate assets in batches of **5 to 10 images** at a time:

1. **Compose a Locked Style Template:** Combine the Phase 1 aesthetic choices into a shared prompt suffix/prefix so every asset in the set looks like part of one cohesive collection.
2. **Generate via `generate_image`:** Call `generate_image` with descriptive `ImageName` slugs (lowercase underscores, max 3 words) and matching `AspectRatio` (e.g., `1:1`, `16:9`, `4:3`).
3. **Track Batch Progress:** Keep a checklist of completed vs. remaining items across batches.

---

### Phase 3: Cross-Platform Transcoding & Lanczos Resizing
Never use macOS-only `sips`, require system `imagemagick`, or rename `.jpg` files to `.png` without real format transcoding. Always run the bundled PEP 723 Pillow script via `uv run`:

```bash
uv run _agents/skills/image-asset-generator/scripts/process_images.py \
  --input "/absolute/path/to/generated_artifact.png" \
  --name "espresso_macchiato" \
  --format webp \
  --target "original:apps/mobile/assets/images/full" \
  --target "400x400:apps/mobile/assets/images/cards" \
  --target "200x200:apps/mobile/assets/images/thumbs"
```

Key capabilities of `process_images.py`:
- Automatically installs `pillow` in an isolated ephemeral environment via PEP 723 script metadata (`uv run`).
- Uses high-quality `Image.Resampling.LANCZOS` downsampling for sharp thumbnails and density variants.
- Preserves decimal tokens in `--name` (e.g., `Icon-App-83.5x83.5@2x`) by stripping only recognized image extensions.
- Safely composites alpha channels onto a solid background (`--bg-color`, default `#FFFFFF`) when transcoding `RGBA` sources into `jpeg`.
- Verifies output magic-byte file headers immediately after writing each file.

### Phase 3B: Cross-Platform Flutter Launcher Icon Preset (`--preset flutter-launcher-icon`)
When generating a Flutter app launcher icon (typically during Milestone 0 in `_agents/skills/design-system-workbench/SKILL.md`), prompt `generate_image` (`AspectRatio: "1:1"`) to keep the central emblem inside the **inner `65%` safe zone** on a clean solid/uniform outer backdrop so both full-bleed crops and adaptive launcher masks stay unclipped with zero visible seam.

Export all enabled platforms in a single verified command:

```bash
uv run _agents/skills/image-asset-generator/scripts/process_images.py \
  --preset flutter-launcher-icon \
  --input "/absolute/path/to/winning_icon.png" \
  --app-dir "apps/<app_name>" \
  --bg-color "#6A28D4"   # Optional; omit (or pass 'auto') to sample median corner RGB
```

*(Pass `--foreground-input /path/to/transparent_mark.png` when using a separate transparent foreground layer, or `--foreground-scale 0.72` to tune Android's `72dp/108dp` safe-zone inset.)*

In one pass, `--preset flutter-launcher-icon` populates and verifies only the platforms present under `apps/<app_name>/`:
- **Android:** Legacy `mipmap-{mdpi..xxxhdpi}/ic_launcher.png` (`48`–`192`), adaptive `ic_launcher_foreground.png` + `ic_launcher_background.png` (`108`–`432`), and `mipmap-anydpi-v26/ic_launcher.xml`.
- **iOS:** All 15 **opaque RGB** (zero-alpha) PNGs in `AppIcon.appiconset/` (including `Icon-App-83.5x83.5@2x.png`).
- **macOS:** All 7 HIG-padded rounded-square (squircle) PNGs (`app_icon_16.png`..`app_icon_1024.png`).
- **Web:** `web/favicon.png` (`32x32`), `web/icons/Icon-{192,512}.png`, and `web/icons/Icon-maskable-{192,512}.png` (`80%` maskable safe zone).

---

### Phase 4: File Header & Count Verification
After all batches complete, run the built-in directory verifier for every target folder to confirm zero missing items and genuine binary headers matching file extensions:

```bash
uv run _agents/skills/image-asset-generator/scripts/process_images.py \
  --verify-dir "apps/mobile/assets/images/thumbs" \
  --format webp \
  --expected-count 12
```

Finally:
1. If targeting Flutter, ensure `apps/<name>/pubspec.yaml` lists any new `assets/` directories under `flutter: assets:` (platform launcher icons live in native `android/`, `ios/`, `macos/`, and `web/` folders and need no `pubspec.yaml` entry).
2. Summarize generated asset counts, formats, dimensions, and output paths for the user.

---

## Common Mistakes to Avoid
- **Generating 20+ images in a single turn:** Always cap batches at 5–10 `generate_image` calls per turn.
- **Renaming extensions instead of transcoding:** `generate_image` outputs may be JPEG or PNG regardless of prompt; always run `process_images.py` so binary headers match `.png` / `.webp` / `.jpg`.
- **Shipping transparent iOS icons or unpadded Android adaptive icons:** Use `--preset flutter-launcher-icon` so iOS icons are strictly opaque RGB and Android adaptive foregrounds respect the circular/squircle mask safe zone.
- **Hardcoding OS image tools:** Never call `sips` or `convert`; `uv run .../process_images.py` works identically across macOS, Linux, and Windows.
