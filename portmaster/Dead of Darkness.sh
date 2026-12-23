#!/bin/bash
# PORTMASTER: dead-of-darkness.zip, Dead of Darkness.sh

XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}

if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
elif [ -d "$HOME/.config/PortMaster/" ]; then
  controlfolder="$HOME/.config/PortMaster"
elif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then
  controlfolder="$XDG_DATA_HOME/PortMaster"
else
  controlfolder="/roms/ports/PortMaster"
fi

[ -f "$controlfolder/control.txt" ] && source "$controlfolder/control.txt"
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
type get_controls >/dev/null 2>&1 && get_controls

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
if [ -d "$SCRIPT_DIR/dead-of-darkness" ]; then
  GAMEDIR="$SCRIPT_DIR/dead-of-darkness"
else
  GAMEDIR="/${directory:-roms}/ports/dead-of-darkness"
fi
cd "$GAMEDIR" || exit 1

mv -f "$GAMEDIR/log.txt" "$GAMEDIR/log.prev.txt" 2>/dev/null
> "$GAMEDIR/log.txt" && exec > >(tee "$GAMEDIR/log.txt") 2>&1
echo "Dead of Darkness: ${CFW_NAME:-linux} on ${DEVICE_NAME:-$(uname -n)} (${DEVICE_ARCH:-$(uname -m)}), ${DISPLAY_WIDTH:-?}x${DISPLAY_HEIGHT:-?}, RAM $(awk '/MemTotal/{print int($2/1024)" MB"}' /proc/meminfo)"

if [ "$(uname -m)" != aarch64 ]; then
  type pm_message >/dev/null 2>&1 && pm_message "Dead of Darkness requires a 64-bit ARM (aarch64) system (this one: $(uname -m))."
  sleep 8
  type pm_finish >/dev/null 2>&1 && pm_finish
  exit 1
fi

if [ ! -f "$GAMEDIR/gmloadernext.aarch64" ]; then
  type pm_message >/dev/null 2>&1 && pm_message "Missing gmloadernext.aarch64 runtime in $GAMEDIR."
  sleep 8
  type pm_finish >/dev/null 2>&1 && pm_finish
  exit 1
fi

