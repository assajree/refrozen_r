#!/bin/bash
# ==============================================================================
# Tool: Refrozen Config (reFrozen Settings & Key Mapping TUI for R36H / playOS)
# Standard: Native /dev/tty1 Console + gptokeyb (Zero fb0_mirror)
# UI Language: 100% Pure ASCII English (Console Font Invariant), Unix LF
# ==============================================================================

if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

REAL_SCRIPT="$(realpath "$0" 2>/dev/null || readlink -f "$0" 2>/dev/null || echo "$0")"
SCRIPT_NAME="$(basename "$REAL_SCRIPT")"

PORT_DIR="/roms/ports/refrozen"
CFG_FILE="$PORT_DIR/refrozen.cfg"
CTRL_DIR="$PORT_DIR/controllers"
REG_DIR="/home/ark/.local/share/refrozen"
REG_FILE="$REG_DIR/registry.txt"

mkdir -p "$CTRL_DIR" 2>/dev/null || true

IS_SSH=0
if [ -n "${SSH_TTY:-}" ] || [ -n "${SSH_CLIENT:-}" ] || [ -n "${SSH_CONNECTION:-}" ]; then
    IS_SSH=1
fi

GPTOKEYB_PID=""
GPTOKEYB_BIN=""
CHOICE_TMP="/tmp/refrozen_cfg_choice.$$"
DIALOGRC_TMP="/tmp/refrozen_cfg_dialogrc.$$"
GPTK_CONF="/tmp/refrozen_cfg_keys.gptk"

cleanup() {
    rm -f "$CHOICE_TMP" "$DIALOGRC_TMP" "$GPTK_CONF" 2>/dev/null || true
    if [ -n "$GPTOKEYB_PID" ]; then
        kill -9 "$GPTOKEYB_PID" 2>/dev/null || true
    fi
    pkill -9 -f "gptokeyb" 2>/dev/null || true
    killall -9 gptokeyb 2>/dev/null || true
    if [ "$IS_SSH" -eq 0 ]; then
        printf "\033c\e[?25h" > /dev/tty1 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM HUP

if [ "$IS_SSH" -eq 0 ]; then
    if [ -x "/opt/inttools/gptokeyb" ]; then
        GPTOKEYB_BIN="/opt/inttools/gptokeyb"
    elif [ -x "/usr/local/bin/gptokeyb" ]; then
        GPTOKEYB_BIN="/usr/local/bin/gptokeyb"
    elif command -v gptokeyb >/dev/null 2>&1; then
        GPTOKEYB_BIN="$(command -v gptokeyb)"
    fi

    if [ -n "$GPTOKEYB_BIN" ]; then
        chmod 666 /dev/uinput 2>/dev/null || true
        export SDL_GAMECONTROLLERCONFIG_FILE="/opt/inttools/gamecontrollerdb.txt"
        pkill -9 -f "gptokeyb" 2>/dev/null || true
        killall -9 gptokeyb 2>/dev/null || true
        sleep 0.1

        # Dynamic A/B resolution from playOS (playfe.cfg) swap_ab
        OK_BUTTON="b"
        BACK_BUTTON="a"
        PLAYFE_CFG="/home/ark/.config/playfe/playfe.cfg"
        if [ -f "$PLAYFE_CFG" ]; then
            SWAP_VAL=$(grep -i '^swap_ab=' "$PLAYFE_CFG" 2>/dev/null | cut -d'=' -f2 | tr -d ' "\r\n' | tr '[:upper:]' '[:lower:]')
            if [ "$SWAP_VAL" = "true" ] || [ "$SWAP_VAL" = "1" ] || [ "$SWAP_VAL" = "yes" ]; then
                OK_BUTTON="a"
                BACK_BUTTON="b"
            fi
        elif [ -f "/var/cache/Switch_AB" ] || grep -q '<bool name="InvertButtons" value="true"' /home/ark/.emulationstation/es_settings.cfg 2>/dev/null; then
            OK_BUTTON="b"
            BACK_BUTTON="a"
        fi

        cat > "$GPTK_CONF" << EOF
up = up
down = down
left = left
right = right
${OK_BUTTON} = enter
${BACK_BUTTON} = esc
select = tab
start = enter
EOF

        TARGET_NAME="$SCRIPT_NAME"
        case "$TARGET_NAME" in
            bash|sh|dash|"") TARGET_NAME="Refrozen_Config.sh" ;;
        esac
        "$GPTOKEYB_BIN" -1 "$TARGET_NAME" -c "$GPTK_CONF" >/dev/null 2>&1 &
        GPTOKEYB_PID=$!
        sleep 0.2
    fi

    setfont /usr/share/consolefonts/Lat7-TerminusBold20x10.psf.gz -C /dev/tty1 2>/dev/null || \
    setfont /usr/share/consolefonts/Lat7-Terminus16.psf.gz -C /dev/tty1 2>/dev/null || true
    printf "\033c\e[?25l" > /dev/tty1 2>/dev/null || true

    DIALOG_IN="/dev/tty1"
    DIALOG_OUT="/dev/tty1"
    export TERM=linux
else
    DIALOG_IN="/dev/stdin"
    DIALOG_OUT="/dev/stdout"
    if [ -z "${TERM:-}" ] || [ "${TERM:-}" = "unknown" ]; then
        export TERM=linux
    fi
fi

export ESCDELAY=10

if ! command -v dialog >/dev/null 2>&1; then
    echo "[!] ERROR: 'dialog' package is not installed." >&2
    if [ "$IS_SSH" -eq 0 ]; then
        printf "\n[!] ERROR: 'dialog' package is not installed.\n" > /dev/tty1 2>/dev/null || true
        sleep 4
    fi
    exit 1
fi

# ------------------------------------------------------------------------------
# Helpers: safe INI get/set (pure ASCII, LF)
# ------------------------------------------------------------------------------
cfg_get() {
    local file="$1" key="$2" def="$3" val
    if [ -r "$file" ]; then
        val=$(sed -nE "s/^[[:space:]]*${key}[[:space:]]*=[[:space:]]*(.*)[[:space:]]*\$/\1/p" "$file" | tail -n 1 | tr -d '\r')
        if [ -n "$val" ]; then
            printf '%s' "$val"
            return 0
        fi
    fi
    printf '%s' "$def"
}

cfg_set() {
    local file="$1" key="$2" val="$3" tmp
    tmp="${file}.tmp.$$"
    if [ ! -f "$file" ]; then
        printf '%s=%s\n' "$key" "$val" > "$file"
        return 0
    fi
    if grep -qE "^[[:space:]]*${key}[[:space:]]*=" "$file"; then
        awk -v k="$key" -v v="$val" '
            BEGIN { pat = "^[[:space:]]*" k "[[:space:]]*=" }
            $0 ~ pat { print k "=" v; next }
            { print }
        ' "$file" > "$tmp" && mv -f "$tmp" "$file"
    else
        cat "$file" > "$tmp"
        printf '\n%s=%s\n' "$key" "$val" >> "$tmp"
        mv -f "$tmp" "$file"
    fi
}

write_default_refrozen_cfg() {
    cat > "$CFG_FILE" << 'EOF'
# reFrozen configuration for R36H / playOS
fps_osd=1
fps_cap=20
cursor_speed=320
cursor_deadzone=0.18
cursor_poll_hz=60
cursor_smoothing=0.35
controller_profile=rts.cfg
controller_profile_toggle=none
controller_overlay=1
show_ui_overlay=1
hold_skill_hover=1
controller_overlay_delay_ms=300
controller_overlay_badge_size=11
controller_overlay_badge_align=auto
self_cast_window_ms=400
wc3_customkeys=off
auto_snap_menu=1
auto_snap_dialog_target=first
render_scale=1.0
graphics_preset=story_high
language=en
EOF
}

