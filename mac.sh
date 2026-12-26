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
run() { tag=$1; shift
  for t in lang2 lang1_8; do rm -f "$LOG"; env $E "$EXE" "$PWD/swfs/$t.swf" "$@" >/dev/null 2>&1 & P=$!
    for _ in $(seq 100); do sleep 0.2; grep -aq '^Done' "$LOG" 2>/dev/null && break; done
    kill $P 2>/dev/null; wait $P 2>/dev/null; cp "$LOG" "out/$tag.$t.txt" 2>/dev/null
    echo "$tag | $(grep -aE '^(avm|server|error)' "out/$tag.$t.txt" 2>/dev/null | tr '\r' ' ' | paste -sd'|' -)" | tee -a out/results.txt
  done; }
sw_vers | tee out/results.txt; defaults read -g AppleLanguages | tee -a out/results.txt; defaults read -g AppleLocale | tee -a out/results.txt
E=; run base
E="LC_ALL=ja_JP.UTF-8 LANG=ja_JP.UTF-8" ; run env-ja; E=
run arg-lang-ja -AppleLanguages "(ja)"
run arg-locale-ja -AppleLocale ja_JP
defaults write -g AppleLocale ja_JP; run defaults-locale-ja; defaults write -g AppleLocale en_US
for l in ja-JP de-DE fr-FR es-ES it-IT ko-KR nl-NL pl-PL pt-BR pt-PT ru-RU sv-SE tr-TR cs-CZ da-DK fi-FI hu-HU nb-NO nn-NO no zh-Hans-CN zh-Hans zh-CN zh-Hant-TW zh-TW zh-Hant-HK zh-HK he-IL ar-SA uk-UA el-GR en-GB; do
  defaults write -g AppleLanguages -array "$l"; run "defaults-$l"; done
