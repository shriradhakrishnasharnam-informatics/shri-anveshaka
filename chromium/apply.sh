#!/usr/bin/env bash
# Shriradhakrishnasharnam Informatics — Shriradhakrishna Software Ecosystem
# Copyright (C) 2026 Shriradhakrishnasharnam Informatics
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

echo "==> Applying Shriradhakrishna Anveshaka patch series to ${SRC_DIR}"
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

# Remove unlisted branding XML files from res_chromium/ created by patch 01
rm -f \
  "${RES_CHROMIUM_DIR}/values/shriradhakrishna_branding.xml" \
  "${RES_CHROMIUM_DIR}/values-hi/shriradhakrishna_branding.xml" \
  "${RES_CHROMIUM_DIR}/values-sa/shriradhakrishna_branding.xml" \
  "${RES_CHROMIUM_DIR}/values/shri_branding.xml" \
  "${RES_CHROMIUM_DIR}/values-hi/shri_branding.xml" \
  "${RES_CHROMIUM_DIR}/values-sa/shri_branding.xml"
rmdir --ignore-fail-on-non-empty \
  "${RES_CHROMIUM_DIR}/values-hi" \
  "${RES_CHROMIUM_DIR}/values-sa" 2>/dev/null || true

# Locate authoritative official SVG logo
MASTER_SVG="${ICON_DIR}/shriradhakrishna-anveshaka-logo.svg"
if [[ ! -f "${MASTER_SVG}" ]]; then
  echo "ERROR: Missing authoritative official logo SVG in ${ICON_DIR} (expected shriradhakrishna-anveshaka-logo.svg)" >&2
  exit 1
fi

echo "==> Installing adaptive vector icons (including ic_launcher_monochrome.xml) into res_base"
for required_icon in \
  ic_launcher.xml \
  ic_launcher_round.xml \
  ic_launcher_background.xml \
  ic_launcher_foreground.xml \
  ic_launcher_monochrome.xml; do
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
cp -f "${ICON_DIR}/ic_launcher_monochrome.xml" "${RES_BASE_DIR}/drawable/ic_launcher_monochrome.xml"

if [[ -f "${RES_CHROMIUM_BASE_DIR}/drawable/themed_app_icon.xml" ]]; then
  cp -f "${ICON_DIR}/ic_launcher_monochrome.xml" "${RES_CHROMIUM_BASE_DIR}/drawable/themed_app_icon.xml"
fi
echo "     [ok] Installed all 5 adaptive launcher icon XMLs (incl. ic_launcher_monochrome.xml) into ${RES_BASE_DIR}/drawable"

echo "==> Rendering $(basename "${MASTER_SVG}") across every Android, FRE, Omnibox, WebUI, and Chromium logo"
if ! command -v rsvg-convert >/dev/null 2>&1; then
  sudo apt-get update -qq
  sudo apt-get install -y --no-install-recommends librsvg2-bin fonts-noto-core
fi

python3 - "${SRC_DIR}" "${MASTER_SVG}" <<'PYEOF'
import base64
import pathlib
import re
import struct
import subprocess
import sys
import tempfile