# ------------------------------------------------------------------------------
# Helpers: WC3 Video Graphics Presets (registry.txt + render_scale)
# ------------------------------------------------------------------------------
reg_video_get() {
    local key="$1"
    [ -r "$REG_FILE" ] || return 1
    awk -F'\t' -v k="$key" '
        BEGIN { in_v = 0; lk = tolower(k) }
        /^\[/ {
            s = tolower($0); gsub(/\r$/, "", s)
            in_v = (s == "[hkcu\\software\\blizzard entertainment\\warcraft iii\\video]")
            next
        }
        in_v && tolower($1) == lk {
            v = $3; gsub(/\r$/, "", v)
            print tolower(v)
            exit
        }
    ' "$REG_FILE"
}

detect_graphics_preset() {
    local scale md aq tq li pa sf us oc sig
    scale=$(cfg_get "$CFG_FILE" render_scale "1.0")
    if [ ! -r "$REG_FILE" ]; then
        printf 'Custom'
        return 0
    fi
    md=$(reg_video_get modeldetail)
    aq=$(reg_video_get animquality)
    tq=$(reg_video_get texquality)
    li=$(reg_video_get lights)
    pa=$(reg_video_get particles)
    sf=$(reg_video_get spellfilter)
    us=$(reg_video_get unitshadows)
    oc=$(reg_video_get occlusion)
    sig="${md}:${aq}:${tq}:${li}:${pa}:${sf}:${us}:${oc}"
    case "$sig" in
        "00000000:00000000:00000000:00000000:00000000:00000000:01000000:00000000")
            if [ "$scale" = "0.75" ]; then printf 'Performance'; else printf 'Custom'; fi
            ;;
        "01000000:01000000:02000000:01000000:01000000:01000000:00000000:01000000")
            if [ "$scale" = "1.0" ] || [ "$scale" = "1.00" ]; then printf 'Balanced'; else printf 'Custom'; fi
            ;;
        "02000000:02000000:02000000:02000000:01000000:01000000:01000000:01000000")
            if [ "$scale" = "1.0" ] || [ "$scale" = "1.00" ]; then printf 'Story High'; else printf 'Custom'; fi
            ;;
        "02000000:02000000:02000000:02000000:02000000:02000000:01000000:01000000")
            if [ "$scale" = "1.0" ] || [ "$scale" = "1.00" ]; then printf 'Max Quality'; else printf 'Custom'; fi
            ;;
        *)
            printf 'Custom'
            ;;
    esac
}

apply_graphics_preset() {
    local preset="$1" scale md aq tq li pa sf us oc tmp
    case "$preset" in
        performance)
            scale="0.75"
            md="00000000"; aq="00000000"; tq="00000000"; li="00000000"
            pa="00000000"; sf="00000000"; us="01000000"; oc="00000000"
            ;;
        balanced)
            scale="1.0"
            md="01000000"; aq="01000000"; tq="02000000"; li="01000000"
            pa="01000000"; sf="01000000"; us="00000000"; oc="01000000"
            ;;
        story_high)
            scale="1.0"
            md="02000000"; aq="02000000"; tq="02000000"; li="02000000"
            pa="01000000"; sf="01000000"; us="01000000"; oc="01000000"
            ;;
        max)
            scale="1.0"
            md="02000000"; aq="02000000"; tq="02000000"; li="02000000"
            pa="02000000"; sf="02000000"; us="01000000"; oc="01000000"
            ;;
        *)
            return 1
            ;;
    esac

    cfg_set "$CFG_FILE" render_scale "$scale"
    cfg_set "$CFG_FILE" graphics_preset "$preset"

    mkdir -p "$REG_DIR" 2>/dev/null || true
    tmp="${REG_FILE}.tmp.$$"
    if [ ! -f "$REG_FILE" ]; then
        cat > "$tmp" << EOF
[hkcu\software\blizzard entertainment\warcraft iii\video]
animquality	4	${aq}
lights	4	${li}
modeldetail	4	${md}
occlusion	4	${oc}
particles	4	${pa}
spellfilter	4	${sf}
texquality	4	${tq}
unitshadows	4	${us}
EOF
        mv -f "$tmp" "$REG_FILE"
    else
        awk -F'\t' -v OFS='\t' \
            -v md="$md" -v aq="$aq" -v tq="$tq" -v li="$li" \
            -v pa="$pa" -v sf="$sf" -v us="$us" -v oc="$oc" '
            BEGIN {
                vals["modeldetail"] = md; vals["animquality"] = aq
                vals["texquality"]  = tq; vals["lights"]      = li
                vals["particles"]   = pa; vals["spellfilter"] = sf
                vals["unitshadows"] = us; vals["occlusion"]   = oc
                in_v = 0; has_v = 0
            }
            function flush_missing() {
                for (k in vals) {
                    if (!(k in seen)) print k, "4", vals[k]
                }
            }
            /^\[/ {
                if (in_v) { flush_missing(); in_v = 0 }
                s = tolower($0); gsub(/\r$/, "", s)
                if (s == "[hkcu\\software\\blizzard entertainment\\warcraft iii\\video]") {
                    in_v = 1; has_v = 1
                }
                print $0
                next
            }
            in_v && NF >= 3 {
                lk = tolower($1)
                if (lk in vals) {
                    seen[lk] = 1
                    print $1, $2, vals[lk]
                    next
                }
            }
            { print $0 }
            END {
                if (in_v) {
                    flush_missing()
                } else if (!has_v) {
                    print "[hkcu\\software\\blizzard entertainment\\warcraft iii\\video]"
                    flush_missing()
                }
            }
        ' "$REG_FILE" > "$tmp" && mv -f "$tmp" "$REG_FILE"
    fi
    if id ark >/dev/null 2>&1; then
        chown -R ark:ark "$REG_DIR" 2>/dev/null || true
    fi
    sync
}

# ------------------------------------------------------------------------------
# Helpers: WC3 CustomKeys.txt Presets (Off / QWER / Full Grid 4x3)
# ------------------------------------------------------------------------------
apply_wc3_customkeys() {
    local mode="$1" src="" ck_val="00000000" tmp
    case "$mode" in
        off)
            rm -f "$PORT_DIR/CustomKeys.txt"
            ck_val="00000000"
            ;;
        qwer)
            src="$PORT_DIR/customkeys/qwer.txt"
            ck_val="01000000"
            ;;
        grid)
            src="$PORT_DIR/customkeys/grid.txt"
            ck_val="01000000"
            ;;
        *)
            return 1
            ;;
    esac

    if [ -n "$src" ]; then
        if [ ! -f "$src" ]; then
            dlg_msg "Missing Preset" "Preset file not found: $src"
            return 1
        fi
        cp -f "$src" "$PORT_DIR/CustomKeys.txt"
    fi

    cfg_set "$CFG_FILE" wc3_customkeys "$mode"

    mkdir -p "$REG_DIR" 2>/dev/null || true
    tmp="${REG_FILE}.tmp.$$"
    if [ ! -f "$REG_FILE" ]; then
        cat > "$tmp" << EOF
[hkcu\software\blizzard entertainment\warcraft iii\gameplay]
customkeys	4	${ck_val}
EOF
        mv -f "$tmp" "$REG_FILE"
    else
        awk -F'\t' -v OFS='\t' -v ckv="$ck_val" '
            BEGIN { in_g = 0; has_g = 0; seen = 0 }
            /^\[/ {
                if (in_g && !seen) { print "customkeys", "4", ckv; seen = 1 }
                in_g = 0
                s = tolower($0); gsub(/\r$/, "", s)
                if (s == "[hkcu\\software\\blizzard entertainment\\warcraft iii\\gameplay]") {
                    in_g = 1; has_g = 1
                }
                print $0
                next
            }
            in_g && NF >= 3 && tolower($1) == "customkeys" {
                seen = 1
                print $1, $2, ckv
                next
            }
            { print $0 }
            END {
                if (in_g && !seen) {
                    print "customkeys", "4", ckv
                } else if (!has_g) {
                    print "[hkcu\\software\\blizzard entertainment\\warcraft iii\\gameplay]"
                    print "customkeys", "4", ckv
                }
            }
        ' "$REG_FILE" > "$tmp" && mv -f "$tmp" "$REG_FILE"
    fi
    if id ark >/dev/null 2>&1; then
        chown -R ark:ark "$REG_DIR" 2>/dev/null || true
    fi
    sync
    return 0
}

