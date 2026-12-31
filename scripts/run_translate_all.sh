#!/usr/bin/env bash
# Long-running Warcraft III (reFrozen) Thai campaign translation runner.
# Runs campaigns in story order (RoC -> TFT), saves strictly to
# game/thai_work/translation_cache.json, logs to game/thai_work/translate_run.log,
# and retries up to 5 rounds (120s sleep) when all models hit temporary 503/timeout.
#
# Usage:
#   ./scripts/run_translate_all.sh                      # All remaining RoC -> TFT campaigns
#   ./scripts/run_translate_all.sh human undead         # Specific campaign(s) only
#   ./scripts/run_translate_all.sh --bg                 # Run detached in background
#   ./scripts/run_translate_all.sh --bg human undead    # Specific campaign(s) in background

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WORK_DIR="$REPO_DIR/game/thai_work"
LOG_FILE="$WORK_DIR/translate_run.log"
EN_JSON="$WORK_DIR/en_campaigns.json"
WC3_DIR="${WC3_DIR:-/mnt/d/Game/Warcraft III}"

MAX_RETRY_ROUNDS=5
RETRY_SLEEP_SECS=120

mkdir -p "$WORK_DIR"

# Optional background mode (--bg)
if [ "${1:-}" = "--bg" ]; then
    shift
    nohup "$0" "$@" >> "$LOG_FILE" 2>&1 < /dev/null &
    BG_PID=$!
    echo "[BG] Started translation runner in background (PID=$BG_PID)"
    echo "[BG] Watch live progress: tail -f $LOG_FILE"
    echo "[BG] Stop cleanly:        kill -INT $BG_PID"
    exit 0
fi

# Default story order (Prologue01-02 already done; still safe to pass 'prologue' if desired)
if [ "$#" -gt 0 ]; then
    CAMPAIGNS=("$@")
else
    CAMPAIGNS=(
        human
        undead
        orc
        nightelf
        tft_nightelf
        tft_human
        tft_undead
        tft_orc
    )
fi

log() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

# Tee to log file when running interactively in foreground
if [ -t 1 ]; then
    exec > >(tee -a "$LOG_FILE") 2>&1
fi

trap 'log "[STOP] Interrupted by user (cache is safely saved)."; exit 130' INT TERM

cd "$REPO_DIR" || exit 1

if [ ! -f "$EN_JSON" ]; then
    log "[EXTRACT] Extracting RoC + TFT campaign strings from $WC3_DIR..."
    python3 scripts/wc3_translate.py extract --wc3-dir "$WC3_DIR" || exit 1
fi

log "================================================================"
log "Starting Warcraft III Thai translation run: ${CAMPAIGNS[*]}"
log "Cache: $WORK_DIR/translation_cache.json"
log "Log:   $LOG_FILE"
log "================================================================"
python3 scripts/wc3_translate.py status

for camp in "${CAMPAIGNS[@]}"; do
    log ""
    log ">>> Campaign: $camp"
    retry=0
    while true; do
        python3 -u scripts/wc3_translate.py translate --campaign "$camp" --auto
        rc=$?

        if [ "$rc" -eq 0 ]; then
            log "<<< Campaign '$camp' finished cleanly!"
            python3 scripts/wc3_translate.py status
            break
        elif [ "$rc" -eq 3 ]; then
            log "[QUOTA] All API keys & models reached daily limit. Stopping cleanly."
            python3 scripts/wc3_translate.py status
            exit 0
        elif [ "$rc" -eq 2 ]; then
            retry=$((retry + 1))
            if [ "$retry" -gt "$MAX_RETRY_ROUNDS" ]; then
                log "[STOP] Reached max retry rounds ($MAX_RETRY_ROUNDS) due to 503/timeout on '$camp'. Re-run later to resume."
                python3 scripts/wc3_translate.py status
                exit 2
            fi
            log "[RETRY $retry/$MAX_RETRY_ROUNDS] All models overloaded (503/timeout). Sleeping ${RETRY_SLEEP_SECS}s..."
            sleep "$RETRY_SLEEP_SECS"
        else
            log "[STOP] Unexpected exit code $rc on campaign '$camp'. Stopping cleanly."
            python3 scripts/wc3_translate.py status
            exit "$rc"
        fi
    done
done

log ""
log "================================================================"
log "ALL REQUESTED CAMPAIGNS COMPLETE!"
log "Next steps when ready:"
log "  1. python3 scripts/wc3_translate.py check-tags"
log "  2. python3 scripts/wc3_translate.py export-source --campaign all"
log "  3. python3 scripts/thai_pack.py --war3-mpq \"$WC3_DIR/war3.mpq\" --src ports/lang/th/source --font ports/lang/th/Fonts/FRIZQT__.ttf --out ports/lang/th/override"
log "================================================================"
