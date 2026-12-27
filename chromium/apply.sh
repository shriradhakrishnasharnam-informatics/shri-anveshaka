#!/usr/bin/env bash
# Shriradhakrishnasharnam Informatics — Shri Software Ecosystem
# Copyright (C) 2026 B. R. Shriradhakrishnasharnam / Shriradhakrishnasharnam Informatics
# SPDX-License-Identifier: AGPL-3.0-or-later

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_DIR="${1:-${CHROMIUM_SRC:-src}}"
PATCH_DIR="${REPO_ROOT}/chromium/patches"
ICON_DIR="${REPO_ROOT}/assets/icons"

if [[ ! -d "${SRC_DIR}" ]]; then
  echo "ERROR: Chromium source directory not found: ${SRC_DIR}" >&2
  exit 1
fi

echo "==> Applying Shri Anveshaka patch series to ${SRC_DIR}"
shopt -s nullglob
PATCHES=("${PATCH_DIR}"/*.patch)
if [[ ${#PATCHES[@]} -eq 0 ]]; then
  echo "ERROR: No patches found in ${PATCH_DIR}" >&2
  exit 1
fi

for patch_file in "${PATCHES[@]}"; do
  name="$(basename "${patch_file}")"
  echo "  -> Checking ${name}"
  if patch -d "${SRC_DIR}" -p1 --reverse --dry-run --silent < "${patch_file}" >/dev/null 2>&1; then
    echo "     [skip] Already applied: ${name}"
    continue
  fi
  echo "  -> Applying ${name}"
  patch -d "${SRC_DIR}" -p1 --forward --batch < "${patch_file}"
done

RES_BASE_DIR="${SRC_DIR}/chrome/android/java/res_base"
RES_CHROMIUM_DIR="${SRC_DIR}/chrome/android/java/res_chromium"
RES_CHROMIUM_BASE_DIR="${SRC_DIR}/chrome/android/java/res_chromium_base"
BUILD_GN="${SRC_DIR}/chrome/android/BUILD.gn"

# Remove unlisted shri_branding.xml files from res_chromium/ created by patch 01
# so prepare_resources.py never rejects them as unlisted sources or duplicate app_name.
rm -f \
  "${RES_CHROMIUM_DIR}/values/shri_branding.xml" \
  "${RES_CHROMIUM_DIR}/values-hi/shri_branding.xml" \
  "${RES_CHROMIUM_DIR}/values-sa/shri_branding.xml"
rmdir --ignore-fail-on-non-empty \
  "${RES_CHROMIUM_DIR}/values-hi" \
  "${RES_CHROMIUM_DIR}/values-sa" 2>/dev/null || true

# Locate master SVG
MASTER_SVG=""
for candidate in \
  "${ICON_DIR}/shri-anveshaka-icon.svg" \
  "${ICON_DIR}/shri_anveshaka.svg"; do
  if [[ -f "${candidate}" ]]; then
    MASTER_SVG="${candidate}"
    break
  fi
done
if [[ -z "${MASTER_SVG}" ]]; then
  echo "ERROR: Missing master SVG in ${ICON_DIR} (expected shri-anveshaka-icon.svg)" >&2
  exit 1
fi

echo "==> Installing Shri Anveshaka adaptive vector icons into res_base"
for required_icon in \
  ic_launcher.xml \
  ic_launcher_round.xml \
  ic_launcher_background.xml \
  ic_launcher_foreground.xml; do
  if [[ ! -f "${ICON_DIR}/${required_icon}" ]]; then
    echo "ERROR: Required icon XML missing: ${ICON_DIR}/${required_icon}" >&2
    exit 1
  fi
done

mkdir -p "${RES_BASE_DIR}/drawable"
cp -f "${ICON_DIR}/ic_launcher.xml" "${RES_BASE_DIR}/drawable/ic_launcher.xml"
cp -f "${ICON_DIR}/ic_launcher_round.xml" "${RES_BASE_DIR}/drawable/ic_launcher_round.xml"
cp -f "${ICON_DIR}/ic_launcher_background.xml" "${RES_BASE_DIR}/drawable/ic_launcher_background.xml"
cp -f "${ICON_DIR}/ic_launcher_foreground.xml" "${RES_BASE_DIR}/drawable/ic_launcher_foreground.xml"

if [[ -f "${RES_CHROMIUM_BASE_DIR}/drawable/themed_app_icon.xml" ]]; then
  cp -f "${ICON_DIR}/ic_launcher_foreground.xml" "${RES_CHROMIUM_BASE_DIR}/drawable/themed_app_icon.xml"
fi
echo "     [ok] Installed all 4 adaptive launcher icon XMLs into ${RES_BASE_DIR}/drawable"

echo "==> Rendering $(basename "${MASTER_SVG}") across every Android, WebUI, and Chromium logo PNG"
if ! command -v rsvg-convert >/dev/null 2>&1; then
  sudo apt-get update -qq
  sudo apt-get install -y --no-install-recommends librsvg2-bin fonts-noto-core
fi

python3 - "${SRC_DIR}" "${MASTER_SVG}" <<'PYEOF'
import base64
import pathlib
import struct
import subprocess
import sys
import tempfile

src = pathlib.Path(sys.argv[1])
svg_path = pathlib.Path(sys.argv[2])
ACCENT_HEX = "#FFA000"

def png_size(path: pathlib.Path):
    data = path.read_bytes()
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    return struct.unpack(">II", data[16:24])

def render_svg_text(svg_text: str, w: int, h: int, out_png: pathlib.Path):
    with tempfile.NamedTemporaryFile(mode="w", suffix=".svg", encoding="utf-8", delete=True) as tf:
        tf.write(svg_text)
        tf.flush()
        subprocess.run(
            ["rsvg-convert", "-w", str(w), "-h", str(h), "-o", str(out_png), tf.name],
            check=True,
        )

def render_padded_adaptive_fg(w: int, h: int, out_png: pathlib.Path):
    # Matches ic_launcher_foreground.xml safe-zone framing (66dp inside 108dp canvas).
    inner = max(1, round(min(w, h) * 0.68))
    ox = (w - inner) / 2.0
    oy = (h - inner) / 2.0
    with tempfile.NamedTemporaryFile(suffix=".png", delete=True) as tmp_png:
        subprocess.run(
            ["rsvg-convert", "-w", str(inner), "-h", str(inner), "-o", tmp_png.name, str(svg_path)],
            check=True,
        )
        b64 = base64.b64encode(pathlib.Path(tmp_png.name).read_bytes()).decode("ascii")
    wrapper = (
        f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '
        f'width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
        f'<image x="{ox:.2f}" y="{oy:.2f}" width="{inner}" height="{inner}" '
        f'href="data:image/png;base64,{b64}" xlink:href="data:image/png;base64,{b64}"/>'
        f'</svg>'
    )
    render_svg_text(wrapper, w, h, out_png)

def render_gradient_bg(w: int, h: int, out_png: pathlib.Path):
    bg_svg = (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
        f'<defs><linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="{w}" y2="{h}">'
        f'<stop offset="0" stop-color="#FFA000"/><stop offset="0.4" stop-color="#EF5316"/>'
        f'<stop offset="0.75" stop-color="#C62839"/><stop offset="1" stop-color="#6E1250"/>'
        f'</linearGradient></defs><rect width="{w}" height="{h}" fill="url(#g)"/></svg>'
    )
    render_svg_text(bg_svg, w, h, out_png)

def render_wide_lockup(w: int, h: int, out_png: pathlib.Path):
    if "name" in out_png.name:
        text_color = "#FFFFFF" if "white" in out_png.name else ACCENT_HEX
        font_sz = min(h * 0.68, (w - 4.0) / 7.8)
        ty = h * 0.74
        wordmark = (
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
            f'<text x="2" y="{ty:.1f}" font-family="Noto Sans, DejaVu Sans, sans-serif" '
            f'font-weight="600" font-size="{font_sz:.1f}" fill="{text_color}">Shri Anveshaka</text>'
            f'</svg>'
        )
        render_svg_text(wordmark, w, h, out_png)
        return

    icon_sz = max(1, round(h * 0.92))
    iy = (h - icon_sz) / 2.0
    with tempfile.NamedTemporaryFile(suffix=".png", delete=True) as tmp_png:
        subprocess.run(
            ["rsvg-convert", "-w", str(icon_sz), "-h", str(icon_sz), "-o", tmp_png.name, str(svg_path)],
            check=True,
        )
        b64 = base64.b64encode(pathlib.Path(tmp_png.name).read_bytes()).decode("ascii")
    tx = icon_sz + max(4.0, h * 0.22)
    avail_w = w - tx - 2.0
    if avail_w >= h * 1.1:
        font_sz = min(h * 0.44, avail_w / 7.8)
        ty = h * 0.65
        text_el = (
            f'<text x="{tx:.1f}" y="{ty:.1f}" font-family="Noto Sans, DejaVu Sans, sans-serif" '
            f'font-weight="600" font-size="{font_sz:.1f}" fill="{ACCENT_HEX}">Shri Anveshaka</text>'
        )
        ix = 0.0
    else:
        text_el = ""
        ix = (w - icon_sz) / 2.0
    lockup = (
        f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '
        f'width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
        f'<image x="{ix:.2f}" y="{iy:.2f}" width="{icon_sz}" height="{icon_sz}" '
        f'href="data:image/png;base64,{b64}" xlink:href="data:image/png;base64,{b64}"/>'
        f'{text_el}'
        f'</svg>'
    )
    render_svg_text(lockup, w, h, out_png)

# 1. Existing Android adaptive background PNGs (exact orange-crimson-purple gradient)
bg_count = 0
for png in src.glob("chrome/android/java/res_chromium_base/mipmap-*/layered_app_icon_background.png"):
    dims = png_size(png)
    if dims:
        render_gradient_bg(dims[0], dims[1], png)
        bg_count += 1

# 2. Existing Android adaptive foreground PNGs (safe-zone padded master SVG)
fg_count = 0
for png in src.glob("chrome/android/java/res_chromium_base/mipmap-*/layered_app_icon.png"):
    dims = png_size(png)
    if dims:
        render_padded_adaptive_fg(dims[0], dims[1], png)
        fg_count += 1

# 3. All remaining existing Android, Settings, Version, and WebUI Chromium logo PNGs
logo_patterns = [
    "chrome/android/java/res_chromium_base/mipmap-*/app_icon.png",
    "chrome/android/java/res_chromium_base/mipmap-*/ic_launcher*.png",
    "chrome/android/java/res_chromium_base/drawable-*/*product_logo*.png",
    "chrome/android/java/res_chromium_base/drawable-*/*app_icon*.png",
    "chrome/android/java/res_chromium/drawable-*/fre_product_logo.png",
    "chrome/android/java/res_chromium/drawable-*/*product_logo*.png",
    "chrome/android/java/res_chromium/mipmap-*/*.png",
    "chrome/app/theme/chromium/product_logo_*.png",
    "chrome/app/theme/default_100_percent/chromium/product_logo*.png",
    "chrome/app/theme/default_200_percent/chromium/product_logo*.png",
    "chrome/app/theme/default_300_percent/chromium/product_logo*.png",
    "chrome/app/theme/default_100_percent/chromium/favicon*.png",
    "chrome/app/theme/default_200_percent/chromium/favicon*.png",
    "components/resources/default_100_percent/chromium/product_logo*.png",
    "components/resources/default_200_percent/chromium/product_logo*.png",
    "components/resources/default_300_percent/chromium/product_logo*.png",
]

seen = set()
sq_count = 0
wide_count = 0
for pat in logo_patterns:
    for png in src.glob(pat):
        if png in seen:
            continue
        seen.add(png)
        dims = png_size(png)
        if not dims or dims[0] == 0 or dims[1] == 0:
            continue
        w, h = dims
        if w == h:
            subprocess.run(
                ["rsvg-convert", "-w", str(w), "-h", str(h), "-o", str(png), str(svg_path)],
                check=True,
            )
            sq_count += 1
        elif w > h:
            render_wide_lockup(w, h, png)
            wide_count += 1

print(
    f"     [ok] Rendered icons: {bg_count} adaptive bg, {fg_count} adaptive fg, "
    f"{sq_count} square logos, {wide_count} wide lockups"
)
PYEOF

echo "==> Configuring trilingual app_name (en in channel_constants.xml; hi/sa in res_base)"
CHANNEL_XML="${RES_CHROMIUM_BASE_DIR}/values/channel_constants.xml"
if [[ -f "${CHANNEL_XML}" ]]; then
  sed -i 's|>Chromium<|>Shri Anveshaka<|g' "${CHANNEL_XML}"
  echo "     [ok] Updated ${CHANNEL_XML}"
else
  echo "ERROR: ${CHANNEL_XML} not found" >&2
  exit 1
fi

# Keep res_chromium_base/ free of new files (shared by two BUILD.gn targets);
# place hi/sa overrides in res_base/ (owned solely by chrome_base_module_resources).
mkdir -p "${RES_BASE_DIR}/values-hi" "${RES_BASE_DIR}/values-sa"
cat > "${RES_BASE_DIR}/values-hi/shri_anveshaka_app_name.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">श्री अन्वेषक</string>
</resources>
EOF

cat > "${RES_BASE_DIR}/values-sa/shri_anveshaka_app_name.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">श्री अन्वेषकः</string>
</resources>
EOF

echo "==> Validating XMLs and registering all 4 new res_base files in chrome_base_module_resources"
python3 - "${BUILD_GN}" "${RES_BASE_DIR}" <<'PYEOF'
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

build_gn = pathlib.Path(sys.argv[1])
res_base = pathlib.Path(sys.argv[2])

xml_files = [
    res_base / "drawable/ic_launcher.xml",
    res_base / "drawable/ic_launcher_round.xml",
    res_base / "drawable/ic_launcher_background.xml",
    res_base / "drawable/ic_launcher_foreground.xml",
    res_base / "values-hi/shri_anveshaka_app_name.xml",
    res_base / "values-sa/shri_anveshaka_app_name.xml",
]

for f in xml_files:
    ET.parse(f)

available_drawables = {
    p.stem for p in (res_base / "drawable").iterdir() if p.is_file()
}
for launcher in xml_files[:2]:
    xml_text = launcher.read_text(encoding="utf-8")
    for ref in re.findall(r"@drawable/([A-Za-z0-9_]+)", xml_text):
        if ref not in available_drawables:
            sys.exit(
                f"ERROR: {launcher.name} references @drawable/{ref}, which was not found "
                f"in {res_base / 'drawable'}"
            )

if not build_gn.is_file():
    sys.exit(f"ERROR: {build_gn} not found")

text = build_gn.read_text(encoding="utf-8")
target_hdr = 'android_resources("chrome_base_module_resources")'
anchor = '"java/res_base/drawable/ic_launcher_round.xml",'

hdr_idx = text.find(target_hdr)
if hdr_idx == -1:
    sys.exit(f"ERROR: {target_hdr} not found in {build_gn}")

anchor_idx = text.find(anchor, hdr_idx)
if anchor_idx == -1:
    sys.exit(f"ERROR: {anchor} not found under {target_hdr} in {build_gn}")

entries = [
    '"java/res_base/drawable/ic_launcher_background.xml",',
    '"java/res_base/drawable/ic_launcher_foreground.xml",',
    '"java/res_base/values-hi/shri_anveshaka_app_name.xml",',
    '"java/res_base/values-sa/shri_anveshaka_app_name.xml",',
]

line_start = text.rfind("\n", 0, anchor_idx) + 1
indent = text[line_start:anchor_idx]
insert_pos = anchor_idx + len(anchor)

to_add = [entry for entry in entries if entry not in text]
if to_add:
    insertion = "".join(f"\n{indent}{entry}" for entry in to_add)
    text = text[:insert_pos] + insertion + text[insert_pos:]
    build_gn.write_text(text, encoding="utf-8")
    print(f"     [ok] Registered {len(to_add)} Shri Anveshaka resource(s) in chrome_base_module_resources")
else:
    print("     [skip] Shri Anveshaka resources already registered in chrome_base_module_resources")
PYEOF

echo "==> Updating in-app product name strings and cleaning NTP Discover/Promo defaults"
python3 - "${SRC_DIR}" <<'PYEOF'
import pathlib
import re
import sys

src = pathlib.Path(sys.argv[1])

# 1. Replace Chromium/Chrome display strings
grd_files = [
    src / "chrome/app/chromium_strings.grd",
    src / "components/components_chromium_strings.grd",
    src / "chrome/browser/ui/android/strings/android_chrome_strings.grd",
]
for grd in grd_files:
    if not grd.is_file():
        continue
    text = grd.read_text(encoding="utf-8")
    updated = re.sub(
        r'(<message\s+name="IDS_(?:SHORT_)?PRODUCT_NAME"[^>]*>\s*)Chromium(\s*</message>)',
        r'\1Shri Anveshaka\2',
        text,
    )
    updated = updated.replace("Make Chrome default", "Make Shri Anveshaka default")
    updated = updated.replace("Make Chromium default", "Make Shri Anveshaka default")
    updated = updated.replace("get the most out of Chrome", "get the most out of Shri Anveshaka")
    if updated != text:
        grd.write_text(updated, encoding="utf-8")
        print(f"     [ok] Updated product strings in {grd.relative_to(src)}")

# 2. Disable broken Google Discover Feed by default (no Google API keys in open-source build)
feed_patched = 0
feed_dir = src / "components/feed"
if feed_dir.is_dir():
    for cc in feed_dir.rglob("*.cc"):
        text = cc.read_text(encoding="utf-8", errors="ignore")
        if "kEnableSnippets" not in text and "kArticlesListVisible" not in text:
            continue
        updated = re.sub(
            r'(RegisterBooleanPref\s*\(\s*(?:(?:feed::)?prefs::)?k(?:EnableSnippets|ArticlesListVisible)\s*,\s*)true(\s*\))',
            r'\1false\2',
            text,
        )
        if updated != text:
            cc.write_text(updated, encoding="utf-8")
            print(f"     [ok] Disabled Discover default pref in {cc.relative_to(src)}")
            feed_patched += 1
if feed_patched == 0:
    print("     [info] Discover pref defaults not matched; will remain toggleable on NTP.")

# 3. Disable Chrome-branded Setup List / Educational Tip NTP promo card by default
feature_list = src / "chrome/browser/flags/android/chrome_feature_list.cc"
if feature_list.is_file():
    text = feature_list.read_text(encoding="utf-8")
    updated = re.sub(
        r'(BASE_FEATURE\s*\(\s*k(?:EducationalTipModule|AndroidSetupList|SetupList)\b[^;]*?)base::FEATURE_ENABLED_BY_DEFAULT',
        r'\1base::FEATURE_DISABLED_BY_DEFAULT',
        text,
        flags=re.DOTALL,
    )
    if updated != text:
        feature_list.write_text(updated, encoding="utf-8")
        print(f"     [ok] Disabled Chrome NTP promo card(s) in {feature_list.relative_to(src)}")
PYEOF

echo "==> Shri Anveshaka patch application complete."