write_default_rts_cfg() {
    cat > "$CTRL_DIR/rts.cfg" << 'EOF'
# reFrozen Controller Profile: RTS (Default)
name=RTS (Default)
description=Warcraft III RTS controls with left stick cursor, right stick pan, 3-row skills, items & Base Overlay
author=reFrozen R36H
left_stick_mode=cursor
right_stick_mode=pan
dpad_mode=items
camera_follow=0
auto_aim=1
move_radius=110
move_interval_ms=140
move_world_dist=250
bind_b=auto
bind_a=auto
bind_x=key:A
bind_y=key:S
bind_l1=none
bind_r1=none
bind_l2=hero_portrait
bind_r2=box_select_all
bind_l3=toggle_rts_moba
bind_r3=base_overlay
bind_select=none
bind_start=key:F10
bind_l1_dpad_up=item:1
bind_l1_dpad_left=item:3
bind_l1_dpad_right=item:3
bind_l1_dpad_down=item:5
bind_l1_x=item:2
bind_l1_y=item:4
bind_l1_a=item:4
bind_l1_b=item:6
bind_r1_dpad_left=cmd:0,1
bind_r1_dpad_up=cmd:1,1
bind_r1_dpad_down=cmd:2,1
bind_r1_dpad_right=cmd:3,1
bind_r1_y=cmd:0,0
bind_r1_x=cmd:1,0
bind_r1_b=cmd:2,0
bind_r1_a=cmd:3,0
bind_sel_x=key:Space
bind_sel_y=auto
bind_sel_back=box_select_all
bind_sel_b=toggle_hud_overlay
bind_sel_l2=key:Tab
bind_sel_r2=key:F8
bind_sel_dpad_up=group:1
bind_sel_dpad_down=group:2
bind_sel_dpad_left=key:Shift+Tab
bind_sel_dpad_right=key:Tab
bind_dpad_left=cmd:0,2
bind_dpad_up=cmd:1,2
bind_dpad_down=cmd:2,2
bind_dpad_right=cmd:3,2
EOF
}

write_default_moba_cfg() {
    cat > "$CTRL_DIR/moba.cfg" << 'EOF'
# reFrozen Controller Profile: MOBA (DotA / Custom Maps)
name=MOBA (DotA / Custom)
description=Direct Left-Stick Hero Move + Smooth Follow Camera, Dual Right-Stick Pan/Aim, Combat Face Buttons & RTS-Parity Skills/Items
author=reFrozen R36H
left_stick_mode=move_order
right_stick_mode=pan_aim
dpad_mode=items
camera_follow=1
move_stop_on_release=1
camera_follow_smooth=12.0
auto_aim=1
move_radius=110
move_interval_ms=110
move_world_dist=280
bind_b=smart_attack_creep
bind_a=stop
bind_x=smart_attack
bind_y=smart_attack_tower
bind_l1=none
bind_r1=none
bind_l2=hero_portrait
bind_r2=smart_deny
bind_l3=toggle_rts_moba
bind_r3=base_overlay
bind_select=none
bind_start=key:F10
bind_l1_dpad_up=item:1
bind_l1_dpad_left=item:3
bind_l1_dpad_right=item:3
bind_l1_dpad_down=item:5
bind_l1_x=item:2
bind_l1_y=item:4
bind_l1_a=item:4
bind_l1_b=item:6
bind_r1_dpad_left=cmd:0,1
bind_r1_dpad_up=cmd:1,1
bind_r1_dpad_down=cmd:2,1
bind_r1_dpad_right=cmd:3,1
bind_r1_y=cmd:0,0
bind_r1_x=cmd:1,0
bind_r1_b=cmd:2,0
bind_r1_a=cmd:3,0
bind_sel_x=key:Space
bind_sel_y=auto
bind_sel_back=box_select_all
bind_sel_b=toggle_hud_overlay
bind_sel_l2=key:Tab
bind_sel_r2=key:F8
bind_sel_dpad_up=group:1
bind_sel_dpad_down=group:2
bind_sel_dpad_left=key:Shift+Tab
bind_sel_dpad_right=key:Tab
bind_dpad_left=cmd:0,2
bind_dpad_up=cmd:1,2
bind_dpad_down=cmd:2,2
bind_dpad_right=cmd:3,2
EOF
}

[ -f "$CFG_FILE" ] || write_default_refrozen_cfg
[ -f "$CTRL_DIR/rts.cfg" ] || write_default_rts_cfg
[ -f "$CTRL_DIR/moba.cfg" ] || write_default_moba_cfg

dlg_menu_sub() {
    local title="$1" prompt="$2" default_item="$3" rc sel
    shift 3
    dialog --clear \
        --title "$title" \
        --no-tags \
        --ok-label "OK" --cancel-label "Exit" \
        --default-item "$default_item" \
        --menu "$prompt" 18 60 10 "$@" "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    rc=$?
    sel=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '\r\n')
    if [ "$rc" -eq 1 ]; then
        exit 0
    elif [ "$rc" -ne 0 ] || [ "$sel" = "__BACK__" ] || [ -z "$sel" ]; then
        return 1
    fi
    return 0
}

dlg_msg() {
    dialog --clear \
        --title "$1" --ok-label "OK" --msgbox "$2" 8 52 \
        < "$DIALOG_IN" > "$DIALOG_OUT"
}

active_profile_path() {
    local p
    p=$(cfg_get "$CFG_FILE" "controller_profile" "rts.cfg")
    printf '%s/%s' "$CTRL_DIR" "$p"
}

# ------------------------------------------------------------------------------
# Sub-menu: Select Action for a button key (Categorized for 640x480 readability)
# ------------------------------------------------------------------------------
pick_action_from_list() {
    local pfile="$1" key="$2" title="$3" cur="$4" rc sel
    shift 4
    dialog --clear \
        --title "$title" \
        --no-tags \
        --ok-label "OK" --cancel-label "Exit" \
        --default-item "$cur" \
        --menu "Current: $cur" 20 60 12 "$@" "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    rc=$?
    sel=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '\r\n')
    if [ "$rc" -eq 1 ]; then
        exit 0
    elif [ "$rc" -eq 0 ] && [ "$sel" != "__BACK__" ] && [ -n "$sel" ]; then
        cfg_set "$pfile" "$key" "$sel"
        return 0
    else
        return 1
    fi
}

