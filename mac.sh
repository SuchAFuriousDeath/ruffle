#!/bin/bash
mkdir -p out; cd "$RUNNER_TEMP"
if [ "$(uname -m)" = arm64 ] && ! /usr/bin/pgrep -q oahd; then sudo softwareupdate --install-rosetta --agree-to-license || true; fi
curl -fsSLO https://fpdownload.macromedia.com/pub/flashplayer/updaters/32/flashplayer_32_sa_debug.dmg
[ "$(md5 -q flashplayer_32_sa_debug.dmg)" = 11c370af028a3f249e26a7e5ce06912e ] || exit 1
hdiutil attach -nobrowse -readonly -mountpoint "$PWD/mnt" flashplayer_32_sa_debug.dmg >/dev/null
APP=$(find mnt -maxdepth 1 -name '*.app' | head -n1); cp -R "$APP" .; APP="$PWD/$(basename "$APP")"; xattr -dr com.apple.quarantine "$APP" || true
EXE=$(find "$APP/Contents/MacOS" -type f -perm -u+x | head -n1); cd "$GITHUB_WORKSPACE"
sudo mkdir -p "/Library/Application Support/Macromedia"
printf 'TraceOutputFileEnable=1\nErrorReportingEnable=1\nSuppressDebuggerExceptionDialogs=1\n' | sudo tee "/Library/Application Support/Macromedia/mm.cfg" > ~/mm.cfg
LOG="$HOME/Library/Preferences/Macromedia/Flash Player/Logs/flashlog.txt"
defaults write -g ApplePersistenceIgnoreState -bool YES; defaults write -g NSQuitAlwaysKeepsWindows -bool false
defaults write com.apple.CrashReporter DialogType none
run() { tag=$1; shift
  for t in lang2; do for try in 1 2 3 4 5; do rm -f "$LOG"; rm -rf ~/Library/Saved\ Application\ State/*lash*
    env $E "$EXE" "$PWD/swfs/$t.swf" "$@" >/dev/null 2>&1 & P=$!
    for _ in $(seq 40); do sleep 0.2; grep -aq '^Done' "$LOG" 2>/dev/null && break; done
    kill -9 $P 2>/dev/null; wait $P 2>/dev/null; grep -aq '^Done' "$LOG" 2>/dev/null && break; done
    cp "$LOG" "out/$tag.$t.txt" 2>/dev/null
    echo "$tag | try $try | $(grep -aE '^(avm|server|error)' "out/$tag.$t.txt" 2>/dev/null | tr '\r' ' ' | paste -sd'|' -)" | tee -a out/results.txt
  done; }
sw_vers | tee out/results.txt; defaults read -g AppleLanguages | tee -a out/results.txt; defaults read -g AppleLocale | tee -a out/results.txt
if [ "$SETTINGS" = 1 ]; then
E=; run base
E="LC_ALL=ja_JP.UTF-8 LANG=ja_JP.UTF-8" ; run env-ja; E=
run arg-lang-ja -AppleLanguages "(ja)"
run arg-locale-ja -AppleLocale ja_JP
defaults write -g AppleLocale ja_JP; run defaults-locale-ja; defaults write -g AppleLocale en_US
fi
for l in $LANGS; do
  defaults write -g AppleLanguages -array "$l"; run "defaults-$l"; done
