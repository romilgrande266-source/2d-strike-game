#!/usr/bin/env bash
# Checks that the dedicated server runs matches one after another without a restart:
# a short team deathmatch ends, the room returns to the lobby, the players READY again,
# and the next match starts by itself. Takes a few minutes.
#   bash tests/run_dedicated_cycle_test.sh
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
ROOM="${ROOM:-4822}"
PORT="${PORT:-24580}"  # the test client always joins GAME_PORT (24580)
LOG="${LOG_DIR:-$(mktemp -d)}"
SERVER_PID=""; A_PID=""

cleanup() { for p in $SERVER_PID $A_PID; do kill "$p" 2>/dev/null; done; wait 2>/dev/null; }
fail() { echo "FAIL: $1"; echo "logs in $LOG"; cleanup; exit 1; }
wait_for() {
    local t=0
    while ! grep -q "$2" "$1" 2>/dev/null; do
        sleep 1; t=$((t + 1))
        [ "$t" -ge "$3" ] && return 1
    done
    return 0
}

echo "logs: $LOG"
"$GODOT" --headless --path . -s res://scripts/dedicated_server.gd -- --room="$ROOM" --port="$PORT" --mode=tdm --kill-limit=5 --team-size=2 --difficulty=0 > "$LOG/server.log" 2>&1 &
SERVER_PID=$!
wait_for "$LOG/server.log" "DEDICATED_SERVER_READY" 60 || fail "server did not start"

"$GODOT" --headless --path . -s res://tests/dedicated_client_test.gd -- --room="$ROOM" --name=Cycler --token=test-cycle --matches=2 --seconds=0 > "$LOG/player.log" 2>&1 &
A_PID=$!
wait_for "$LOG/player.log" "BACK_IN_LOBBY" 240 || fail "the first match never ended back in the lobby"
echo "first match ended and the room returned to the lobby"
wait "$A_PID"; RC=$?
A_PID=""
grep -q "CLIENT_RESULT name=Cycler ok=true" "$LOG/player.log" || fail "player did not finish both matches: $(grep CLIENT_RESULT "$LOG/player.log")"
grep -q "MATCH_STARTED name=Cycler number=2" "$LOG/player.log" || fail "second match did not start"
if grep -q "SCRIPT ERROR" "$LOG"/*.log; then grep -h "SCRIPT ERROR" "$LOG"/*.log | head -5; fail "script errors"; fi
grep -h "CLIENT_RESULT\|BACK_IN_LOBBY\|MATCH_STARTED" "$LOG/player.log"
grep -h "DEDICATED_EVENT" "$LOG/server.log" | head -8
echo "PASS: two matches in a row on one server, lobby in between, no restart"
cleanup