pick_action_for_key() {
    local pfile="$1" key="$2" label="$3" cur cat_def="skills_norm" rc cat
    cur=$(cfg_get "$pfile" "$key" "none")
    case "$cur" in
        skill:*)  cat_def="skills_norm" ;;
        qskill:*) cat_def="skills_quick" ;;
        cmd:*)    cat_def="cmd_norm" ;;
        qcmd:*)   cat_def="cmd_quick" ;;
        item:*)   cat_def="items_norm" ;;
        qitem:*)  cat_def="items_quick" ;;
        auto)     cat_def="auto" ;;
        none)     cat_def="none" ;;
        *)        cat_def="mouse_keys" ;;
    esac

    while true; do
        dialog --clear \
            --title "Bind: $label" \
            --no-tags \
            --ok-label "OK" --cancel-label "Exit" \
            --default-item "$cat_def" \
            --menu "Current: $cur" 20 60 11 \
            "skills_norm"  "Auto-Click Skills 1-6 (Normal Cast)" \
            "skills_quick" "Auto-Click Skills 1-6 (Quick Cast)" \
            "items_norm"   "Auto-Click Items 1-6 (Normal Cast)" \
            "items_quick"  "Auto-Click Items 1-6 (Quick Cast)" \
            "cmd_norm"     "Auto-Click Command Card 4x3 (Normal)" \
            "cmd_quick"    "Auto-Click Command Card 4x3 (Quick)" \
            "mouse_keys"   "Mouse, Special & Keyboard Keys" \
            "auto"         "Set: Default Click (follows swap_ab)" \
            "none"         "Set: Unbound (none)" \
            "__BACK__"     "Back" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
        rc=$?
        cat=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '\r\n')
        if [ "$rc" -eq 1 ]; then exit 0; fi
        if [ "$rc" -ne 0 ] || [ "$cat" = "__BACK__" ] || [ -z "$cat" ]; then return 0; fi
        cat_def="$cat"
        case "$cat" in
            auto|none)
                cfg_set "$pfile" "$key" "$cat"
                return 0
                ;;
            skills_norm)
                pick_action_from_list "$pfile" "$key" "Skills Normal: $label" "$cur" \
                    "skill:1" "Skill 1 (Row 2, Col 0 - Q pos)" \
                    "skill:2" "Skill 2 (Row 2, Col 1 - W pos)" \
                    "skill:3" "Skill 3 (Row 2, Col 2 - E pos)" \
                    "skill:4" "Skill 4 / Ult (Row 2, Col 3 - R pos)" \
                    "skill:5" "Skill 5 (Row 1, Col 1 - D pos)" \
                    "skill:6" "Skill 6 (Row 1, Col 2 - F pos)" && return 0
                ;;
            skills_quick)
                pick_action_from_list "$pfile" "$key" "Skills Quick: $label" "$cur" \
                    "qskill:1" "Quick Skill 1 (Row 2, Col 0 - Q pos)" \
                    "qskill:2" "Quick Skill 2 (Row 2, Col 1 - W pos)" \
                    "qskill:3" "Quick Skill 3 (Row 2, Col 2 - E pos)" \
                    "qskill:4" "Quick Skill 4 / Ult (Row 2, Col 3 - R pos)" \
                    "qskill:5" "Quick Skill 5 (Row 1, Col 1 - D pos)" \
                    "qskill:6" "Quick Skill 6 (Row 1, Col 2 - F pos)" && return 0
                ;;
            items_norm)
                pick_action_from_list "$pfile" "$key" "Items Normal: $label" "$cur" \
                    "item:1" "Item 1 (Top-Left / KP7)" \
                    "item:2" "Item 2 (Top-Right / KP8)" \
                    "item:3" "Item 3 (Mid-Left / KP4)" \
                    "item:4" "Item 4 (Mid-Right / KP5)" \
                    "item:5" "Item 5 (Bot-Left / KP1)" \
                    "item:6" "Item 6 (Bot-Right / KP2)" && return 0
                ;;
            items_quick)
                pick_action_from_list "$pfile" "$key" "Items Quick: $label" "$cur" \
                    "qitem:1" "Quick Item 1 (Top-Left / KP7)" \
                    "qitem:2" "Quick Item 2 (Top-Right / KP8)" \
                    "qitem:3" "Quick Item 3 (Mid-Left / KP4)" \
                    "qitem:4" "Quick Item 4 (Mid-Right / KP5)" \
                    "qitem:5" "Quick Item 5 (Bot-Left / KP1)" \
                    "qitem:6" "Quick Item 6 (Bot-Right / KP2)" && return 0
                ;;
            cmd_norm)
                pick_action_from_list "$pfile" "$key" "Cmd Card Normal: $label" "$cur" \
                    "cmd:0,0" "Row 0, Col 0 (Move)" \
                    "cmd:1,0" "Row 0, Col 1 (Stop)" \
                    "cmd:2,0" "Row 0, Col 2 (Hold)" \
                    "cmd:3,0" "Row 0, Col 3 (Attack)" \
                    "cmd:0,1" "Row 1, Col 0 (Patrol)" \
                    "cmd:1,1" "Row 1, Col 1 (Skill 5 / D)" \
                    "cmd:2,1" "Row 1, Col 2 (Skill 6 / F)" \
                    "cmd:3,1" "Row 1, Col 3 (Hero Skills)" \
                    "cmd:0,2" "Row 2, Col 0 (Skill 1 / Q)" \
                    "cmd:1,2" "Row 2, Col 1 (Skill 2 / W)" \
                    "cmd:2,2" "Row 2, Col 2 (Skill 3 / E)" \
                    "cmd:3,2" "Row 2, Col 3 (Skill 4 / R)" && return 0
                ;;
            cmd_quick)
                pick_action_from_list "$pfile" "$key" "Cmd Card Quick: $label" "$cur" \
                    "qcmd:0,0" "Quick Row 0, Col 0 (Move)" \
                    "qcmd:1,0" "Quick Row 0, Col 1 (Stop)" \
                    "qcmd:2,0" "Quick Row 0, Col 2 (Hold)" \
                    "qcmd:3,0" "Quick Row 0, Col 3 (Attack)" \
                    "qcmd:0,1" "Quick Row 1, Col 0 (Patrol)" \
                    "qcmd:1,1" "Quick Row 1, Col 1 (Skill 5 / D)" \
                    "qcmd:2,1" "Quick Row 1, Col 2 (Skill 6 / F)" \
                    "qcmd:3,1" "Quick Row 1, Col 3 (Hero Skills)" \
                    "qcmd:0,2" "Quick Row 2, Col 0 (Skill 1 / Q)" \
                    "qcmd:1,2" "Quick Row 2, Col 1 (Skill 2 / W)" \
                    "qcmd:2,2" "Quick Row 2, Col 2 (Skill 3 / E)" \
                    "qcmd:3,2" "Quick Row 2, Col 3 (Skill 4 / R)" && return 0
                ;;
            mouse_keys)
                pick_action_from_list "$pfile" "$key" "Mouse & Keys: $label" "$cur" \
                    "smart_attack_creep" "MOBA Smart Attack: Creep (Last-Hit)" \
                    "smart_attack" "MOBA Smart Attack: Hero First" \
                    "smart_attack_tower" "MOBA Smart Attack: Tower Only" \
                    "smart_deny" "MOBA Smart Deny (Ally <50%/25%/10%)" \
                    "stop" "MOBA Native Stop (0xD0004)" \
                    "toggle_camera_follow" "MOBA Toggle Follow Camera" \
                    "toggle_rts_moba" "Toggle RTS/MOBA (Hold: Base Map)" \
                    "box_select_all" "Select All Visible Units" \
                    "center_cursor" "Center Cursor (Playfield)" \
                    "base_overlay" "Show Base Key Mapping Overlay" \
                    "toggle_hud_overlay" "Toggle HUD Key Overlay" \
                    "hero_portrait" "Click Hero Portrait (Select/Self-Cast)" \
                    "lclick" "Mouse Left Click" \
                    "rclick" "Mouse Right Click" \
                    "key:A" "Key A (Attack-Move)" \
                    "key:S" "Key S (Stop)" \
                    "key:H" "Key H (Hold Position)" \
                    "key:M" "Key M (Move)" \
                    "key:P" "Key P (Patrol)" \
                    "key:Q" "Key Q (Skill 1)" \
                    "key:W" "Key W (Skill 2)" \
                    "key:E" "Key E (Skill 3)" \
                    "key:R" "Key R (Skill 4 / Ult)" \
                    "key:D" "Key D (Skill 5)" \
                    "key:F" "Key F (Skill 6)" \
                    "key:F1" "Key F1 (Select Hero)" \
                    "key:F2" "Key F2 (Select Hero 2)" \
                    "key:F8" "Key F8 (Idle Worker)" \
                    "key:F10" "Key F10 (Pause Menu)" \
                    "key:Space" "Key Space (Last Event/Hero)" \
                    "group:1" "Smart Group 1 (Tap Sel / Hold Save)" \
                    "group:2" "Smart Group 2 (Tap Sel / Hold Save)" \
                    "group:3" "Smart Group 3 (Tap Sel / Hold Save)" \
                    "group:4" "Smart Group 4 (Tap Sel / Hold Save)" \
                    "key:Ctrl+1" "Key Ctrl+1 (Assign Group 1)" \
                    "key:Ctrl+2" "Key Ctrl+2 (Assign Group 2)" \
                    "key:Shift+Tab" "Key Shift+Tab (Prev Subgroup)" \
                    "key:Tab" "Key Tab (Next Subgroup)" \
                    "key:Return" "Key Return / Enter" \
                    "key:Escape" "Key Escape / Cancel" \
                    "key:Left Shift" "Key Left Shift" \
                    "key:Left Ctrl" "Key Left Ctrl" \
                    "key:1" "Key 1 (Group 1)" \
                    "key:2" "Key 2 (Group 2)" \
                    "key:3" "Key 3 (Group 3)" \
                    "key:4" "Key 4 (Group 4)" \
                    "key:Keypad 7" "Key Keypad 7 (Item 1)" \
                    "key:Keypad 8" "Key Keypad 8 (Item 2)" \
                    "key:Keypad 4" "Key Keypad 4 (Item 3)" \
                    "key:Keypad 5" "Key Keypad 5 (Item 4)" \
                    "key:Keypad 1" "Key Keypad 1 (Item 5)" \
                    "key:Keypad 2" "Key Keypad 2 (Item 6)" && return 0
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# ------------------------------------------------------------------------------
# Sub-menu: Key Mapping Editor (Organized by Layer)
# ------------------------------------------------------------------------------
layer_bind_key() {
    # Prefer legacy _confirm/_back key if already present in file so edits stay in place.
    local pfile="$1" prefix="$2" suffix="$3"
    if [ "$suffix" = "b" ] && grep -qE "^[[:space:]]*${prefix}_confirm[[:space:]]*=" "$pfile" 2>/dev/null; then
        echo "${prefix}_confirm"
    elif [ "$suffix" = "a" ] && grep -qE "^[[:space:]]*${prefix}_back[[:space:]]*=" "$pfile" 2>/dev/null; then
        echo "${prefix}_back"
    else
        echo "${prefix}_${suffix}"
    fi
}

