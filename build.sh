#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$ROOT/work"
OUT="$ROOT/out/portmaster"
PORTDIR="$OUT/dead-of-darkness"

GOG_SRC=""
RUNTIME_DIR=""
YOYO_SRC=""
MAKE_RELEASE=0
RELEASE_TAG="v1.0.0"

usage() {
  cat <<EOF
Usage: ./build.sh [options]

Options:
  --game <path>        Path to GOG installer (setup_dead_of_darkness_*.exe) or extracted game directory
  --runtime <dir>      Directory containing gmloadernext.aarch64 and lib/arm64-v8a/{libc++_shared.so,libm.so,libcompiler_rt.so}
  --yoyo <path>        Path to GameMaker 2023.8+/2024.x ARM64 VM libyoyo.so (or a .port/.apk ZIP containing lib/arm64-v8a/libyoyo.so)
  --release [tag]      Also create clean open-source runtime zip in out/ (no game files, no libyoyo.so)
  -h, --help           Show this help
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --game)    GOG_SRC="$2"; shift 2 ;;
    --runtime) RUNTIME_DIR="$2"; shift 2 ;;
    --yoyo)    YOYO_SRC="$2"; shift 2 ;;
    --release)
      MAKE_RELEASE=1
      if [ $# -ge 2 ] && [[ "$2" != --* ]]; then
        RELEASE_TAG="$2"; shift 2
      else
        shift
      fi
      ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

# Auto-detect extracted work/gog if --game omitted
if [ -z "$GOG_SRC" ] && [ -f "$WORK/gog/data.win" ]; then
  GOG_SRC="$WORK/gog"
fi

if [ -z "$GOG_SRC" ]; then
  echo "ERROR: Provide --game <setup.exe or extracted game dir>" >&2
  exit 1
fi
if [ -z "$RUNTIME_DIR" ] || [ ! -f "$RUNTIME_DIR/gmloadernext.aarch64" ]; then
  echo "ERROR: Provide --runtime <dir containing gmloadernext.aarch64 and lib/arm64-v8a/>" >&2
  exit 1
fi

# 1. Resolve/extract game directory
GAMEDATA_DIR=""
if [ -f "$GOG_SRC" ] && [[ "$GOG_SRC" == *.exe ]]; then
  echo "==> Extracting GOG installer: $GOG_SRC"
  mkdir -p "$WORK/gog"
  innoextract -d "$WORK/gog" "$GOG_SRC"
  GAMEDATA_DIR="$WORK/gog"
elif [ -d "$GOG_SRC" ]; then
  GAMEDATA_DIR="$GOG_SRC"
else
  echo "ERROR: Invalid --game path: $GOG_SRC" >&2
  exit 1
fi

DATA_FILE=""
if [ -f "$GAMEDATA_DIR/data.win" ]; then
  DATA_FILE="$GAMEDATA_DIR/data.win"
elif [ -f "$GAMEDATA_DIR/game.unx" ]; then
  DATA_FILE="$GAMEDATA_DIR/game.unx"
else
  echo "ERROR: Neither data.win nor game.unx found in $GAMEDATA_DIR" >&2
  exit 1
fi

# 2. Validate GameMaker VM container & GLSL ES shaders
echo "==> Validating GameMaker container: $DATA_FILE"
python3 - "$DATA_FILE" <<'PY'
import struct, sys
p = sys.argv[1]
with open(p, "rb") as f:
    data = f.read()
assert data[:4] == b"FORM", "Not a valid GameMaker FORM container"
tot = struct.unpack_from("<I", data, 4)[0]
assert tot + 8 == len(data), f"FORM size mismatch: {tot+8} != {len(data)}"
pos = 8; chunks = {}
while pos < 8 + tot:
    cid = data[pos:pos+4].decode("ascii", "replace")
    clen = struct.unpack_from("<I", data, pos+4)[0]
    chunks[cid] = (pos+8, clen); pos += 8 + clen
assert "CODE" in chunks and chunks["CODE"][1] > 8, "YYC build detected (empty CODE chunk) - VM build required"
assert "SHDR" in chunks, "Missing SHDR chunk"
# Verify all shaders have GLSL ES source
off, ln = chunks["SHDR"]
cnt = struct.unpack_from("<I", data, off)[0]
ptrs = struct.unpack_from(f"<{cnt}I", data, off+4)
missing = 0
for sp in ptrs:
    _, _, gles_v, gles_f = struct.unpack_from("<4I", data, sp)
    if gles_v == 0 or gles_f == 0:
        missing += 1
assert missing == 0, f"{missing} shaders missing GLSL ES source"
print(f"    OK: GameMaker VM (CODE={chunks['CODE'][1]//1024} KiB, SHDR={cnt} GLSL_ES shaders, TXTR={chunks['TXTR'][1]/1048576:.1f} MiB, AUDO={chunks['AUDO'][1]/1048576:.1f} MiB)")
PY

# 3. Resolve libyoyo.so
YOYO_FILE=""
if [ -n "$YOYO_SRC" ]; then
  if [ -f "$YOYO_SRC" ] && [[ "$YOYO_SRC" == *.so ]]; then
    YOYO_FILE="$YOYO_SRC"
  elif [ -f "$YOYO_SRC" ]; then
    echo "==> Extracting lib/arm64-v8a/libyoyo.so from $YOYO_SRC"
    mkdir -p "$WORK/yoyo"
    unzip -o -j "$YOYO_SRC" "lib/arm64-v8a/libyoyo.so" -d "$WORK/yoyo" >/dev/null
    YOYO_FILE="$WORK/yoyo/libyoyo.so"
  fi
fi

if [ -z "$YOYO_FILE" ] || [ ! -f "$YOYO_FILE" ]; then
  echo "ERROR: Provide --yoyo <path to ARM64 VM libyoyo.so or .port/.apk containing it>" >&2
  exit 1
fi

echo "==> Validating ARM64 VM libyoyo.so compatibility (GM 2023.8 - 2023.11)..."
python3 - "$YOYO_FILE" <<'PY'
import sys
d = open(sys.argv[1], "rb").read()
assert d[:4] == b"\x7fELF" and d[4] == 2, "libyoyo.so is not a 64-bit ELF"
has_bz2 = b"BZ2_bzDecompress" in d
has_23_8 = b"asset_get_ids" in d
has_24_2 = b"handle_parse" in d
assert has_bz2, "libyoyo.so lacks BZ2+QOI texture support (too old; need GM 2023.8 - 2023.11)"
assert has_23_8, "libyoyo.so lacks GM 2023.8+ pushref (0xfff5) support (need GM 2023.8 - 2023.11)"
if has_24_2:
    print("    WARNING: libyoyo.so appears to be GM 2024.2+; Dead of Darkness expects GM 2023.8 - 2023.11 and may fail with room struct size mismatch.", file=sys.stderr)
else:
    print(f"    OK: Compatible GM 2023.8 - 2023.11 ARM64 VM libyoyo.so ({len(d)//1024} KiB)")
PY

# 4. Stage PortMaster tree
echo "==> Staging PortMaster package in $OUT"
rm -rf "$OUT"
mkdir -p "$PORTDIR/lib/arm64-v8a" "$PORTDIR/saves" "$PORTDIR/license" "$PORTDIR/gamedata"

cp -f "$ROOT/portmaster/Dead of Darkness.sh" "$OUT/Dead of Darkness.sh"
chmod +x "$OUT/Dead of Darkness.sh"
cp -f "$ROOT/portmaster/dead-of-darkness/gmloader.json" "$PORTDIR/gmloader.json"
cp -f "$ROOT/portmaster/dead-of-darkness/port.env" "$PORTDIR/port.env"
cp -f "$ROOT/portmaster/dead-of-darkness/gamedata/.gitkeep" "$PORTDIR/gamedata/.gitkeep"
cp -f "$ROOT/portmaster/dead-of-darkness/license/"* "$PORTDIR/license/" 2>/dev/null || true

# Copy open-source ARM64 runtime
cp -f "$RUNTIME_DIR/gmloadernext.aarch64" "$PORTDIR/gmloadernext.aarch64"
chmod +x "$PORTDIR/gmloadernext.aarch64"
for lib in libc++_shared.so libm.so libcompiler_rt.so; do
  if [ -f "$RUNTIME_DIR/lib/arm64-v8a/$lib" ]; then
    cp -f "$RUNTIME_DIR/lib/arm64-v8a/$lib" "$PORTDIR/lib/arm64-v8a/$lib"
  else
    echo "ERROR: Missing $RUNTIME_DIR/lib/arm64-v8a/$lib" >&2
    exit 1
  fi
done

# 5. Pack uncompressed game.port (zip -0 for fast streaming of audiogroups & game.droid)
STAGE="$WORK/port_stage"
rm -rf "$STAGE"
mkdir -p "$STAGE/assets" "$STAGE/lib/arm64-v8a"

cp -f "$YOYO_FILE" "$STAGE/lib/arm64-v8a/libyoyo.so"
cp -f "$DATA_FILE" "$STAGE/assets/game.droid"

copied_extra=0
for pattern in "audiogroup*.dat" "*.ttf" "*.otf" "dod_locale.csv" "credits.txt" "options.ini"; do
  shopt -s nullglob
  for f in "$GAMEDATA_DIR"/$pattern; do
    cp -f "$f" "$STAGE/assets/"
    copied_extra=$((copied_extra + 1))
  done
  shopt -u nullglob
done

echo "==> Packing $PORTDIR/game.port ($copied_extra extra asset files, store-only zip -0)..."
(cd "$STAGE" && zip -q -r -0 "$PORTDIR/game.port" lib assets)
rm -rf "$STAGE"

ls -lh "$PORTDIR/game.port"

# 6. Optional clean open-source runtime release archive (NO game files, NO proprietary libyoyo.so)
if [ "$MAKE_RELEASE" -eq 1 ]; then
  REL_ZIP="$ROOT/out/Dead-of-Darkness-ARM64-Runtime-${RELEASE_TAG}.zip"
  REL_STAGE="$WORK/rel_stage"
  rm -rf "$REL_STAGE" "$REL_ZIP"
  mkdir -p "$REL_STAGE/dead-of-darkness/lib/arm64-v8a" "$REL_STAGE/dead-of-darkness/saves" "$REL_STAGE/dead-of-darkness/gamedata" "$REL_STAGE/dead-of-darkness/license"
  cp -f "$OUT/Dead of Darkness.sh" "$REL_STAGE/Dead of Darkness.sh"
  cp -f "$PORTDIR/gmloader.json" "$REL_STAGE/dead-of-darkness/"
  cp -f "$PORTDIR/port.env" "$REL_STAGE/dead-of-darkness/"
  cp -f "$PORTDIR/gamedata/.gitkeep" "$REL_STAGE/dead-of-darkness/gamedata/"
  cp -f "$PORTDIR/gmloadernext.aarch64" "$REL_STAGE/dead-of-darkness/"
  cp -f "$PORTDIR/lib/arm64-v8a/libc++_shared.so" "$PORTDIR/lib/arm64-v8a/libm.so" "$PORTDIR/lib/arm64-v8a/libcompiler_rt.so" "$REL_STAGE/dead-of-darkness/lib/arm64-v8a/"
  cp -f "$PORTDIR/license/"* "$REL_STAGE/dead-of-darkness/license/" 2>/dev/null || true
  if [ -f "$ROOT/art/Dead of Darkness.png" ]; then
    cp -f "$ROOT/art/Dead of Darkness.png" "$REL_STAGE/Dead of Darkness.png"
  fi
  (cd "$REL_STAGE" && zip -q -r -9 "$REL_ZIP" .)
  rm -rf "$REL_STAGE"
  echo "==> Built clean open-source runtime archive: $REL_ZIP ($(du -h "$REL_ZIP" | awk '{print $1}'))"
fi

echo "==> Build complete: $OUT"
