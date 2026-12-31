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
[ -f "$PORT_DIR/CustomKeys.txt" ] && ln -sf "$PORT_DIR/CustomKeys.txt" "$GAME_VIEW/CustomKeys.txt"

# Full GO-Super Gamepad (484b:1100) mapping including back/start/L3/R3.
export SDL_GAMECONTROLLERCONFIG="1900bb3e4b4800000011000000010000,GO-Super Gamepad,a:b0,b:b1,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,dpup:b8,dpdown:b9,dpleft:b10,dpright:b11,back:b12,start:b13,leftstick:b14,rightstick:b15,leftx:a0,lefty:a1,rightx:a2,righty:a3,platform:Linux,"

# Read swap_ab preference: playOS (playfe.cfg) first, then dArkOS/ArkOS/ES.
SWAP_AB=0
PLAYFE_CFG="/home/ark/.config/playfe/playfe.cfg"
ES_CFG="/home/ark/.emulationstation/es_settings.cfg"
if [ -r "$PLAYFE_CFG" ]; then
    if grep -qE '^\s*swap_ab\s*=\s*(1|true|yes|TRUE|YES)\s*$' "$PLAYFE_CFG"; then
        SWAP_AB=1
    fi
elif [ -e "/var/cache/Switch_AB" ]; then
    SWAP_AB=1
elif [ -r "$ES_CFG" ]; then
    if grep -qE 'name="InvertButtons"[[:space:]]+value="(true|1)"' "$ES_CFG"; then
        SWAP_AB=1
    fi
fi