menu_keymap_sticks() {
    local pfile="$1" pname last="left_stick_mode" rc sel cur
    pname=$(basename "$pfile")
    while true; do
        dlg_menu_sub "Sticks & Modes: $pname" "Configure sticks, D-Pad mode, and camera follow:" "$last" \
            "left_stick_mode" "Left Stick: $(cfg_get "$pfile" left_stick_mode cursor)" \
            "right_stick_mode" "Right Stick: $(cfg_get "$pfile" right_stick_mode pan)" \
            "dpad_mode" "D-Pad (in-game): $(cfg_get "$pfile" dpad_mode pan)" \
            "camera_follow" "Camera Follow (Smooth): $(cfg_get "$pfile" camera_follow 0)" \
            "move_stop_on_release" "Stop on Stick Release: $(cfg_get "$pfile" move_stop_on_release 1)" \
            "auto_aim" "Smart Auto-Aim & D-Pad Target: $(cfg_get "$pfile" auto_aim 0)"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        last="$sel"
        case "$sel" in
            left_stick_mode)
                cur=$(cfg_get "$pfile" left_stick_mode cursor)
                dlg_menu_sub "Left Stick Mode" "Gameplay mode (menus always use cursor):" "$cur" \
                    "cursor" "Virtual Cursor (60Hz smoothing)" \
                    "move_order" "Hero Move (Direct Engine Order)" \
                    "move_click" "Hero Move (Legacy Virtual Right-Click)"
                [ $? -eq 0 ] && cfg_set "$pfile" left_stick_mode "$(cat "$CHOICE_TMP")"
                ;;
            right_stick_mode)
                cur=$(cfg_get "$pfile" right_stick_mode pan)
                dlg_menu_sub "Right Stick Mode" "Gameplay mode:" "$cur" \
                    "pan" "Camera Pan (Arrow keys)" \
                    "pan_aim" "Dual: RTS-Speed Pan / Skill Aim Cursor" \
                    "cursor" "Virtual Cursor"
                [ $? -eq 0 ] && cfg_set "$pfile" right_stick_mode "$(cat "$CHOICE_TMP")"
                ;;
            dpad_mode)
                cur=$(cfg_get "$pfile" dpad_mode pan)
                dlg_menu_sub "D-Pad Mode" "Gameplay mode (menus always snap):" "$cur" \
                    "pan" "Camera Pan (Arrow keys)" \
                    "cursor" "Fine Cursor Step" \
                    "items" "Item/Custom Bindings"
                [ $? -eq 0 ] && cfg_set "$pfile" dpad_mode "$(cat "$CHOICE_TMP")"
                ;;
            camera_follow)
                cur=$(cfg_get "$pfile" camera_follow 0)
                if [ "$cur" = "1" ]; then cfg_set "$pfile" camera_follow "0"; else cfg_set "$pfile" camera_follow "1"; fi
                ;;
            move_stop_on_release)
                cur=$(cfg_get "$pfile" move_stop_on_release 1)
                if [ "$cur" = "1" ]; then cfg_set "$pfile" move_stop_on_release "0"; else cfg_set "$pfile" move_stop_on_release "1"; fi
                ;;
            auto_aim)
                cur=$(cfg_get "$pfile" auto_aim 0)
                if [ "$cur" = "1" ]; then cfg_set "$pfile" auto_aim "0"; else cfg_set "$pfile" auto_aim "1"; fi
                ;;
        esac
    done
}

menu_keymap_base() {
    local pfile="$1" pname last="bind_x" rc sel
    pname=$(basename "$pfile")
    while true; do
        dlg_menu_sub "Base Buttons: $pname" "Direct button actions (no modifier held):" "$last" \
            "bind_b" "B (gameplay) = $(cfg_get "$pfile" bind_b auto)" \
            "bind_a" "A (gameplay) = $(cfg_get "$pfile" bind_a auto)" \
            "bind_x" "X = $(cfg_get "$pfile" bind_x none)" \
            "bind_y" "Y = $(cfg_get "$pfile" bind_y none)" \
            "bind_l1" "L1 = $(cfg_get "$pfile" bind_l1 none)" \
            "bind_r1" "R1 = $(cfg_get "$pfile" bind_r1 none)" \
            "bind_l2" "L2 = $(cfg_get "$pfile" bind_l2 none)" \
            "bind_r2" "R2 = $(cfg_get "$pfile" bind_r2 none)" \
            "bind_l3" "L3 = $(cfg_get "$pfile" bind_l3 none)" \
            "bind_r3" "R3 = $(cfg_get "$pfile" bind_r3 none)" \
            "bind_select" "Select (tap) = $(cfg_get "$pfile" bind_select none)" \
            "bind_start" "Start (tap) = $(cfg_get "$pfile" bind_start key:F10)" \
            "bind_dpad_up" "D-Pad Up (items) = $(cfg_get "$pfile" bind_dpad_up none)" \
            "bind_dpad_down" "D-Pad Down (items) = $(cfg_get "$pfile" bind_dpad_down none)" \
            "bind_dpad_left" "D-Pad Left (items) = $(cfg_get "$pfile" bind_dpad_left none)" \
            "bind_dpad_right" "D-Pad Right (items) = $(cfg_get "$pfile" bind_dpad_right none)"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        last="$sel"
        pick_action_for_key "$pfile" "$sel" "$sel"
    done
}

menu_keymap_layer() {
    local pfile="$1" prefix="$2" title="$3" self_btn="$4"
    local pname last="x" rc sel key kb ka items
    pname=$(basename "$pfile")
    while true; do
        kb=$(layer_bind_key "$pfile" "$prefix" "b")
        ka=$(layer_bind_key "$pfile" "$prefix" "a")
        items=(
            "x" "X = $(cfg_get "$pfile" "${prefix}_x" none)"
            "y" "Y = $(cfg_get "$pfile" "${prefix}_y" none)"
            "b" "B = $(cfg_get "$pfile" "$kb" none)"
            "a" "A = $(cfg_get "$pfile" "$ka" none)"
            "dpad_up" "D-Pad Up = $(cfg_get "$pfile" "${prefix}_dpad_up" none)"
            "dpad_down" "D-Pad Down = $(cfg_get "$pfile" "${prefix}_dpad_down" none)"
            "dpad_left" "D-Pad Left = $(cfg_get "$pfile" "${prefix}_dpad_left" none)"
            "dpad_right" "D-Pad Right = $(cfg_get "$pfile" "${prefix}_dpad_right" none)"
            "lstick_up" "L-Stick Up = $(cfg_get "$pfile" "${prefix}_lstick_up" none)"
            "lstick_down" "L-Stick Down = $(cfg_get "$pfile" "${prefix}_lstick_down" none)"
            "lstick_left" "L-Stick Left = $(cfg_get "$pfile" "${prefix}_lstick_left" none)"
            "lstick_right" "L-Stick Right = $(cfg_get "$pfile" "${prefix}_lstick_right" none)"
            "rstick_up" "R-Stick Up = $(cfg_get "$pfile" "${prefix}_rstick_up" none)"
            "rstick_down" "R-Stick Down = $(cfg_get "$pfile" "${prefix}_rstick_down" none)"
            "rstick_left" "R-Stick Left = $(cfg_get "$pfile" "${prefix}_rstick_left" none)"
            "rstick_right" "R-Stick Right = $(cfg_get "$pfile" "${prefix}_rstick_right" none)"
        )
        [ "$self_btn" != "l1" ] && items+=("l1" "L1 = $(cfg_get "$pfile" "${prefix}_l1" none)")
        if [ "$self_btn" != "r1" ] && [ "$self_btn" != "sel" ]; then
            items+=("r1" "R1 = $(cfg_get "$pfile" "${prefix}_r1" none)")
        fi
        [ "$self_btn" != "l2" ] && items+=("l2" "L2 = $(cfg_get "$pfile" "${prefix}_l2" none)")
        [ "$self_btn" != "r2" ] && items+=("r2" "R2 = $(cfg_get "$pfile" "${prefix}_r2" none)")
        if [ "$self_btn" != "sel" ]; then
            items+=("l3" "L3 = $(cfg_get "$pfile" "${prefix}_l3" none)")
            items+=("r3" "R3 = $(cfg_get "$pfile" "${prefix}_r3" none)")
        else
            items+=("l3" "L3 = $(cfg_get "$pfile" "${prefix}_l3" none)")
        fi

        dlg_menu_sub "$title: $pname" "Hold modifier + button/stick (saved immediately):" "$last" "${items[@]}"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        last="$sel"
        key=$(layer_bind_key "$pfile" "$prefix" "$sel")
        pick_action_for_key "$pfile" "$key" "$title + $sel"
    done
}

