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

export LD_LIBRARY_PATH="$PORT_DIR:/usr/lib/aarch64-linux-gnu"
export LD_PRELOAD="$PORT_DIR/libmali_gbm_shim.so"
export SDL_VIDEODRIVER="KMSDRM"
export SDL_AUDIODRIVER="alsa"
export REFROZEN_GFX="gles"
export REFROZEN_GLES_TEX16="1"
export REFROZEN_RES_W="640"
export REFROZEN_RES_H="480"
export REFROZEN_RES_BPP="32"
export REFROZEN_GAMEPAD="1"
export REFROZEN_SWAP_AB="$SWAP_AB"

cd "$PORT_DIR"
exec ./refrozen --game "$GAME_VIEW"
