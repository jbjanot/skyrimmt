#!/bin/bash
# Keizaal Online's Discord Rich Presence while the game runs (tools/keizaal/discord-presence.pl: its own plugin can't
# reach the Mac's Discord from Wine). Started in the background by scripts/keizaal.sh; quits with the launcher and game.
. "$(dirname "$0")/_env.sh"
ip=$(sed -n 's/.*"server-ip": *"\([^"]*\)".*/\1/p' "$GAMEDIR/Data/Platform/Plugins/skymp5-client-settings.txt" 2>/dev/null | head -1)
[ -n "$ip" ] || { echo "discord presence: no server-ip in Keizaal's settings"; exit 1; }
for _ in $(seq 120); do keizaal_running || game_running && break; sleep 1; done   # run-exe.sh returns before Wine shows the launcher
pid=
trap '[ -n "$pid" ] && kill "$pid" 2>/dev/null' EXIT
while keizaal_running || game_running; do
  if game_running; then
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null || { /usr/bin/perl "$SKYRIMMT_ROOT/tools/keizaal/discord-presence.pl" "$ip" & pid=$!; }
  elif [ -n "$pid" ]; then kill "$pid" 2>/dev/null; pid=
  fi
  sleep 5
done