menu_keymap() {
    local pfile pname last="base" rc sel
    pfile=$(active_profile_path)
    if [ ! -f "$pfile" ]; then
        dlg_msg "Profile Missing" "File not found: $pfile"
        return
    fi
    while true; do
        pname=$(basename "$pfile")
        dlg_menu_sub "Key Mapping: $pname" "Choose layer to edit (hold modifier in-game to view overlay):" "$last" \
            "sticks" "Sticks, D-Pad Mode & Camera Follow" \
            "base" "Base Buttons (no modifier)" \
            "l1" "L1 Modifier Layer (L1 + ...)" \
            "r1" "R1 Modifier Layer (R1 + ...)" \
            "l2" "L2 Modifier Layer (L2 + ...)" \
            "r2" "R2 Modifier Layer (R2 + ...)" \
            "sel" "Select Modifier Layer (Select + ...)"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        last="$sel"
        case "$sel" in
            sticks) menu_keymap_sticks "$pfile" ;;
            base)   menu_keymap_base "$pfile" ;;
            l1)     menu_keymap_layer "$pfile" "bind_l1" "L1 Layer" "l1" ;;
            r1)     menu_keymap_layer "$pfile" "bind_r1" "R1 Layer" "r1" ;;
            l2)     menu_keymap_layer "$pfile" "bind_l2" "L2 Layer" "l2" ;;
            r2)     menu_keymap_layer "$pfile" "bind_r2" "R2 Layer" "r2" ;;
            sel)    menu_keymap_layer "$pfile" "bind_sel" "Select Layer" "sel" ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# Sub-menu: Controller Profile Manager