src = pathlib.Path(sys.argv[1])
svg_path = pathlib.Path(sys.argv[2])
svg_raw = svg_path.read_text(encoding="utf-8")
fg_svg_raw = re.sub(r'<circle[^>]*fill="url\(#(?:g|bg)\)"[^>]*/>', '', svg_raw)
fg_svg_raw = re.sub(r'<circle[^>]*stroke="url\(#gold\)"[^>]*/>', '', fg_svg_raw)
ACCENT_HEX = "#F7D374"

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
    inner = max(1, round(min(w, h) * 0.66))
    ox = (w - inner) / 2.0
    oy = (h - inner) / 2.0
    with tempfile.NamedTemporaryFile(suffix=".png", delete=True) as tmp_png:
        render_svg_text(fg_svg_raw, inner, inner, pathlib.Path(tmp_png.name))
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
    label = "Shriradhakrishna Anveshaka" if w >= h * 5.2 else "Shriradhakrishna Anveshaka"
    if "name" in out_png.name:
        text_color = "#FFFFFF" if "white" in out_png.name else ACCENT_HEX
        font_sz = min(h * 0.64, (w - 4.0) / max(7.5, len(label) * 0.56))
        ty = h * 0.74
        wordmark = (
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
            f'<text x="2" y="{ty:.1f}" font-family="Noto Sans, DejaVu Sans, sans-serif" '
            f'font-weight="600" font-size="{font_sz:.1f}" fill="{text_color}">{label}</text>'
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
        font_sz = min(h * 0.42, avail_w / max(7.5, len(label) * 0.56))
        ty = h * 0.65
        text_el = (
            f'<text x="{tx:.1f}" y="{ty:.1f}" font-family="Noto Sans, DejaVu Sans, sans-serif" '
            f'font-weight="600" font-size="{font_sz:.1f}" fill="{ACCENT_HEX}">{label}</text>'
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

# 1. Existing Android adaptive background & foreground PNGs
bg_count = 0
for png in src.glob("chrome/android/java/res_chromium*/mipmap-*/layered_app_icon_background.png"):
    dims = png_size(png)
    if dims:
        render_gradient_bg(dims[0], dims[1], png)
        bg_count += 1

fg_count = 0
for png in src.glob("chrome/android/java/res_chromium*/mipmap-*/layered_app_icon.png"):
    dims = png_size(png)
    if dims:
        render_padded_adaptive_fg(dims[0], dims[1], png)
        fg_count += 1

# 2. Comprehensive recursive replacement of ALL Chromium/Chrome brand PNGs
#    (catches FRE fre_product_logo.png, omnibox chromelogo16.png, chrome://version favicon, etc.)
brand_re = re.compile(
    r'^(?:fre_product_logo|chromelogo\d*|chrome_logo.*|chromium_logo.*|'
    r'chrome_sync_logo.*|product_logo.*|app_icon.*|ic_launcher.*|'
    r'favicon.*|ic_chrome(?:_logo)?|logo_avatar.*)\.png$',
    re.IGNORECASE,
)

search_roots = [
    src / "chrome/android/java/res_chromium",
    src / "chrome/android/java/res_chromium_base",
    src / "chrome/android/java/res_base",
    src / "chrome/browser/ui/android",
    src / "chrome/app/theme/chromium",
    src / "chrome/app/theme/default_100_percent/chromium",
    src / "chrome/app/theme/default_200_percent/chromium",
    src / "chrome/app/theme/default_300_percent/chromium",
    src / "components/resources/default_100_percent/chromium",
    src / "components/resources/default_200_percent/chromium",
    src / "components/resources/default_300_percent/chromium",
    src / "components/browser_ui",
]

seen = set()
sq_count = 0
wide_count = 0
for root in search_roots:
    if not root.is_dir():
        continue
    for png in root.rglob("*.png"):
        if png in seen:
            continue
        if png.name in ("layered_app_icon.png", "layered_app_icon_background.png"):
            continue
        rel_str = str(png.relative_to(src))
        if "/test/" in rel_str or "/javatests/" in rel_str or "/google_chrome/" in rel_str:
            continue
        if not brand_re.match(png.name):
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

echo "==> Configuring trilingual Android launcher icon name (Shriradhakrishna Anveshaka / श्रीराधाकृष्ण अन्वेषक / श्रीराधाकृष्ण-अन्वेषकः)"
CHANNEL_XML="${RES_CHROMIUM_BASE_DIR}/values/channel_constants.xml"
if [[ -f "${CHANNEL_XML}" ]]; then
  sed -i 's|>Chromium<|>Shriradhakrishna Anveshaka<|g' "${CHANNEL_XML}"
  echo "     [ok] Updated ${CHANNEL_XML}"
else
  echo "ERROR: ${CHANNEL_XML} not found" >&2
  exit 1
fi

mkdir -p "${RES_BASE_DIR}/values" "${RES_BASE_DIR}/values-hi" "${RES_BASE_DIR}/values-sa"
rm -f \
  "${RES_BASE_DIR}/values-hi/shri_anveshaka_app_name.xml" \
  "${RES_BASE_DIR}/values-sa/shri_anveshaka_app_name.xml"

cat > "${RES_BASE_DIR}/values/shriradhakrishna_anveshaka_app_name.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="launcher_app_name">Shriradhakrishna\nAnveshaka</string>
</resources>
EOF

cat > "${RES_BASE_DIR}/values-hi/shriradhakrishna_anveshaka_app_name.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">श्रीराधाकृष्ण अन्वेषक</string>
    <string name="launcher_app_name">श्रीराधाकृष्ण\nअन्वेषक</string>
</resources>
EOF

cat > "${RES_BASE_DIR}/values-sa/shriradhakrishna_anveshaka_app_name.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">श्रीराधाकृष्ण-अन्वेषकः</string>
    <string name="launcher_app_name">श्रीराधाकृष्ण\nअन्वेषकः</string>
</resources>
EOF

echo "==> Validating XMLs and registering new res_base files in chrome_base_module_resources"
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
    res_base / "drawable/ic_launcher_monochrome.xml",
    res_base / "values/shriradhakrishna_anveshaka_app_name.xml",
    res_base / "values-hi/shriradhakrishna_anveshaka_app_name.xml",
    res_base / "values-sa/shriradhakrishna_anveshaka_app_name.xml",
]

for f in xml_files:
    ET.parse(f)

available_drawables = {
    p.stem for p in (res_base / "drawable").iterdir() if p.is_file()
}
available_mipmaps = {
    p.stem
    for d in res_base.glob("mipmap*")
    if d.is_dir()
    for p in d.iterdir()
    if p.is_file()
}
for launcher in xml_files[:2]:
    xml_text = launcher.read_text(encoding="utf-8")
    for ref in re.findall(r"@drawable/([A-Za-z0-9_]+)", xml_text):
        if ref not in available_drawables:
            sys.exit(
                f"ERROR: {launcher.name} references @drawable/{ref}, which was not found "
                f"in {res_base / 'drawable'}"
            )
    for ref in re.findall(r"@mipmap/([A-Za-z0-9_]+)", xml_text):
        if ref not in available_mipmaps:
            sys.exit(
                f"ERROR: {launcher.name} references @mipmap/{ref}, which was not found "
                f"under {res_base / 'mipmap*'}"
            )

if not build_gn.is_file():
    sys.exit(f"ERROR: {build_gn} not found")

text = build_gn.read_text(encoding="utf-8")
target_hdr = 'android_resources("chrome_base_module_resources")'
anchor = '"java/res_base/drawable/ic_launcher_round.xml",'

hdr_idx = text.find(target_hdr)
if hdr_idx == -1:
    sys.exit(f"ERROR: {target_hdr} not found in {build_gn}")

# Scope checks strictly within the chrome_base_module_resources target block using brace depth
brace_start = text.find("{", hdr_idx)
if brace_start == -1:
    sys.exit(f"ERROR: Opening brace not found for {target_hdr} in {build_gn}")
depth = 0
block_end = len(text)
for pos_i in range(brace_start, len(text)):
    ch = text[pos_i]
    if ch == "{":
        depth += 1
    elif ch == "}":
        depth -= 1
        if depth == 0:
            block_end = pos_i + 1
            break

anchor_idx = text.find(anchor, hdr_idx, block_end)
if anchor_idx == -1:
    sys.exit(f"ERROR: {anchor} not found under {target_hdr} in {build_gn}")

entries = [
    '"java/res_base/drawable/ic_launcher_background.xml",',
    '"java/res_base/drawable/ic_launcher_foreground.xml",',
    '"java/res_base/drawable/ic_launcher_monochrome.xml",',
    '"java/res_base/values/shriradhakrishna_anveshaka_app_name.xml",',
    '"java/res_base/values-hi/shriradhakrishna_anveshaka_app_name.xml",',
    '"java/res_base/values-sa/shriradhakrishna_anveshaka_app_name.xml",',
]

line_start = text.rfind("\n", 0, anchor_idx) + 1
indent = text[line_start:anchor_idx]
insert_pos = anchor_idx + len(anchor)

block_text = text[hdr_idx:block_end]
to_add = [entry for entry in entries if entry not in block_text]
if to_add:
    insertion = "".join(f"\n{indent}{entry}" for entry in to_add)
    text = text[:insert_pos] + insertion + text[insert_pos:]
    build_gn.write_text(text, encoding="utf-8")
    print(f"     [ok] Registered {len(to_add)} resource(s) in chrome_base_module_resources")
    block_end += len(insertion)
else:
    print("     [skip] Resources already registered in chrome_base_module_resources")

# Final guard: ensure zero added entries missing or mistakenly placed under res_chromium_base
final_block = text[hdr_idx:block_end]
for entry in entries:
    if entry not in final_block:
        sys.exit(f"ERROR: {entry} missing from {target_hdr}")
    bad = entry.replace("java/res_base/", "java/res_chromium_base/")
    if bad in final_block:
        sys.exit(f"ERROR: {bad} must not be placed inside {target_hdr}")
for line in final_block.splitlines():
    stripped = line.strip()
    if stripped.startswith("#"):
        continue
    if "res_chromium_base/" in stripped and any(
        tok in stripped for tok in ("shriradhakrishna_anveshaka_app_name", "ic_launcher_")
    ):
        sys.exit(f"ERROR: Branded res_chromium_base entry must not be mixed into {target_hdr}: {stripped}")
print("     [ok] Pre-flight XML, @drawable/@mipmap ref, and BUILD.gn target checks passed")
PYEOF

echo "==> Rebranding in-app strings (About, Version, FRE, Legal) and disabling Discover Feed"
python3 - "${SRC_DIR}" <<'PYEOF'
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

src = pathlib.Path(sys.argv[1])

def patch_text_outside_tags(body: str, pairs):
    # Splits on XML tags so <ph ...> placeholders and attributes are never modified.
    parts = re.split(r'(<[^>]+>)', body)
    for i in range(0, len(parts), 2):
        seg = parts[i]
        for old, new in pairs:
            seg = seg.replace(old, new)
        parts[i] = seg
    return "".join(parts)

def patch_grd(path: pathlib.Path, pairs, exact_messages=None):
    if not path.is_file():
        return
    text = path.read_text(encoding="utf-8")

    def repl_msg(m):
        open_tag, msg_name, body, close_tag = m.group(1), m.group(2), m.group(3), m.group(4)
        if exact_messages and msg_name in exact_messages:
            return f"{open_tag}{exact_messages[msg_name]}{close_tag}"
        return f"{open_tag}{patch_text_outside_tags(body, pairs)}{close_tag}"

    updated = re.sub(
        r'(<message\b[^>]*\bname="([^"]+)"[^>]*>)(.*?)(</message>)',
        repl_msg,
        text,
        flags=re.DOTALL,
    )
    if updated != text:
        # Validate XML before saving so grit never fails later in Stage 3
        ET.fromstring(updated)
        path.write_text(updated, encoding="utf-8")
        print(f"     [ok] Rebranded & XML-validated {path.relative_to(src)}")

# 1. chromium_strings.grd & components_chromium_strings.grd
chromium_exact = {
    "IDS_PRODUCT_NAME": "Shriradhakrishna Anveshaka",
    "IDS_SHORT_PRODUCT_NAME": "Shriradhakrishna Anveshaka",
    "IDS_ABOUT_VERSION_COMPANY_NAME": "Shriradhakrishnasharnam Informatics",
    "IDS_ABOUT_VERSION_COPYRIGHT": (
        'Copyright <ph name="YEAR">$1<ex>2026</ex></ph> '
        'Shriradhakrishnasharnam Informatics (AGPLv3). Based on Chromium.'
    ),
}
chromium_pairs = [
    ("About Chromium", "About Shriradhakrishna Anveshaka"),
    ("About Chrome", "About Shriradhakrishna Anveshaka"),
    ("The Chromium Authors. All rights reserved.", "Shriradhakrishnasharnam Informatics (AGPLv3). Based on Chromium."),
    ("The Chromium Authors", "Shriradhakrishnasharnam Informatics"),
    ("Google LLC. All rights reserved.", "Shriradhakrishnasharnam Informatics (AGPLv3). Based on Chromium."),
    ("Make Chromium default", "Make Shriradhakrishna Anveshaka default"),
    ("Make Chrome default", "Make Shriradhakrishna Anveshaka default"),
    ("Quit Chromium", "Quit Shriradhakrishna Anveshaka"),
    ("Quit Chrome", "Quit Shriradhakrishna Anveshaka"),
    ("Chrome Labs", "Shriradhakrishna Anveshaka Labs"),
    ("get the most out of Chrome", "get the most out of Shriradhakrishna Anveshaka"),
    ("get the most out of Chromium", "get the most out of Shriradhakrishna Anveshaka"),
]
patch_grd(src / "chrome/app/chromium_strings.grd", chromium_pairs, chromium_exact)
patch_grd(src / "components/components_chromium_strings.grd", chromium_pairs, chromium_exact)

# 2. android_chrome_strings.grd (About Chrome, Legal copyright, FRE "Take Chrome with you")
android_pairs = [
    ("About Chrome", "About Shriradhakrishna Anveshaka"),
    ("About Chromium", "About Shriradhakrishna Anveshaka"),
    ("Take Chrome with you", "Welcome to Shriradhakrishna Anveshaka"),
    ("Take Chromium with you", "Welcome to Shriradhakrishna Anveshaka"),
    ("Welcome to Chrome", "Welcome to Shriradhakrishna Anveshaka"),
    ("Chrome sends usage and crash data to Google.", "Shriradhakrishna Anveshaka keeps your browsing local and private."),
    ("Google LLC. All rights reserved.", "Shriradhakrishnasharnam Informatics (AGPLv3). Based on Chromium."),
    ("Make Chrome default", "Make Shriradhakrishna Anveshaka default"),
    ("Make Chromium default", "Make Shriradhakrishna Anveshaka default"),
    ("Quit Chrome", "Quit Shriradhakrishna Anveshaka"),
    ("Quit Chromium", "Quit Shriradhakrishna Anveshaka"),
    ("Chrome Labs", "Shriradhakrishna Anveshaka Labs"),
    ("get the most out of Chrome", "get the most out of Shriradhakrishna Anveshaka"),
    ("Sign in to Chrome", "Sign in to Shriradhakrishna Anveshaka"),
]
patch_grd(src / "chrome/browser/ui/android/strings/android_chrome_strings.grd", android_pairs)

# 3. Disable Google Discover Feed defaults (self-built Chromium has no Google API keys)
feed_dir = src / "components/feed"
if feed_dir.is_dir():
    for cc in feed_dir.rglob("*.cc"):
        text = cc.read_text(encoding="utf-8", errors="ignore")
        updated = re.sub(
            r'(RegisterBooleanPref\s*\(\s*(?:(?:feed::)?prefs::)?k(?:EnableSnippets|ArticlesListVisible)\s*,\s*)true(\s*\))',
            r'\1false\2',
            text,
        )
        updated = re.sub(
            r'(BASE_FEATURE\s*\(\s*kFeedAblation\b[^;]*?)base::FEATURE_DISABLED_BY_DEFAULT',
            r'\1base::FEATURE_ENABLED_BY_DEFAULT',
            updated,
            flags=re.DOTALL,
        )
        if updated != text:
            cc.write_text(updated, encoding="utf-8")
            print(f"     [ok] Disabled Discover Feed default in {cc.relative_to(src)}")

# 4. Disable Chrome-branded Setup List / Educational Tip NTP promo card and enable FeedAblation
feature_list = src / "chrome/browser/flags/android/chrome_feature_list.cc"
if feature_list.is_file():
    text = feature_list.read_text(encoding="utf-8")
    updated = re.sub(
        r'(BASE_FEATURE\s*\(\s*k(?:EducationalTipModule|AndroidSetupList|SetupList)\b[^;]*?)base::FEATURE_ENABLED_BY_DEFAULT',
        r'\1base::FEATURE_DISABLED_BY_DEFAULT',
        text,
        flags=re.DOTALL,
    )
    updated = re.sub(
        r'(BASE_FEATURE\s*\(\s*kFeedAblation\b[^;]*?)base::FEATURE_DISABLED_BY_DEFAULT',
        r'\1base::FEATURE_ENABLED_BY_DEFAULT',
        updated,
        flags=re.DOTALL,
    )
    if updated != text:
        feature_list.write_text(updated, encoding="utf-8")
        print(f"     [ok] Updated NTP promo/feed defaults in {feature_list.relative_to(src)}")
PYEOF

echo "==> Wiring Translucent Shriradhakrishna DevTools Half / Side / Full Dock Bar (DevToolsActivity + Manifest)"
python3 - "${SRC_DIR}" <<'PYEOF'
import pathlib
import re
import sys

src = pathlib.Path(sys.argv[1])
devtools_java = src / "chrome/android/java/src/org/chromium/chrome/browser/devtools/DevToolsActivity.java"
manifest_xml = src / "chrome/android/java/AndroidManifest.xml"

if not devtools_java.is_file():
    sys.exit(f"ERROR: DevToolsActivity.java not found at {devtools_java}")
if not manifest_xml.is_file():
    sys.exit(f"ERROR: AndroidManifest.xml not found at {manifest_xml}")

# 1. Switch DevToolsActivity in AndroidManifest.xml to Chromium's real translucent theme
#    (@style/Theme.Chromium.Activity.FakeTranslucent sets android:windowIsTranslucent=true
#    so ChromeTabbedActivity stays visible behind the upper/left half instead of black).
m_text = manifest_xml.read_text(encoding="utf-8")
translucent_theme = None
for candidate in (
    "@style/Theme.Chromium.Activity.FakeTranslucent",
    "@style/Theme.Chromium.Activity.Translucent",
    "@style/Theme.Chromium.Activity.Translucent.NoAnimations",
):
    if candidate in m_text:
        translucent_theme = candidate
        break

if not translucent_theme:
    sys.exit("ERROR: No translucent Chromium Activity theme found in AndroidManifest.xml")

pattern = re.compile(
    r'(<activity\b[^>]*android:name="org\.chromium\.chrome\.browser\.devtools\.DevToolsActivity"[^>]*?android:theme=")@style/Theme\.Chromium\.Activity(")',
    re.DOTALL,
)
new_m_text, count = pattern.subn(rf'\1{translucent_theme}\2', m_text, count=1)
if count > 0:
    manifest_xml.write_text(new_m_text, encoding="utf-8")
    print(f"     [ok] Updated DevToolsActivity theme to {translucent_theme} in AndroidManifest.xml")
elif translucent_theme in m_text and "DevToolsActivity" in m_text:
    print(f"     [skip] DevToolsActivity already uses {translucent_theme} in AndroidManifest.xml")
else:
    sys.exit("ERROR: Failed to patch DevToolsActivity theme in AndroidManifest.xml")

# 2. Upgrade DevToolsActivity.java (Chromium 159 @NullMarked / NullAway compliant):
#    - Launches in same task (no FLAG_ACTIVITY_MULTIPLE_TASK) so ChromeTabbedActivity
#      stays visible behind the translucent window instead of turning black.
#    - Sets transparent window background + setTranslucent(true) on API 33+ when docked.
#    - Passes outside touches through so the live webpage stays interactive.
java_code = """// Copyright 2026 The Chromium Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.
// Shriradhakrishna Anveshaka DevTools Half / Side / Full Dock UX (AGPL-3.0-or-later)

package org.chromium.chrome.browser.devtools;

import static org.chromium.build.NullUtil.assumeNonNull;

import android.content.Context;
import android.content.Intent;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Rect;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.util.DisplayMetrics;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.browser.customtabs.CustomTabsIntent;

import org.jni_zero.CalledByNative;

import org.chromium.base.ContextUtils;
import org.chromium.build.annotations.NullMarked;
import org.chromium.build.annotations.Nullable;
import org.chromium.chrome.browser.app.metrics.LaunchCauseMetrics;
import org.chromium.chrome.browser.browserservices.intents.BrowserServicesIntentDataProvider;
import org.chromium.chrome.browser.customtabs.BaseCustomTabActivity;
import org.chromium.chrome.browser.profiles.Profile;
import org.chromium.chrome.browser.tab.Tab;
import org.chromium.chrome.browser.tabmodel.TabClosureParams;
import org.chromium.chrome.browser.tabmodel.TabModel;
import org.chromium.chrome.browser.ui.browser_window.ChromeAndroidTask;
import org.chromium.content_public.browser.WebContents;

/** Activity to show DevTools frontend with Half / Side / Full translucent docking. */
@NullMarked
public class DevToolsActivity extends BaseCustomTabActivity {
    private static final String WEB_CONTENTS_KEY =
            "org.chromium.chrome.browser.devtools.DevTools.WebContents";

    private static final int DOCK_HALF = 0;
    private static final int DOCK_SIDE = 1;
    private static final int DOCK_FULL = 2;

    private int mDockMode = DOCK_HALF;
    private int mLastOrientation = Configuration.ORIENTATION_UNDEFINED;
    private float mSplitFraction = 0.50f;
    private @Nullable LinearLayout mShriradhakrishnaDockBar;
    private @Nullable TextView mBtnHalf;
    private @Nullable TextView mBtnSide;
    private @Nullable TextView mBtnFull;

    @CalledByNative
    /** Launches the DevTools activity over the current browser task so the page stays visible. */
    static void launchDevToolsActivity(WebContents webContents) {
        Context context = ContextUtils.getApplicationContext();

        Intent intent = new Intent(context, DevToolsActivity.class);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        intent.putExtra(DevToolsActivity.WEB_CONTENTS_KEY, webContents);

        context.startActivity(intent);
    }

    @Override
    protected @Nullable BrowserServicesIntentDataProvider buildIntentDataProvider(
            Intent intent, @CustomTabsIntent.ColorScheme int colorScheme) {
        return new DevToolsIntentDataProvider(intent);
    }

    @Override
    protected LaunchCauseMetrics createLaunchCauseMetrics() {
        return new LaunchCauseMetrics(this) {
            @Override
            public @LaunchCause int computeIntentLaunchCause() {
                return LaunchCause.DEV_TOOLS;
            }
        };
    }

    @Override
    public void finishNativeInitialization() {
        super.finishNativeInitialization();

        TabModel tabModel = getTabModelSelector().getModel(false);
        Tab existingTab = assumeNonNull(tabModel.getCurrentTabSupplier().get());

        Intent intent = getIntent();
        intent.setExtrasClassLoader(WebContents.class.getClassLoader());
        WebContents webContents = intent.getParcelableExtra(WEB_CONTENTS_KEY);
        ChromeAndroidTask task = getChromeAndroidTaskSupplier().get();
        Profile profile = tabModel.getProfile();
        if (webContents != null && task != null && profile != null) {
            DevToolsWindowAndroid.attachToBrowser(
                    webContents, task.getOrCreateNativeBrowserWindow(profile));
        }

        tabModel.getTabRemover().closeTabs(TabClosureParams.closeTab(existingTab).build(), false);

        Configuration cfg = getResources().getConfiguration();
        mLastOrientation = cfg.orientation;
        mDockMode = (cfg.orientation == Configuration.ORIENTATION_LANDSCAPE)
                ? DOCK_SIDE
                : DOCK_HALF;
        attachShriradhakrishnaDockBar();
        applyShriradhakrishnaDockMode();
    }

    private int dpToPx(int dp) {
        return Math.round(
                TypedValue.applyDimension(
                        TypedValue.COMPLEX_UNIT_DIP, dp, getResources().getDisplayMetrics()));
    }

    private void getScreenSize(int[] outSize) {
        WindowManager wm = getWindowManager();
        if (wm != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Rect bounds = wm.getMaximumWindowMetrics().getBounds();
            outSize[0] = bounds.width();
            outSize[1] = bounds.height();
            return;
        }
        DisplayMetrics dm = getResources().getDisplayMetrics();
        outSize[0] = dm.widthPixels;
        outSize[1] = dm.heightPixels;
    }

    private void attachShriradhakrishnaDockBar() {
        if (mShriradhakrishnaDockBar != null) return;
        View root = findViewById(android.R.id.content);
        if (!(root instanceof FrameLayout)) return;
        FrameLayout content = (FrameLayout) root;

        int barHeightPx = dpToPx(38);
        for (int i = 0; i < content.getChildCount(); i++) {
            View child = content.getChildAt(i);
            if (child == null) continue;
            ViewGroup.LayoutParams lp = child.getLayoutParams();
            if (lp instanceof ViewGroup.MarginLayoutParams) {
                ((ViewGroup.MarginLayoutParams) lp).topMargin += barHeightPx;
                child.setLayoutParams(lp);
            }
        }

        LinearLayout container =
                new LinearLayout(this) {
                    @Override
                    protected void onConfigurationChanged(Configuration newConfig) {
                        super.onConfigurationChanged(newConfig);
                        if (newConfig.orientation != mLastOrientation) {
                            mLastOrientation = newConfig.orientation;
                            if (mDockMode != DOCK_FULL) {
                                mDockMode =
                                        (newConfig.orientation
                                                        == Configuration.ORIENTATION_LANDSCAPE)
                                                ? DOCK_SIDE
                                                : DOCK_HALF;
                            }
                            post(DevToolsActivity.this::applyShriradhakrishnaDockMode);
                        }
                    }
                };
        container.setOrientation(LinearLayout.VERTICAL);
        container.setBackgroundColor(Color.parseColor("#211915"));

        View accentLine = new View(this);
        accentLine.setBackgroundColor(Color.parseColor("#FFA000"));
        container.addView(
                accentLine,
                new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dpToPx(2)));

        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(dpToPx(10), 0, dpToPx(8), 0);

        TextView dragHandle = new TextView(this);
        dragHandle.setText("≡  Shriradhakrishna DevTools");
        dragHandle.setTextColor(Color.parseColor("#FFF8E1"));
        dragHandle.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f);
        dragHandle.setGravity(Gravity.CENTER_VERTICAL);
        dragHandle.setOnTouchListener(
                (v, event) -> {
                    int action = event.getActionMasked();
                    if (action == MotionEvent.ACTION_MOVE && mDockMode != DOCK_FULL) {
                        int[] size = new int[2];
                        getScreenSize(size);
                        if (mDockMode == DOCK_HALF && size[1] > 0) {
                            float frac = (size[1] - event.getRawY()) / (float) size[1];
                            mSplitFraction = Math.max(0.28f, Math.min(0.88f, frac));
                            applyShriradhakrishnaDockMode();
                        } else if (mDockMode == DOCK_SIDE && size[0] > 0) {
                            float frac = (size[0] - event.getRawX()) / (float) size[0];
                            mSplitFraction = Math.max(0.30f, Math.min(0.85f, frac));
                            applyShriradhakrishnaDockMode();
                        }
                        return true;
                    } else if (action == MotionEvent.ACTION_UP) {
                        v.performClick();
                        return true;
                    }
                    return action == MotionEvent.ACTION_DOWN;
                });
        LinearLayout.LayoutParams titleLp =
                new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1.0f);
        row.addView(dragHandle, titleLp);

        TextView btnHalf =
                createDockPill(
                        "Half",
                        v -> {
                            mDockMode = DOCK_HALF;
                            mSplitFraction = 0.50f;
                            applyShriradhakrishnaDockMode();
                        });
        TextView btnSide =
                createDockPill(
                        "Side",
                        v -> {
                            mDockMode = DOCK_SIDE;
                            mSplitFraction = 0.50f;
                            applyShriradhakrishnaDockMode();
                        });
        TextView btnFull =
                createDockPill(
                        "Full",
                        v -> {
                            mDockMode = DOCK_FULL;
                            applyShriradhakrishnaDockMode();
                        });
        TextView btnClose = createDockPill("✕", v -> finish());

        mBtnHalf = btnHalf;
        mBtnSide = btnSide;
        mBtnFull = btnFull;

        row.addView(btnHalf);
        row.addView(btnSide);
        row.addView(btnFull);
        row.addView(btnClose);

        container.addView(
                row,
                new LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, barHeightPx - dpToPx(2)));

        FrameLayout.LayoutParams barLp =
                new FrameLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, barHeightPx, Gravity.TOP);
        content.addView(container, barLp);
        mShriradhakrishnaDockBar = container;
        updateDockButtonStyles();
    }

    private TextView createDockPill(String label, View.OnClickListener listener) {
        TextView tv = new TextView(this);
        tv.setText(label);
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f);
        tv.setGravity(Gravity.CENTER);
        tv.setPadding(dpToPx(9), dpToPx(4), dpToPx(9), dpToPx(4));
        LinearLayout.LayoutParams lp =
                new LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.setMarginStart(dpToPx(5));
        tv.setLayoutParams(lp);
        tv.setOnClickListener(listener);
        stylePill(tv, false);
        return tv;
    }

    private void stylePill(@Nullable TextView tv, boolean active) {
        if (tv == null) return;
        GradientDrawable bg = new GradientDrawable();
        bg.setCornerRadius(dpToPx(12));
        bg.setColor(Color.parseColor(active ? "#EF5316" : "#3A2C25"));
        tv.setBackground(bg);
        tv.setTextColor(Color.parseColor(active ? "#FFFFFF" : "#F5E6D3"));
    }

    private void updateDockButtonStyles() {
        stylePill(mBtnHalf, mDockMode == DOCK_HALF);
        stylePill(mBtnSide, mDockMode == DOCK_SIDE);
        stylePill(mBtnFull, mDockMode == DOCK_FULL);
    }

    private void applyShriradhakrishnaDockMode() {
        Window window = getWindow();
        if (window == null) return;
        WindowManager.LayoutParams lp = window.getAttributes();
        if (lp == null) return;

        window.setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));

        if (isInMultiWindowMode()) {
            lp.width = WindowManager.LayoutParams.MATCH_PARENT;
            lp.height = WindowManager.LayoutParams.MATCH_PARENT;
            lp.gravity = Gravity.TOP | Gravity.START;
            window.setAttributes(lp);
            window.clearFlags(
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                            | WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH);
            updateDockButtonStyles();
            return;
        }

        int[] size = new int[2];
        getScreenSize(size);
        lp.x = 0;
        lp.y = 0;

        if (mDockMode == DOCK_HALF) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                setTranslucent(true);
            }
            lp.width = WindowManager.LayoutParams.MATCH_PARENT;
            lp.height = Math.max(dpToPx(220), Math.round(size[1] * mSplitFraction));
            lp.gravity = Gravity.BOTTOM | Gravity.START;
            window.addFlags(
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                            | WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH);
            window.clearFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);
        } else if (mDockMode == DOCK_SIDE) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                setTranslucent(true);
            }
            lp.width = Math.max(dpToPx(280), Math.round(size[0] * mSplitFraction));
            lp.height = WindowManager.LayoutParams.MATCH_PARENT;
            lp.gravity = Gravity.TOP | Gravity.END;
            window.addFlags(
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                            | WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH);
            window.clearFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);
        } else {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                setTranslucent(false);
            }
            lp.width = WindowManager.LayoutParams.MATCH_PARENT;
            lp.height = WindowManager.LayoutParams.MATCH_PARENT;
            lp.gravity = Gravity.TOP | Gravity.START;
            window.clearFlags(
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                            | WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH);
        }

        window.setAttributes(lp);
        updateDockButtonStyles();
    }
}
"""

devtools_java.write_text(java_code, encoding="utf-8")
print("     [ok] Patched DevToolsActivity.java with translucent Half / Side / Full dock bar")
PYEOF

echo "==> Installing official transparent Shriradhakrishna NTP artwork & pinned Shriradhakrishna Sarvam helper"
TRANS_WP="${REPO_ROOT}/assets/wallpapers/shriradhakrishna_transparent.webp"
if [[ -f "${TRANS_WP}" ]]; then
  mkdir -p "${RES_BASE_DIR}/drawable-nodpi"
  rm -f \
    "${RES_BASE_DIR}/drawable-nodpi/shriradhakrishna_light.webp" \
    "${RES_BASE_DIR}/drawable-nodpi/shriradhakrishna_dark.webp"
  cp -f "${TRANS_WP}" "${RES_BASE_DIR}/drawable-nodpi/shriradhakrishna_transparent.webp"
  python3 - "${BUILD_GN}" <<'PYEOF'
import pathlib, sys
build_gn = pathlib.Path(sys.argv[1])
text = build_gn.read_text(encoding="utf-8")
for stale in (
    '"java/res_base/drawable-nodpi/shriradhakrishna_light.webp",',
    '"java/res_base/drawable-nodpi/shriradhakrishna_dark.webp",',
):
    text = text.replace(f"\n        {stale}", "").replace(f"\n    {stale}", "").replace(stale, "")
entry = '"java/res_base/drawable-nodpi/shriradhakrishna_transparent.webp",'
anchor = '"java/res_base/drawable/ic_launcher_round.xml",'
hdr_idx = text.find('android_resources("chrome_base_module_resources")')
idx = text.find(anchor, hdr_idx) if hdr_idx != -1 else -1
if idx != -1:
    line_start = text.rfind("\n", 0, idx) + 1
    indent = text[line_start:idx]
    pos = idx + len(anchor)
    if entry not in text[hdr_idx:]:
        text = text[:pos] + f"\n{indent}{entry}" + text[pos:]
        build_gn.write_text(text, encoding="utf-8")
        print("     [ok] Registered shriradhakrishna_transparent.webp in chrome_base_module_resources")
    else:
        build_gn.write_text(text, encoding="utf-8")
        print("     [skip] shriradhakrishna_transparent.webp already registered in BUILD.gn")
PYEOF
fi

python3 - "${SRC_DIR}" <<'PYEOF'
import pathlib, re, sys
src = pathlib.Path(sys.argv[1])
ntp_dir = src / "chrome/android/java/src/org/chromium/chrome/browser/ntp"
if ntp_dir.is_dir():
    old_java = ntp_dir / "ShriHomeSanctuary.java"
    if old_java.exists():
        old_java.unlink()
    helper_java = ntp_dir / "ShriradhakrishnaHomeSanctuary.java"
    helper_java.write_text("""// Shriradhakrishnasharnam Informatics — Shriradhakrishna Software Ecosystem
// Copyright (C) 2026 Shriradhakrishnasharnam Informatics
// Founder: B. R. Shriradhakrishnasharnam
// SPDX-License-Identifier: AGPL-3.0-or-later

package org.chromium.chrome.browser.ntp;

import android.content.Context;
import android.content.Intent;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * Attaches the pinned Shriradhakrishna Sarvam portal card, Official Portal link,
 * AGPLv3 attribution bar, and seamless transparent Shriradhakrishna sanctuary artwork
 * blended over subtle radial auras matching Light (#fdf8f2) and Dark (#160e0a) themes.
 */
public final class ShriradhakrishnaHomeSanctuary {
    public static final String SARVAM_PORTAL_TITLE = "Shriradhakrishna Sarvam";
    public static final String SARVAM_PORTAL_URL =
            "https://shriradhakrishnasharnam-informatics.github.io/shriradhakrishna-sarvam/";
    public static final String OFFICIAL_PORTAL_URL =
            "https://shriradhakrishnasharnam-informatics.github.io/";
    public static final String SOURCE_URL =
            "https://github.com/shriradhakrishnasharnam-informatics/shriradhakrishna-anveshaka";
    private static final String TAG = "shriradhakrishna_home_sanctuary";

    private ShriradhakrishnaHomeSanctuary() {}

    public static void attachBelowContent(ViewGroup ntpContainer) {
        if (ntpContainer == null || ntpContainer.findViewWithTag(TAG) != null) return;
        Context ctx = ntpContainer.getContext();
        float d = ctx.getResources().getDisplayMetrics().density;
        boolean isDark = (ctx.getResources().getConfiguration().uiMode
                & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
        int sanctuaryBg = Color.parseColor(isDark ? "#160e0a" : "#fdf8f2");
        int auraCenter = Color.parseColor(isDark ? "#593A1A" : "#FFF1CC");
        int textMuted = Color.parseColor(isDark ? "#D7C6BC" : "#53433B");
        int linkColor = Color.parseColor(isDark ? "#FFAB70" : "#B83B1E");

        LinearLayout root = new LinearLayout(ctx);
        root.setTag(TAG);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setGravity(Gravity.CENTER_HORIZONTAL);
        root.setBackgroundColor(sanctuaryBg);
        root.setPadding(Math.round(16 * d), Math.round(16 * d), Math.round(16 * d), 0);

        // 1. Pinned Shriradhakrishna Sarvam card
        LinearLayout card = new LinearLayout(ctx);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setPadding(Math.round(16 * d), Math.round(12 * d), Math.round(16 * d), Math.round(12 * d));
        GradientDrawable bg = new GradientDrawable();
        bg.setCornerRadius(16 * d);
        bg.setColor(Color.parseColor("#14223B"));
        bg.setStroke(Math.max(1, Math.round(1.2f * d)), Color.parseColor("#F2C45A"));
        card.setBackground(bg);
        card.setOnClickListener(v -> openUrl(ctx, SARVAM_PORTAL_URL));

        TextView title = new TextView(ctx);
        title.setText(SARVAM_PORTAL_TITLE);
        title.setTextColor(Color.parseColor("#FFF6D5"));
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f);
        title.setTypeface(title.getTypeface(), Typeface.BOLD);
        card.addView(title);

        TextView sub = new TextView(ctx);
        sub.setText("shriradhakrishnasharnam-informatics.github.io/shriradhakrishna-sarvam/");
        sub.setTextColor(Color.parseColor("#CBD5E1"));
        sub.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f);
        card.addView(sub);

        LinearLayout.LayoutParams cardLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        cardLp.bottomMargin = Math.round(12 * d);
        root.addView(card, cardLp);

        // 2. Attribution, Official Portal & AGPLv3 source links (above artwork)
        TextView attr = new TextView(ctx);
        attr.setText("A Shriradhakrishnasharnam Informatics Initiative");
        attr.setTextColor(textMuted);
        attr.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f);
        attr.setGravity(Gravity.CENTER);
        root.addView(attr);

        LinearLayout linkRow = new LinearLayout(ctx);
        linkRow.setOrientation(LinearLayout.HORIZONTAL);
        linkRow.setGravity(Gravity.CENTER);
        linkRow.setPadding(0, Math.round(4 * d), 0, Math.round(10 * d));

        TextView srcLink = new TextView(ctx);
        srcLink.setText("Source Code (GNU AGPLv3)");
        srcLink.setTextColor(linkColor);
        srcLink.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f);
        srcLink.setPadding(Math.round(8 * d), 0, Math.round(8 * d), 0);
        srcLink.setOnClickListener(v -> openUrl(ctx, SOURCE_URL));
        linkRow.addView(srcLink);

        TextView portalLink = new TextView(ctx);
        portalLink.setText("Official Portal");
        portalLink.setTextColor(linkColor);
        portalLink.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f);
        portalLink.setPadding(Math.round(8 * d), 0, Math.round(8 * d), 0);
        portalLink.setOnClickListener(v -> openUrl(ctx, OFFICIAL_PORTAL_URL));
        linkRow.addView(portalLink);

        root.addView(linkRow);

        // 3. Seamless transparent Shriradhakrishna artwork blended into #fdf8f2 / #160e0a (zero border/box)
        int resId = ctx.getResources().getIdentifier("shriradhakrishna_transparent", "drawable", ctx.getPackageName());
        if (resId != 0) {
            FrameLayout artworkWrap = new FrameLayout(ctx);
            GradientDrawable aura = new GradientDrawable();
            aura.setGradientType(GradientDrawable.RADIAL_GRADIENT);
            aura.setGradientCenter(0.5f, 0.42f);
            aura.setGradientRadius(Math.round(320 * d));
            aura.setColors(new int[]{auraCenter, sanctuaryBg});
            artworkWrap.setBackground(aura);

            ImageView img = new ImageView(ctx);
            img.setImageResource(resId);
            img.setAdjustViewBounds(true);
            img.setScaleType(ImageView.ScaleType.FIT_CENTER);
            img.setContentDescription("Shriradhakrishna Sanctuary Transparent Wallpaper");
            FrameLayout.LayoutParams imgLp = new FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            imgLp.gravity = Gravity.CENTER_HORIZONTAL | Gravity.BOTTOM;
            artworkWrap.addView(img, imgLp);

            // Soft bottom-edge alpha feather dissolving effortlessly into solid theme background
            View feather = new View(ctx);
            GradientDrawable fade = new GradientDrawable(
                    GradientDrawable.Orientation.TOP_BOTTOM,
                    new int[]{Color.TRANSPARENT, sanctuaryBg});
            feather.setBackground(fade);
            FrameLayout.LayoutParams fLp = new FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, Math.round(48 * d));
            fLp.gravity = Gravity.BOTTOM;
            artworkWrap.addView(feather, fLp);

            LinearLayout.LayoutParams wrapLp = new LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            wrapLp.gravity = Gravity.CENTER_HORIZONTAL;
            root.addView(artworkWrap, wrapLp);
        }

        ntpContainer.addView(root, new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
    }

    private static void openUrl(Context ctx, String url) {
        try {
            Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
            i.setPackage(ctx.getPackageName());
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            ctx.startActivity(i);
        } catch (Throwable ignored) {}
    }
}
""", encoding="utf-8")
    print("     [ok] Wrote ShriradhakrishnaHomeSanctuary.java (transparent radial-blended wallpaper)")

    gni = src / "chrome/android/chrome_java_sources.gni"
    gni_entry = '"java/src/org/chromium/chrome/browser/ntp/ShriradhakrishnaHomeSanctuary.java",'
    if gni.is_file():
        gni_text = gni.read_text(encoding="utf-8")
        gni_text = gni_text.replace(
            '"java/src/org/chromium/chrome/browser/ntp/ShriHomeSanctuary.java",',
            gni_entry,
        )
        if gni_entry not in gni_text:
            anchor = '"java/src/org/chromium/chrome/browser/ntp/NewTabPageLayout.java",'
            idx = gni_text.find(anchor)
            if idx != -1:
                ls = gni_text.rfind("\n", 0, idx) + 1
                ind = gni_text[ls:idx]
                pos = idx + len(anchor)
                gni_text = gni_text[:pos] + f"\n{ind}{gni_entry}" + gni_text[pos:]
                print("     [ok] Registered ShriradhakrishnaHomeSanctuary.java in chrome_java_sources.gni")
        gni.write_text(gni_text, encoding="utf-8")

    ntp_layout = ntp_dir / "NewTabPageLayout.java"
    if ntp_layout.is_file():
        code = ntp_layout.read_text(encoding="utf-8")
        code = code.replace("ShriHomeSanctuary.attachBelowContent", "ShriradhakrishnaHomeSanctuary.attachBelowContent")
        if "ShriradhakrishnaHomeSanctuary.attachBelowContent" not in code:
            patched = re.sub(
                r'(protected\s+void\s+onFinishInflate\s*\(\s*\)\s*\{\s*super\.onFinishInflate\(\);\s*)',
                r'\1ShriradhakrishnaHomeSanctuary.attachBelowContent(this);\n        ',
                code,
                count=1,
            )
            if patched != code:
                code = patched
                print("     [ok] Hooked ShriradhakrishnaHomeSanctuary into NewTabPageLayout.onFinishInflate()")
            else:
                print("     [warn] Could not auto-hook NewTabPageLayout.onFinishInflate(); verify manually")
        ntp_layout.write_text(code, encoding="utf-8")
else:
    print("     [skip] NTP directory not present in checkout")
PYEOF

echo "==> Shriradhakrishna Anveshaka patch application complete."
