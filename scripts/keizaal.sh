#!/bin/bash
# Keizaal Online (multiplayer RP server, github.com/skyrim-roleplay): start its launcher (Electron) in SkyrimMT's prefix.
#   scripts/keizaal.sh               Steam first, then the launcher (its Play starts skse64_loader.exe itself)
#   scripts/keizaal.sh <skyrim-rp://…>   hand the Discord login callback to the launcher (macOS opens these with SkyrimMT)
# Steam must run first: SkyrimSE.exe's Steam DRM restarts the game through Steam (without SKSE) otherwise.
# --in-process-gpu: DXMT can't show Chromium's cross-process swap chain, the launcher window would stay invisible.
. "$(dirname "$0")/_env.sh"
EXE="$WINEPREFIX/drive_c/users/${USER:-$(id -un)}/AppData/Local/Programs/skyrim-rp-launcher/keizaal-online.exe"
[ -f "$EXE" ] || { echo "Keizaal Online's launcher isn't installed in $WINEPREFIX"; exit 1; }

if [ "${1:-}" ]; then   # login callback: a running launcher gets it (single instance), else it starts with it
  case "$1" in skyrim-rp://*) exec "$SKYRIMMT_ROOT/scripts/run-exe.sh" "$EXE" "$1" ;; *) echo "not a skyrim-rp:// link"; exit 2 ;; esac
fi

RUN="$SKYRIM_HOME/run"; mkdir -p "$RUN"
for _ in $(seq 45); do p=$(cat "$RUN/teardown.lock/pid" 2>/dev/null); [ -n "$p" ] && kill -0 "$p" 2>/dev/null || break; sleep 1; done
for _ in $(seq 120); do [ -d "$RUN/deploy.lock" ] || break; sleep 1; done
[ -z "$(other_steam_pids)" ] || { echo "tf2mt's Steam is running with the same account — close it first."; exit 1; }

nl="$GAMEDIR/Data/NirnLabUIPlatform/NirnLabUIPlatform.dll"; ours="$SKYRIMMT_ROOT/tools/keizaal/NirnLabUIPlatform.dll"
settled() { [ $(( $(date +%s) - $(stat -f %m "$1" 2>/dev/null || echo 0) )) -ge 2 ]; }   # not being written right now
fix_ui() {   # quiet: no warning (the watcher below calls it every second)
  # Keizaal's NirnLabUIPlatform with CPU frames under Wine (tools/keizaal/README.md): only over the exact DLL Keizaal
  # ships, never over another version. Another version (a Keizaal update) is left alone and reported: the app shows
  # "warning: " lines
  case "$(shasum -a 256 "$nl" 2>/dev/null | cut -c1-64)" in
    b2f564afc796ed7c07c3a2993d229fa13aa20b1fc9ba23767229adc1519d13cf)
      settled "$nl" && cp "$ours" "$nl" && echo "in-game UI: NirnLabUIPlatform with CPU frames" ;;
    "" | "$(shasum -a 256 "$ours" | cut -c1-64)") ;;
    *) [ "${1:-}" = quiet ] || echo "warning: Keizaal updated NirnLabUIPlatform — SkyrimMT's fix no longer applies, the in-game UI may stay invisible." ;;
  esac
  # category tabs in the emote library (tools/keizaal/emote-categories.js); the launcher's repair puts index.html back
  local ui="$GAMEDIR/Data/Platform/UI" js="$SKYRIMMT_ROOT/tools/keizaal/emote-categories.js"
  [ -f "$ui/index.html" ] || return 0
  cmp -s "$js" "$ui/emote-categories.js" || cp "$js" "$ui/"
  grep -q 'emote-categories\.js' "$ui/index.html" || { settled "$ui/index.html" &&
    sed -i '' 's#</body>#<script src="./emote-categories.js"></script></body>#' "$ui/index.html" && echo "in-game UI: emote categories"; }
  # Keizaal's emote wheel in app.js, each patch only where its code has exactly one match (else a Keizaal update changed
  # it: reported, left alone). keep-placed: the library keeps the emotes already on the wheel (drops the
  # ".filter(e=>!slots.includes(e.id))"). panel-open: the library stays open (its "hovered||searching||dragging" → true);
  # emote-categories.js moves the wheel left of it
  local name re rep
  settled "$ui/app.js" || return 0   # once: our own first patch makes the file look fresh
  while read -r name re rep; do
    grep -q "skmt-$name" "$ui/app.js" ||
    case "$(RE="$re" perl -0ne '$n=()=/$ENV{RE}/g; print $n' "$ui/app.js")" in
      1) RE="$re" REP="$rep/*skmt-$name*/" perl -0pi -e 's/$ENV{RE}/$ENV{REP}/' "$ui/app.js" && echo "in-game UI: emote wheel $name" ;;
      *) [ "${1:-}" = quiet ] || echo "warning: Keizaal changed its emote wheel — SkyrimMT's $name patch no longer applies." ;;
    esac
  done <<'EOF'
keep-placed \.filter\(([\w$]+)=>![\w$]+\.includes\(\1\.id\)\)(?=\.filter\()
panel-open (?<=[\w$]=)!\(([\w$]+)!=null&&\1\.moved\)&&\([\w$]+\|\|[\w$]+\|\|[\w$]+\) !0
EOF
}
game_running || fix_ui

ensure_steam || { echo "Steam did not log on — open Steam (scripts/steam.sh --login)"; exit 1; }
# push-to-talk as a toggle: F3 or the mouse's middle button holds Keizaal's talk key (its pushToTalk setting: a key, or
# MouseButton2/3/4 = the middle/back/forward buttons) until pressed again; quits by itself with the launcher and the game
ptt=$(sed -n 's/.*"pushToTalk": *"\([^"]*\)".*/\1/p' "$GAMEDIR/Data/Platform/Plugins/skymp5-client-settings.txt" 2>/dev/null | head -1)
case "$ptt" in MouseButton2) ptt=MB ;; MouseButton3) ptt=X1 ;; MouseButton4) ptt=X2 ;; [A-Za-z0-9] | F[1-9] | F1[0-2]) ;; *) ptt=V ;; esac
tt="$SKYRIMMT_ROOT/tools/talktoggle.exe"
[ -f "$tt" ] && [ "$ptt" != MB ] && "$SKYRIMMT_ROOT/scripts/run-exe.sh" "$tt" F3 MB "$ptt" >/dev/null
# already open: a second start would hand its last argument to the launcher as a login link (it crashes on the flag)
pgrep -f 'keizaal-online\.exe' >/dev/null && { echo "launcher already open"; exit 0; }
"$SKYRIMMT_ROOT/scripts/run-exe.sh" "$EXE" --in-process-gpu
# A Keizaal update the launcher installs when it starts puts its files back: redo the fix after it, until the game
# starts (never over files the game has open). ponytail: 10 min cap; a Play clicked later still finds the fixes in place
( for _ in $(seq 600); do game_running && break; fix_ui quiet; sleep 1; done ) >>"$SKYRIM_HOME/logs/launcher.log" 2>&1 </dev/null &
"$SKYRIMMT_ROOT/scripts/discord-presence.sh" >>"$SKYRIM_HOME/logs/launcher.log" 2>&1 </dev/null &