# ------------------------------------------------------------------------------
menu_profiles() {
    local last="select" rc sel cur f base name items n
    while true; do
        cur=$(cfg_get "$CFG_FILE" controller_profile "rts.cfg")
        dlg_menu_sub "Controller Profiles" "Active: $cur" "$last" \
            "select" "Select Active Profile ($cur)" \
            "overlay" "Controller Overlay (Hold): $(cfg_get "$CFG_FILE" controller_overlay 1)" \
            "show_ui_overlay" "Show UI Overlay (HUD Badges): $(cfg_get "$CFG_FILE" show_ui_overlay 1)" \
            "hold_skill_hover" "Hold Skill/Item to Hover Tooltip: $(cfg_get "$CFG_FILE" hold_skill_hover 1)" \
            "overlay_delay" "Overlay Hold Delay: $(cfg_get "$CFG_FILE" controller_overlay_delay_ms 300)ms" \
            "overlay_badge_size" "HUD Badge Size: $(cfg_get "$CFG_FILE" controller_overlay_badge_size 11)px" \
            "overlay_badge_align" "HUD Badge Align: $(cfg_get "$CFG_FILE" controller_overlay_badge_align auto)" \
            "self_cast" "Double-Tap Self-Cast Window: $(cfg_get "$CFG_FILE" self_cast_window_ms 400)ms" \
            "duplicate" "Duplicate Active Profile" \
            "reset_rts" "Reset rts.cfg to Default" \
            "reset_moba" "Reset moba.cfg to Default"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        last="$sel"
        case "$sel" in
            select)
                items=()
                for f in "$CTRL_DIR"/*.cfg; do
                    [ -f "$f" ] || continue
                    base=$(basename "$f")
                    name=$(cfg_get "$f" name "$base")
                    items+=("$base" "$name")
                done
                if [ "${#items[@]}" -eq 0 ]; then
                    dlg_msg "No Profiles" "No .cfg files found in $CTRL_DIR"
                else
                    dlg_menu_sub "Select Profile" "Choose controller profile:" "$cur" "${items[@]}"
                    if [ $? -eq 0 ]; then
                        cfg_set "$CFG_FILE" controller_profile "$(cat "$CHOICE_TMP")"
                    fi
                fi
                ;;
            overlay)
                local ov
                ov=$(cfg_get "$CFG_FILE" controller_overlay 1)
                if [ "$ov" = "1" ]; then
                    cfg_set "$CFG_FILE" controller_overlay "0"
                else
                    cfg_set "$CFG_FILE" controller_overlay "1"
                fi
                ;;
            show_ui_overlay)
                local uiov
                uiov=$(cfg_get "$CFG_FILE" show_ui_overlay 1)
                if [ "$uiov" = "1" ]; then
                    cfg_set "$CFG_FILE" show_ui_overlay "0"
                else
                    cfg_set "$CFG_FILE" show_ui_overlay "1"
                fi
                ;;
            hold_skill_hover)
                local hsh
                hsh=$(cfg_get "$CFG_FILE" hold_skill_hover 1)
                if [ "$hsh" = "1" ]; then
                    cfg_set "$CFG_FILE" hold_skill_hover "0"
                else
                    cfg_set "$CFG_FILE" hold_skill_hover "1"
                fi
                ;;
            overlay_delay)
                local od
                od=$(cfg_get "$CFG_FILE" controller_overlay_delay_ms 300)
                dlg_menu_sub "Overlay Hold Delay" "Hold duration before controller diagram appears:" "$od" \
                    "100" "100 ms (Instant)" \
                    "200" "200 ms (Fast)" \
                    "300" "300 ms (Default)" \
                    "500" "500 ms (Medium)" \
                    "750" "750 ms (Slow)" \
                    "1000" "1000 ms (Very Slow)"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" controller_overlay_delay_ms "$(cat "$CHOICE_TMP")"
                ;;
            overlay_badge_size)
                local obs
                obs=$(cfg_get "$CFG_FILE" controller_overlay_badge_size 11)
                dlg_menu_sub "HUD Badge Size" "HUD key-mapping badge height in pixels:" "$obs" \
                    "9" "9 px (Tiny)" \
                    "11" "11 px (Default)" \
                    "14" "14 px (Small)" \
                    "18" "18 px (Medium)" \
                    "22" "22 px (Large)" \
                    "26" "26 px (X-Large)" \
                    "30" "30 px (Huge)"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" controller_overlay_badge_size "$(cat "$CHOICE_TMP")"
                ;;
            overlay_badge_align)
                local oba
                oba=$(cfg_get "$CFG_FILE" controller_overlay_badge_align auto)
                dlg_menu_sub "HUD Badge Align" "Position of HUD badges inside each slot:" "$oba" \
                    "auto" "Auto (small=top-left, large=center)" \
                    "topleft" "Top-Left (always corner)" \
                    "center" "Center (always centered)"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" controller_overlay_badge_align "$(cat "$CHOICE_TMP")"
                ;;
            self_cast)
                local scw
                scw=$(cfg_get "$CFG_FILE" self_cast_window_ms 400)
                dlg_menu_sub "Self-Cast Double-Tap Window" "Max ms between taps to self-cast on Portrait (0=off):" "$scw" \
                    "0" "Off (Disable Double-Tap Self-Cast)" \
                    "250" "250 ms (Fast)" \
                    "350" "350 ms (Snappy)" \
                    "400" "400 ms (Default)" \
                    "500" "500 ms (Relaxed)" \
                    "650" "650 ms (Slow)"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" self_cast_window_ms "$(cat "$CHOICE_TMP")"
                ;;
            duplicate)
                n=1
                while [ -f "$CTRL_DIR/custom_${n}.cfg" ]; do n=$((n + 1)); done
                cp "$(active_profile_path)" "$CTRL_DIR/custom_${n}.cfg" 2>/dev/null && \
                    cfg_set "$CTRL_DIR/custom_${n}.cfg" name "Custom ${n}" && \
                    cfg_set "$CFG_FILE" controller_profile "custom_${n}.cfg" && \
                    dlg_msg "Profile Created" "Created and selected custom_${n}.cfg"
                ;;
            reset_rts)
                write_default_rts_cfg
                dlg_msg "Reset Complete" "rts.cfg restored to defaults."
                ;;
            reset_moba)
                write_default_moba_cfg
                dlg_msg "Reset Complete" "moba.cfg restored to defaults."
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# Sub-menu: Cursor Settings
# ------------------------------------------------------------------------------
menu_cursor() {
    local last="speed" rc sel cur
    while true; do
        dlg_menu_sub "Cursor Settings" "Virtual cursor tuning:" "$last" \
            "speed" "Speed: $(cfg_get "$CFG_FILE" cursor_speed 320) px/s" \
            "deadzone" "Deadzone: $(cfg_get "$CFG_FILE" cursor_deadzone 0.18)" \
            "poll" "Poll Rate: $(cfg_get "$CFG_FILE" cursor_poll_hz 60) Hz" \
            "smooth" "Smoothing: $(cfg_get "$CFG_FILE" cursor_smoothing 0.35)"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        last="$sel"
        case "$sel" in
            speed)
                cur=$(cfg_get "$CFG_FILE" cursor_speed 320)
                dlg_menu_sub "Cursor Speed" "Pixels per second:" "$cur" \
                    "200" "Slow (200)" "260" "Medium-Slow (260)" "320" "Default (320)" \
                    "420" "Fast (420)" "550" "Very Fast (550)" "700" "Ultra (700)"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" cursor_speed "$(cat "$CHOICE_TMP")"
                ;;
            deadzone)
                cur=$(cfg_get "$CFG_FILE" cursor_deadzone 0.18)
                dlg_menu_sub "Cursor Deadzone" "Stick deadzone fraction:" "$cur" \
                    "0.08" "Tight (0.08)" "0.12" "Low (0.12)" "0.18" "Default (0.18)" \
                    "0.25" "Wide (0.25)" "0.35" "Very Wide (0.35)"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" cursor_deadzone "$(cat "$CHOICE_TMP")"
                ;;
            poll)
                cur=$(cfg_get "$CFG_FILE" cursor_poll_hz 60)
                dlg_menu_sub "Cursor Poll Rate" "Input polling thread Hz:" "$cur" \
                    "30" "30 Hz" "60" "60 Hz (Default)" "120" "120 Hz" "240" "240 Hz"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" cursor_poll_hz "$(cat "$CHOICE_TMP")"
                ;;
            smooth)
                cur=$(cfg_get "$CFG_FILE" cursor_smoothing 0.35)
                dlg_menu_sub "Cursor Smoothing" "Exponential smoothing factor:" "$cur" \
                    "0.00" "Off (0.00)" "0.20" "Light (0.20)" "0.35" "Default (0.35)" \
                    "0.55" "Smooth (0.55)" "0.70" "Heavy (0.70)"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" cursor_smoothing "$(cat "$CHOICE_TMP")"
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# Sub-menu: Auto-Snap & Display/Performance
# ------------------------------------------------------------------------------
menu_autosnap() {
    local last="enabled" rc sel cur
    while true; do
        dlg_menu_sub "Auto-Snap Settings" "Menu and dialog cursor snap:" "$last" \
            "enabled" "Auto-Snap on New Menu: $(cfg_get "$CFG_FILE" auto_snap_menu 1)" \
            "target" "Confirm Dialog Target: $(cfg_get "$CFG_FILE" auto_snap_dialog_target first)"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        last="$sel"
        case "$sel" in
            enabled)
                cur=$(cfg_get "$CFG_FILE" auto_snap_menu 1)
                if [ "$cur" = "1" ]; then cfg_set "$CFG_FILE" auto_snap_menu "0"; else cfg_set "$CFG_FILE" auto_snap_menu "1"; fi
                ;;
            target)
                cur=$(cfg_get "$CFG_FILE" auto_snap_dialog_target first)
                if [ "$cur" = "first" ]; then cfg_set "$CFG_FILE" auto_snap_dialog_target "last"; else cfg_set "$CFG_FILE" auto_snap_dialog_target "first"; fi
                ;;
        esac
    done
}

reset_intro_movie() {
    local mode="$1" tmp
    mkdir -p "$REG_DIR" 2>/dev/null || true
    tmp="${REG_FILE}.tmp.$$"
    awk -F'\t' -v mode="$mode" '
        BEGIN {
            OFS = "\t"
            in_misc = 0
            saw_misc = 0
            wrote_tft = 0
            wrote_roc = 0
        }
        function flush_missing() {
            if ((mode == "tft" || mode == "both") && !wrote_tft) {
                print "seenintromovie_tft", "4", "00000000"
                wrote_tft = 1
            }
            if ((mode == "roc" || mode == "both") && !wrote_roc) {
                print "seenintromovie_roc", "4", "00000000"
                wrote_roc = 1
            }
        }
        /^\[/ {
            if (in_misc) flush_missing()
            s = tolower($0); gsub(/\r$/, "", s)
            if (s == "[hkcu\\software\\blizzard entertainment\\warcraft iii\\misc]") {
                in_misc = 1
                saw_misc = 1
            } else {
                in_misc = 0
            }
            print $0
            next
        }
        {
            if (in_misc) {
                lk = tolower($1)
                if (lk == "seenintromovie_tft" && (mode == "tft" || mode == "both")) {
                    print "seenintromovie_tft", "4", "00000000"
                    wrote_tft = 1
                    next
                }
                if (lk == "seenintromovie_roc" && (mode == "roc" || mode == "both")) {
                    print "seenintromovie_roc", "4", "00000000"
                    wrote_roc = 1
                    next
                }
            }
            print $0
        }
        END {
            if (in_misc) {
                flush_missing()
            } else if (!saw_misc) {
                print "[hkcu\\software\\blizzard entertainment\\warcraft iii\\misc]"
                flush_missing()
            }
        }
    ' "$REG_FILE" 2>/dev/null > "$tmp" || {
        printf '[hkcu\\software\\blizzard entertainment\\warcraft iii\\misc]\n' > "$tmp"
        if [ "$mode" = "tft" ] || [ "$mode" = "both" ]; then
            printf 'seenintromovie_tft\t4\t00000000\n' >> "$tmp"
        fi
        if [ "$mode" = "roc" ] || [ "$mode" = "both" ]; then
            printf 'seenintromovie_roc\t4\t00000000\n' >> "$tmp"
        fi
    }
    mv -f "$tmp" "$REG_FILE"
    chown ark:ark "$REG_FILE" 2>/dev/null || true
}

menu_display() {
    local last="preset" rc sel cur cur_preset cur_cap cap_label chosen intro_sel
    while true; do
        cur_preset=$(detect_graphics_preset)
        cur_cap=$(cfg_get "$CFG_FILE" fps_cap 20)
        if [ "$cur_cap" = "0" ]; then
            cap_label="Unlimited (60Hz VSync)"
        else
            cap_label="${cur_cap} FPS"
        fi
        dlg_menu_sub "Display & Performance" "Graphics presets, FPS cap, scale and intro movies:" "$last" \
            "preset" "Graphics Preset: $cur_preset" \
            "fps_cap" "FPS Cap: $cap_label" \
            "scale" "3D Render Scale: $(cfg_get "$CFG_FILE" render_scale 1.0)" \
            "osd" "FPS OSD at Startup: $(cfg_get "$CFG_FILE" fps_osd 1)" \
            "intro" "Replay Intro Movie (TFT / RoC)"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        last="$sel"
        case "$sel" in
            preset)
                cur=$(cfg_get "$CFG_FILE" graphics_preset "story_high")
                dlg_menu_sub "Graphics Preset" "Sets WC3 Video Options + 3D Render Scale:" "$cur" \
                    "performance" "Performance (Low + Shadows + 0.75x, DotA)" \
                    "balanced" "Balanced (Med + High Tex, 1.0x)" \
                    "story_high" "Story High (High + Shadows, 30+ FPS)" \
                    "max" "Max Quality (All High + Shadows, 1.0x)"
                if [ $? -eq 0 ]; then
                    chosen=$(cat "$CHOICE_TMP")
                    apply_graphics_preset "$chosen"
                    dlg_msg "Preset Applied" "Graphics preset set to: $(detect_graphics_preset)\n3D Render Scale: $(cfg_get "$CFG_FILE" render_scale 1.0)"
                fi
                ;;
            fps_cap)
                cur=$(cfg_get "$CFG_FILE" fps_cap 20)
                dlg_menu_sub "FPS Cap" "Limit frame rate (Select+R1 or F11 cycles in-game):" "$cur" \
                    "0" "Unlimited (60Hz VSync)" \
                    "15" "15 FPS (Max Battery)" \
                    "20" "20 FPS (Default)" \
                    "30" "30 FPS (Balanced)" \
                    "60" "60 FPS (Smooth)"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" fps_cap "$(cat "$CHOICE_TMP")"
                ;;
            scale)
                cur=$(cfg_get "$CFG_FILE" render_scale 1.0)
                dlg_menu_sub "3D Render Scale" "Lower values speed up 3D rendering:" "$cur" \
                    "1.0" "100% Native (640x480)" "0.90" "90% Scale" "0.80" "80% Scale" \
                    "0.75" "75% Scale" "0.65" "65% Scale" "0.50" "50% Scale"
                [ $? -eq 0 ] && cfg_set "$CFG_FILE" render_scale "$(cat "$CHOICE_TMP")"
                ;;
            osd)
                cur=$(cfg_get "$CFG_FILE" fps_osd 1)
                if [ "$cur" = "1" ]; then cfg_set "$CFG_FILE" fps_osd "0"; else cfg_set "$CFG_FILE" fps_osd "1"; fi
                ;;
            intro)
                dlg_menu_sub "Replay Intro Movie" "Choose which intro cinematic to replay on next launch:" "tft" \
                    "tft" "Replay TFT Intro (IntroX)" \
                    "roc" "Replay RoC Intro (TutorialIn)" \
                    "both" "Replay Both Intros (TFT & RoC)"
                if [ $? -eq 0 ]; then
                    intro_sel=$(cat "$CHOICE_TMP")
                    reset_intro_movie "$intro_sel"
                    case "$intro_sel" in
                        tft) dlg_msg "Intro Reset" "The Frozen Throne intro (IntroX) will play on the next TFT launch." ;;
                        roc) dlg_msg "Intro Reset" "Reign of Chaos intro (TutorialIn) will play on the next RoC launch." ;;
                        both) dlg_msg "Intro Reset" "Both TFT and RoC intro movies will play on their next launch." ;;
                    esac
                fi
                ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# Sub-menu: WC3 CustomKeys.txt Generator
# ------------------------------------------------------------------------------
menu_customkeys() {
    local cur rc sel
    while true; do
        cur=$(cfg_get "$CFG_FILE" wc3_customkeys "off")
        dlg_menu_sub "WC3 CustomKeys.txt" "Current mode: $cur (updates CustomKeys.txt + registry)" "$cur" \
            "off"  "Off (Classic WC3 Default Hotkeys)" \
            "qwer" "QWER (MOBA/DotA: Q/W/E/R + D/F, A/S/H/M/P)" \
            "grid" "Full Grid 4x3 (RTS: QWER / ASDF / ZXCV)"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        if apply_wc3_customkeys "$sel"; then
            case "$sel" in
                off)  dlg_msg "CustomKeys Disabled" "CustomKeys.txt removed and registry customkeys=0." ;;
                qwer) dlg_msg "QWER CustomKeys Applied" "Installed QWER CustomKeys.txt and enabled customkeys=1." ;;
                grid) dlg_msg "Grid CustomKeys Applied" "Installed Full Grid 4x3 CustomKeys.txt and enabled customkeys=1." ;;
            esac
        fi
    done
}

# ------------------------------------------------------------------------------
# Sub-menu: Language (English / Thai PoC)
# ------------------------------------------------------------------------------
menu_language() {
    local cur rc sel
    while true; do
        cur=$(cfg_get "$CFG_FILE" language "en")
        dlg_menu_sub "Language" "Current language: $cur (Thai uses Allow Local Files override)" "$cur" \
            "en" "English (Original Game Text)" \
            "th" "Thai (Full RoC + TFT Campaigns)"
        rc=$?
        if [ "$rc" -ne 0 ]; then return; fi
        sel=$(cat "$CHOICE_TMP")
        cfg_set "$CFG_FILE" language "$sel"
        case "$sel" in
            en) dlg_msg "Language Updated" "Language set to English (original game text, Allow Local Files off)." ;;
            th) dlg_msg "Language Updated" "Language set to Thai (Full RoC + TFT Campaigns enabled on next launch)." ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# Main Menu (2 buttons: Select, Exit)
# ------------------------------------------------------------------------------
LAST_MAIN="keymap"
while true; do
    ACTIVE_PROF=$(cfg_get "$CFG_FILE" controller_profile "rts.cfg")
    ACTIVE_CK=$(cfg_get "$CFG_FILE" wc3_customkeys "off")
    ACTIVE_LANG=$(cfg_get "$CFG_FILE" language "en")
    dialog --clear \
        --title "reFrozen Settings" \
        --no-tags \
        --ok-label "OK" --cancel-label "Exit" \
        --default-item "$LAST_MAIN" \
        --menu "Profile: $ACTIVE_PROF | Keys: $ACTIVE_CK | Lang: $ACTIVE_LANG" 19 60 10 \
        "profiles" "Controller Profiles (rts / moba / custom)" \
        "keymap" "Key Mapping Editor ($ACTIVE_PROF)" \
        "customkeys" "WC3 CustomKeys.txt ($ACTIVE_CK)" \
        "cursor" "Cursor Speed, Deadzone & 60Hz Smoothing" \
        "autosnap" "Menu & Confirm Exit Auto-Snap" \
        "display" "Graphics Presets, Render Scale & FPS OSD" \
        "language" "Language: English / Thai ($ACTIVE_LANG)" \
        "reset" "Reset All Settings to Defaults" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    RC=$?
    if [ "$RC" -eq 1 ]; then
        exit 0
    elif [ "$RC" -eq 255 ]; then
        dialog --clear --title "Confirm Exit" \
            --defaultno --yesno "\nAre you sure you want to exit?" 7 44 \
            < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
        [ $? -eq 0 ] && exit 0
        continue
    elif [ "$RC" -ne 0 ]; then
        continue
    fi
    CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '\r\n')
    [ -z "$CHOICE" ] && continue
    LAST_MAIN="$CHOICE"
    case "$CHOICE" in
        profiles) menu_profiles ;;
        keymap) menu_keymap ;;
        customkeys) menu_customkeys ;;
        cursor) menu_cursor ;;
        autosnap) menu_autosnap ;;
        display) menu_display ;;
        language) menu_language ;;
        reset)
            dialog --clear \
                --title "Confirm Reset" \
                --defaultno --yesno "Reset refrozen.cfg, controllers, CustomKeys, and graphics to Story High?" 7 58 \
                < "$DIALOG_IN" > "$DIALOG_OUT"
            if [ $? -eq 0 ]; then
                write_default_refrozen_cfg
                write_default_rts_cfg
                write_default_moba_cfg
                apply_wc3_customkeys "off"
                apply_graphics_preset "story_high"
                dlg_msg "Reset Complete" "All settings restored to defaults (Story High)."
            fi
            ;;
    esac
done
