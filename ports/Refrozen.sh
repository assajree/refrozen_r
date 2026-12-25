#!/bin/sh
# reFrozen (Warcraft III: The Frozen Throne 1.26a) launcher for R36H / playOS.
# Pure ASCII English, Unix LF. Do NOT restart playfe.service from here.

set -u

PORT_DIR="/roms/ports/refrozen"
GAMEDATA_SRC="/roms/ports/openwarcraft3/gamedata"
GAME_VIEW="/tmp/refrozen-game"

if [ ! -x "$PORT_DIR/refrozen" ]; then
    echo "refrozen binary not found in $PORT_DIR" >&2
    exit 1
fi
if [ ! -d "$GAMEDATA_SRC" ]; then
    echo "Warcraft III gamedata not found at $GAMEDATA_SRC" >&2
    exit 1
fi

# Build case-sensitive symlink view on tmpfs without modifying gamedata dir.
rm -rf "$GAME_VIEW"
mkdir -p "$GAME_VIEW"
for f in "$GAMEDATA_SRC"/*; do
    ln -s "$f" "$GAME_VIEW/$(basename "$f")"
done
[ -e "$GAME_VIEW/war3.exe" ] || ln -s "$GAMEDATA_SRC/War3.exe" "$GAME_VIEW/war3.exe"
[ -e "$GAME_VIEW/game.dll" ] || ln -s "$GAMEDATA_SRC/Game.dll" "$GAME_VIEW/game.dll"
[ -e "$GAME_VIEW/War3xLocal.mpq" ] || ln -s "$GAMEDATA_SRC/War3xlocal.mpq" "$GAME_VIEW/War3xLocal.mpq"
[ -f "$PORT_DIR/msvcr80.dll" ] && ln -sf "$PORT_DIR/msvcr80.dll" "$GAME_VIEW/msvcr80.dll"

# Full GO-Super Gamepad (484b:1100) mapping including back/start/L3/R3.
export SDL_GAMECONTROLLERCONFIG="1900bb3e4b4800000011000000010000,GO-Super Gamepad,a:b0,b:b1,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,dpup:b8,dpdown:b9,dpleft:b10,dpright:b11,back:b12,start:b13,leftstick:b14,rightstick:b15,leftx:a0,lefty:a1,rightx:a2,righty:a3,platform:Linux,"

# Read swap_ab preference from playfe.cfg if present.
SWAP_AB=0
PLAYFE_CFG="/home/ark/.config/playfe/playfe.cfg"
if [ -r "$PLAYFE_CFG" ]; then
    if grep -qE '^\s*swap_ab\s*=\s*(1|true|yes)\s*$' "$PLAYFE_CFG"; then
        SWAP_AB=1
    fi
fi

# Read fps_osd preference from refrozen.cfg if REFROZEN_FPS_OSD is not already set.
FPS_OSD="0"
REFROZEN_CFG="$PORT_DIR/refrozen.cfg"
if [ -r "$REFROZEN_CFG" ]; then
    if grep -qE '^\s*fps_osd\s*=\s*(1|true|yes|TRUE|YES)\s*$' "$REFROZEN_CFG"; then
        FPS_OSD="1"
    fi
fi

export LD_LIBRARY_PATH="$PORT_DIR:/usr/lib/aarch64-linux-gnu"
export LD_PRELOAD="$PORT_DIR/libmali_gbm_shim.so"
export SDL_VIDEODRIVER="KMSDRM"
export SDL_AUDIODRIVER="alsa"
export REFROZEN_GFX="gles"
export REFROZEN_GLES_TEX16="1"
export REFROZEN_FAST_FP="1"
export REFROZEN_FPS_OSD="${REFROZEN_FPS_OSD:-$FPS_OSD}"
export REFROZEN_RES_W="640"
export REFROZEN_RES_H="480"
export REFROZEN_RES_BPP="32"
export REFROZEN_GAMEPAD="1"
export REFROZEN_SWAP_AB="$SWAP_AB"

# Lock CPU/DMC/GPU governors to performance for the session and always restore on exit.
CPU_GOV_PATH="/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"
DMC_GOV_PATH="/sys/class/devfreq/dmc/governor"
GPU_GOV_PATH="/sys/class/devfreq/ff400000.gpu/governor"

ORIG_CPU_GOV=$(cat "$CPU_GOV_PATH" 2>/dev/null || echo "")
ORIG_DMC_GOV=$(cat "$DMC_GOV_PATH" 2>/dev/null || echo "")
ORIG_GPU_GOV=$(cat "$GPU_GOV_PATH" 2>/dev/null || echo "")

set_gov() {
    [ -n "$2" ] && [ -e "$1" ] || return 0
    if [ -w "$1" ]; then
        printf '%s\n' "$2" > "$1" 2>/dev/null || true
    else
        sudo -n sh -c "printf '%s\n' '$2' > '$1'" 2>/dev/null || true
    fi
}

cleanup_gov() {
    set_gov "$CPU_GOV_PATH" "$ORIG_CPU_GOV"
    set_gov "$DMC_GOV_PATH" "$ORIG_DMC_GOV"
    set_gov "$GPU_GOV_PATH" "$ORIG_GPU_GOV"
}
trap cleanup_gov EXIT INT TERM HUP

if [ "${REFROZEN_NO_PERF_GOV:-0}" != "1" ]; then
    set_gov "$CPU_GOV_PATH" "performance"
    set_gov "$DMC_GOV_PATH" "performance"
    set_gov "$GPU_GOV_PATH" "performance"
fi

cd "$PORT_DIR"
./refrozen --game "$GAME_VIEW"
RC=$?
exit $RC