# On-device first-launch packing if game.port is not pre-built
if [ ! -f "$GAMEDIR/game.port" ]; then
  DATA_SRC=""
  if [ -f "$GAMEDIR/gamedata/data.win" ]; then
    DATA_SRC="$GAMEDIR/gamedata/data.win"
  elif [ -f "$GAMEDIR/gamedata/game.unx" ]; then
    DATA_SRC="$GAMEDIR/gamedata/game.unx"
  fi

  if [ -z "$DATA_SRC" ] || [ ! -f "$GAMEDIR/lib/arm64-v8a/libyoyo.so" ]; then
    type pm_message >/dev/null 2>&1 && pm_message "Missing game.port (or gamedata/data.win + lib/arm64-v8a/libyoyo.so) in $GAMEDIR."
    sleep 8
    type pm_finish >/dev/null 2>&1 && pm_finish
    exit 1
  fi

  if ! command -v zip >/dev/null 2>&1; then
    type pm_message >/dev/null 2>&1 && pm_message "Missing 'zip' tool for on-device packaging; pack game.port on PC with build.sh."
    sleep 8
    type pm_finish >/dev/null 2>&1 && pm_finish
    exit 1
  fi

  type pm_message >/dev/null 2>&1 && pm_message "Packing Dead of Darkness game.port (first launch only)..."
  STAGE="$GAMEDIR/.pack_stage"
  rm -rf "$STAGE"
  mkdir -p "$STAGE/assets" "$STAGE/lib/arm64-v8a"
  cp -f "$GAMEDIR/lib/arm64-v8a/libyoyo.so" "$STAGE/lib/arm64-v8a/libyoyo.so"
  cp -f "$DATA_SRC" "$STAGE/assets/game.droid"
  for f in "$GAMEDIR/gamedata"/audiogroup*.dat \
           "$GAMEDIR/gamedata"/*.ttf \
           "$GAMEDIR/gamedata"/*.otf \
           "$GAMEDIR/gamedata"/dod_locale.csv \
           "$GAMEDIR/gamedata"/credits.txt \
           "$GAMEDIR/gamedata"/options.ini; do
    [ -f "$f" ] && cp -f "$f" "$STAGE/assets/"
  done
  (cd "$STAGE" && zip -q -r -0 "$GAMEDIR/game.port.tmp" lib assets)
  if [ $? -eq 0 ] && [ -s "$GAMEDIR/game.port.tmp" ]; then
    mv -f "$GAMEDIR/game.port.tmp" "$GAMEDIR/game.port"
    rm -rf "$STAGE"
    echo "Packed $GAMEDIR/game.port successfully."
  else
    rm -rf "$STAGE" "$GAMEDIR/game.port.tmp"
    type pm_message >/dev/null 2>&1 && pm_message "Failed to pack game.port."
    sleep 8
    type pm_finish >/dev/null 2>&1 && pm_finish
    exit 1
  fi
fi

mkdir -p "$GAMEDIR/saves"

# Wayland / Sway defaults (ROCKNIX on RG Vita PRO)
for _wsock in /var/run/0-runtime-dir/wayland-1 /var/run/0-runtime-dir/wayland-0; do
  if [ -S "$_wsock" ]; then
    export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/var/run/0-runtime-dir}"
    export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-$(basename "$_wsock")}"
    export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-wayland}"
    export SDL_AUDIODRIVER="${SDL_AUDIODRIVER:-pulseaudio}"
    export MALI_WAYLAND_AFBC="${MALI_WAYLAND_AFBC:-0}"
    break
  fi
done

[ -n "${sdl_controllerconfig:-}" ] && export SDL_GAMECONTROLLERCONFIG="${SDL_GAMECONTROLLERCONFIG:-$sdl_controllerconfig}"
if [ -z "${SDL_GAMECONTROLLERCONFIG_FILE:-}" ] && [ -f "$controlfolder/gamecontrollerdb.txt" ]; then
  export SDL_GAMECONTROLLERCONFIG_FILE="$controlfolder/gamecontrollerdb.txt"
fi

export LD_LIBRARY_PATH="$GAMEDIR/lib:$GAMEDIR/lib/arm64-v8a:$GAMEDIR/libs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# Load optional per-game user overrides
[ -f "$GAMEDIR/port.env" ] && source "$GAMEDIR/port.env"

chmod +x "$GAMEDIR/gmloadernext.aarch64" 2>/dev/null || true

if [ -n "${GPTOKEYB:-}" ]; then
  $GPTOKEYB "gmloadernext.aarch64" &
fi
type pm_platform_helper >/dev/null 2>&1 && pm_platform_helper "$GAMEDIR/gmloadernext.aarch64" >/dev/null

# Cold boot loads ~700 MiB of assets (~20-25s), which can outlast ROCKNIX's
# default sway_fullscreen timeout; ensure Sway focuses and fullscreens the
# window as soon as gmloadernext creates it.
SWAY_WATCHER_PID=""
if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v swaymsg >/dev/null 2>&1; then
  export SWAYSOCK="${SWAYSOCK:-${XDG_RUNTIME_DIR:-/var/run/0-runtime-dir}/sway-ipc.0.sock}"
  if [ -S "$SWAYSOCK" ]; then
    (
      _i=0
      while [ "$_i" -lt 120 ]; do
        if swaymsg -t get_tree 2>/dev/null | grep -q '"app_id": "gmloadernext.aarch64"'; then
          sleep 0.5
          swaymsg '[app_id="gmloadernext.aarch64"] focus, fullscreen enable' >/dev/null 2>&1 || true
          sleep 1.5
          swaymsg '[app_id="gmloadernext.aarch64"] focus, fullscreen enable' >/dev/null 2>&1 || true
          break
        fi
        sleep 0.5
        _i=$((_i + 1))
      done
    ) &
    SWAY_WATCHER_PID=$!
  fi
fi

./gmloadernext.aarch64 -c "$GAMEDIR/gmloader.json"
rc=$?
[ -n "$SWAY_WATCHER_PID" ] && kill "$SWAY_WATCHER_PID" 2>/dev/null || true
echo "Dead of Darkness exited ($rc)"

type pm_finish >/dev/null 2>&1 && pm_finish
exit $rc