# Read preferences from refrozen.cfg if env vars are not already set.
FPS_OSD="0"
FPS_CAP="20"
CURSOR_SPEED="320"
CURSOR_DEADZONE="0.18"
CURSOR_POLL_HZ="60"
CURSOR_SMOOTHING="0.35"
CTRL_PROFILE="rts.cfg"
CTRL_TOGGLE="select_l3"
CTRL_OVERLAY="1"
CTRL_OVERLAY_DELAY_MS="300"
CTRL_OVERLAY_BADGE_SIZE="11"
CTRL_OVERLAY_BADGE_ALIGN="auto"
SELF_CAST_WINDOW_MS="400"
AUTO_SNAP_MENU="1"
AUTO_SNAP_DIALOG_TARGET="first"
RENDER_SCALE="1.0"
REFROZEN_CFG="$PORT_DIR/refrozen.cfg"
if [ -r "$REFROZEN_CFG" ]; then
    if grep -qE '^\s*fps_osd\s*=\s*(1|true|yes|TRUE|YES)\s*$' "$REFROZEN_CFG"; then
        FPS_OSD="1"
    fi
    CFG_FPS_CAP=$(sed -nE 's/^\s*fps_cap\s*=\s*([0-9]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_FPS_CAP" ] && FPS_CAP="$CFG_FPS_CAP"
    CFG_SPEED=$(sed -nE 's/^\s*cursor_speed\s*=\s*([0-9]+(\.[0-9]+)?)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_SPEED" ] && CURSOR_SPEED="$CFG_SPEED"
    CFG_DZ=$(sed -nE 's/^\s*cursor_deadzone\s*=\s*([0-9]*\.[0-9]+|[0-9]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_DZ" ] && CURSOR_DEADZONE="$CFG_DZ"
    CFG_POLL=$(sed -nE 's/^\s*cursor_poll_hz\s*=\s*([0-9]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_POLL" ] && CURSOR_POLL_HZ="$CFG_POLL"
    CFG_SMOOTH=$(sed -nE 's/^\s*cursor_smoothing\s*=\s*([0-9]*\.[0-9]+|[0-9]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_SMOOTH" ] && CURSOR_SMOOTHING="$CFG_SMOOTH"
    CFG_PROF=$(sed -nE 's/^\s*controller_profile\s*=\s*([^#[:space:]]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_PROF" ] && CTRL_PROFILE="$CFG_PROF"
    CFG_TOGGLE=$(sed -nE 's/^\s*controller_profile_toggle\s*=\s*([^#[:space:]]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_TOGGLE" ] && CTRL_TOGGLE="$CFG_TOGGLE"
    CFG_OV=$(sed -nE 's/^\s*controller_overlay\s*=\s*(0|1|true|false|yes|no|TRUE|FALSE|YES|NO)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    case "$CFG_OV" in
        0|false|no|FALSE|NO) CTRL_OVERLAY="0" ;;
        1|true|yes|TRUE|YES) CTRL_OVERLAY="1" ;;
    esac
    CFG_OV_DELAY=$(sed -nE 's/^\s*controller_overlay_delay_ms\s*=\s*([0-9]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_OV_DELAY" ] && CTRL_OVERLAY_DELAY_MS="$CFG_OV_DELAY"
    CFG_OV_BSIZE=$(sed -nE 's/^\s*controller_overlay_badge_size\s*=\s*([0-9]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_OV_BSIZE" ] && CTRL_OVERLAY_BADGE_SIZE="$CFG_OV_BSIZE"
    CFG_OV_BALIGN=$(sed -nE 's/^\s*controller_overlay_badge_align\s*=\s*(auto|topleft|center)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_OV_BALIGN" ] && CTRL_OVERLAY_BADGE_ALIGN="$CFG_OV_BALIGN"
    CFG_SELF_CAST=$(sed -nE 's/^\s*self_cast_window_ms\s*=\s*([0-9]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_SELF_CAST" ] && SELF_CAST_WINDOW_MS="$CFG_SELF_CAST"
    CFG_SNAP=$(sed -nE 's/^\s*auto_snap_menu\s*=\s*(0|1|true|false|yes|no|TRUE|FALSE|YES|NO)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    case "$CFG_SNAP" in
        0|false|no|FALSE|NO) AUTO_SNAP_MENU="0" ;;
        1|true|yes|TRUE|YES) AUTO_SNAP_MENU="1" ;;
    esac
    CFG_SNAP_TGT=$(sed -nE 's/^\s*auto_snap_dialog_target\s*=\s*(first|last)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_SNAP_TGT" ] && AUTO_SNAP_DIALOG_TARGET="$CFG_SNAP_TGT"
    CFG_SCALE=$(sed -nE 's/^\s*render_scale\s*=\s*([0-9]*\.[0-9]+|[0-9]+)\s*$/\1/p' "$REFROZEN_CFG" | tail -n 1)
    [ -n "$CFG_SCALE" ] && RENDER_SCALE="$CFG_SCALE"
fi

export LD_LIBRARY_PATH="$PORT_DIR:/usr/lib/aarch64-linux-gnu"
export LD_PRELOAD="$PORT_DIR/libmali_gbm_shim.so"
export SDL_VIDEODRIVER="KMSDRM"
export SDL_AUDIODRIVER="alsa"
export REFROZEN_GFX="gles"
export REFROZEN_GLES_TEX16="1"
export REFROZEN_FAST_FP="1"
export REFROZEN_RENDER_SCALE="${REFROZEN_RENDER_SCALE:-$RENDER_SCALE}"
export REFROZEN_FPS_OSD="${REFROZEN_FPS_OSD:-$FPS_OSD}"
export REFROZEN_FPS_CAP="${REFROZEN_FPS_CAP:-$FPS_CAP}"
export REFROZEN_RES_W="640"
export REFROZEN_RES_H="480"
export REFROZEN_RES_BPP="32"
export REFROZEN_GAMEPAD="1"
# Disable 5s hang-dump SIGUSR2 watchdog on RK3326 (large custom maps like DotA
# take >60s to compile JASS and async-signal backtrace() can fault libgcc_s).
export REFROZEN_WATCHDOG_SECS="${REFROZEN_WATCHDOG_SECS:-0}"
export REFROZEN_SWAP_AB="$SWAP_AB"
export REFROZEN_CURSOR_SPEED="${REFROZEN_CURSOR_SPEED:-$CURSOR_SPEED}"
export REFROZEN_CURSOR_DEADZONE="${REFROZEN_CURSOR_DEADZONE:-$CURSOR_DEADZONE}"
export REFROZEN_CURSOR_POLL_HZ="${REFROZEN_CURSOR_POLL_HZ:-$CURSOR_POLL_HZ}"
export REFROZEN_CURSOR_SMOOTHING="${REFROZEN_CURSOR_SMOOTHING:-$CURSOR_SMOOTHING}"
export REFROZEN_CTRL_DIR="${REFROZEN_CTRL_DIR:-$PORT_DIR/controllers}"
export REFROZEN_CTRL_PROFILE="${REFROZEN_CTRL_PROFILE:-$CTRL_PROFILE}"
export REFROZEN_CTRL_TOGGLE="${REFROZEN_CTRL_TOGGLE:-$CTRL_TOGGLE}"
export REFROZEN_CTRL_OVERLAY="${REFROZEN_CTRL_OVERLAY:-$CTRL_OVERLAY}"
export REFROZEN_CTRL_OVERLAY_DELAY_MS="${REFROZEN_CTRL_OVERLAY_DELAY_MS:-$CTRL_OVERLAY_DELAY_MS}"
export REFROZEN_CTRL_OVERLAY_BADGE_SIZE="${REFROZEN_CTRL_OVERLAY_BADGE_SIZE:-$CTRL_OVERLAY_BADGE_SIZE}"
export REFROZEN_CTRL_OVERLAY_BADGE_ALIGN="${REFROZEN_CTRL_OVERLAY_BADGE_ALIGN:-$CTRL_OVERLAY_BADGE_ALIGN}"
export REFROZEN_SELF_CAST_WINDOW_MS="${REFROZEN_SELF_CAST_WINDOW_MS:-$SELF_CAST_WINDOW_MS}"
export REFROZEN_AUTO_SNAP="${REFROZEN_AUTO_SNAP:-$AUTO_SNAP_MENU}"
export REFROZEN_AUTO_SNAP_DIALOG_TARGET="${REFROZEN_AUTO_SNAP_DIALOG_TARGET:-$AUTO_SNAP_DIALOG_TARGET}"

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
./refrozen --game "$GAME_VIEW" "$@"
RC=$?
exit $RC
