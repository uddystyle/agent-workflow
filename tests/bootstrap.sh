#!/usr/bin/env bash
# 公開 CLI を一時 HOME と偽の依存コマンドで検査する。ネットワーク・実設定を触らない。
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/repo/tests" "$tmp/repo/packages" "$tmp/repo/home/.config/herdr" "$tmp/bin" "$tmp/home" "$tmp/npm/@earendil-works/pi-coding-agent/examples/extensions/subagent"
cp "$repo/dot" "$tmp/repo/dot"
cp -R "$repo/lib" "$tmp/repo/lib"
cp "$repo/packages/Brewfile" "$tmp/repo/packages/Brewfile"
cp "$repo/packages/pi-packages.txt" "$tmp/repo/packages/pi-packages.txt"
cp "$repo/home/.config/herdr/plugins.txt" "$tmp/repo/home/.config/herdr/plugins.txt"
cp "$repo/home/.config/herdr/config.toml" "$tmp/repo/home/.config/herdr/config.toml"
mkdir -p "$tmp/repo/home/.pi/agent" "$tmp/repo/home/.config/rex"
cp "$repo/home/.config/rex/macos-defaults.conf" "$tmp/repo/home/.config/rex/macos-defaults.conf"
cp "$repo/home/.pi/agent/keybindings.json" "$tmp/repo/home/.pi/agent/keybindings.json"
printf 'export default function() {}\n' >"$tmp/npm/@earendil-works/pi-coding-agent/examples/extensions/subagent/index.ts"
printf 'export {};\n' >"$tmp/npm/@earendil-works/pi-coding-agent/examples/extensions/subagent/agents.ts"
for name in install.sh tests/doctor.sh; do
 printf '#!/bin/bash\nprintf "%%s\\n" "%s" >>"$CALL_LOG"\n' "$name" >"$tmp/repo/$name"
done
for name in brew pi herdr git npm defaults; do
 printf '#!/bin/bash\nprintf "%%s %%s\\n" "%s" "$*" >>"$CALL_LOG"\n' "$name" >"$tmp/bin/$name"
done
printf 'if [ "${1:-}" = root ]; then printf "%%s\\n" "$NPM_ROOT"; fi\n' >>"$tmp/bin/npm"
printf 'if [ "${1:-}" = ci ]; then mkdir -p "$3/node_modules"; fi\n' >>"$tmp/bin/npm"
printf 'if [ "${FAIL_BREW:-}" = 1 ]; then exit 1; fi\n' >>"$tmp/bin/brew"
printf 'if [[ "$*" == *"status --porcelain"* ]] && [ "${DIRTY_REPO:-}" = 1 ]; then printf " M file\\n"; fi\n' >>"$tmp/bin/git"
# 偽の rex。端末定義の状態は REX_TERMINFO_READY で替える。実際の Rex には触れない。
mkdir -p "$tmp/rex-bin"
cat >"$tmp/rex-bin/rex" <<'EOF'
#!/bin/bash
printf 'rex %s\n' "$*" >>"$CALL_LOG"
case "$*" in
 version) printf 'rex 0.1.0-preview.fixture\n' ;;
 'terminfo status') [ "${REX_TERMINFO_READY:-}" = 1 ] && printf 'Ready: fixture\n' ;;
esac
exit 0
EOF
chmod +x "$tmp/bin/"* "$tmp/rex-bin/rex"
export HOME="$tmp/home" PATH="$tmp/bin:$PATH" CALL_LOG="$tmp/calls" NPM_ROOT="$tmp/npm" REX_BIN_DIR="$tmp/rex-bin" REX_APP_PATH="$tmp/no-rex-app"
# 取得先は一時HOMEの下へ置く。利用者のXDG_DATA_HOMEへ偽のcheckoutを作らない。
unset XDG_DATA_HOME
run() { bash "$tmp/repo/dot" "$@"; }
fail() { printf 'FAIL %s\n' "$*" >&2; exit 1; }
mkdir -p "$HOME/.pi/agent/extensions/subagent"
ln -s "$NPM_ROOT/@earendil-works/pi-coding-agent/examples/extensions/subagent/index.ts" "$HOME/.pi/agent/extensions/subagent/index.ts"
ln -s "$NPM_ROOT/@earendil-works/pi-coding-agent/examples/extensions/subagent/agents.ts" "$HOME/.pi/agent/extensions/subagent/agents.ts"
run init >/dev/null
for file in index.ts agents.ts; do
 [ ! -e "$HOME/.pi/agent/extensions/subagent/$file" ] || fail "retired Pi subagent $file remains"
done
[ ! -e "$HOME/.pi/agent/agents/worker.md" ] || fail 'sample worker was installed'
grep -q 'brew trust --formula plannotator/tap/plannotator-tui' "$CALL_LOG" || fail 'init must trust only the plannotator-tui formula'
grep -q 'brew bundle install --no-upgrade' "$CALL_LOG" || fail 'init must install without upgrading'
grep -q '^tap "plannotator/tap"$' "$tmp/repo/packages/Brewfile" || fail 'Plannotator tap missing from managed dependencies'
grep -q '^brew "plannotator-tui"$' "$tmp/repo/packages/Brewfile" || fail 'plannotator-tui missing from managed dependencies'
grep -q '^brew "jq"$' "$tmp/repo/packages/Brewfile" || fail 'Vim navigation runtime dependency missing'
! grep -q '^pi install npm:pi-extmgr$' "$CALL_LOG" || fail 'retired pi-extmgr package was installed'
! grep -q '^pi install npm:pi-mcp-adapter$' "$CALL_LOG" || fail 'retired pi-mcp-adapter package was installed'
grep -q '^pi install npm:pi-web-access$' "$CALL_LOG" || fail 'managed pi-web-access package missing'
! grep -q 'herdr integration install pi' "$CALL_LOG" || fail 'retired Herdr Pi extension was installed'
grep -q 'herdr plugin install plannotator/herdr-annotate --yes' "$CALL_LOG" || fail 'annotate plugin manifest not applied'
! grep -q 'herdr plugin install paulbkim-dev/vim-herdr-navigation --yes' "$CALL_LOG" || fail 'retired Vim navigation plugin was installed'
for key in h j k l; do
 ! grep -q "key = \"ctrl+$key\"" "$tmp/repo/home/.config/herdr/config.toml" || fail "Ctrl+$key must remain available to pane applications"
done
python3 - "$tmp/repo/home/.pi/agent/keybindings.json" <<'PY' || fail 'Pi selector Ctrl+j/k bindings missing'
import json, sys
bindings = json.load(open(sys.argv[1]))
assert bindings["tui.select.up"] == ["up", "ctrl+k"]
assert bindings["tui.select.down"] == ["down", "ctrl+j"]
PY
! grep -q 'integration install claude' "$CALL_LOG" || fail 'Claude CLI was configured'
! grep -q 'pi update' "$CALL_LOG" || fail 'init upgraded Pi'
! grep -q "herdr-codemode" "$CALL_LOG" || fail 'retired herdr-codemode installed'
[ ! -e "$HOME/.pi/agent/settings.json" ] || fail 'init changed Pi tool settings'
: >"$CALL_LOG"
run stow >/dev/null
! grep -Eq '^(brew|pi|herdr) ' "$CALL_LOG" || fail 'stow installed or updated dependencies'
! grep -q '^defaults ' "$CALL_LOG" || fail 'stow wrote Rex app settings without DOT_WITH_REX'
! grep -q '^rex ' "$CALL_LOG" || fail 'stow touched Rex without DOT_WITH_REX'
: >"$CALL_LOG"
DOT_WITH_REX=1 run stow >/dev/null
grep -qx 'defaults write com.superlogical.rex Workspace.showsKeySequenceHints -bool true' "$CALL_LOG" || fail 'Rex key sequence hints not written'
[ "$(grep -c '^defaults ' "$CALL_LOG")" -eq 1 ] || fail 'unexpected Rex app settings written'
grep -qx 'rex terminfo setup' "$CALL_LOG" || fail 'Rex terminfo not set up when missing'
: >"$CALL_LOG"
REX_TERMINFO_READY=1 DOT_WITH_REX=1 run stow >/dev/null
grep -qx 'rex terminfo status' "$CALL_LOG" || fail 'Rex terminfo status not checked'
! grep -qx 'rex terminfo setup' "$CALL_LOG" || fail 'Rex terminfo set up again while ready'
printf 'Workspace.bad  color  red\n' >>"$tmp/repo/home/.config/rex/macos-defaults.conf"
if DOT_WITH_REX=1 run stow >/dev/null 2>&1; then fail 'unknown Rex app setting type accepted'; fi
cp "$repo/home/.config/rex/macos-defaults.conf" "$tmp/repo/home/.config/rex/macos-defaults.conf"
run doctor >/dev/null
grep -q '^tests/doctor.sh$' "$CALL_LOG" || fail 'doctor not dispatched'
printf '{}\n' >"$HOME/.pi/agent/settings.json"
: >"$CALL_LOG"
run update >/dev/null
grep -q 'pull --ff-only' "$CALL_LOG" || fail 'update did not fast-forward repo'
grep -q '^pi update --all$' "$CALL_LOG" || fail 'update did not refresh Pi packages'
grep -q '^brew update$' "$CALL_LOG" || fail 'update did not refresh Homebrew'
! grep -q "herdr-codemode" "$CALL_LOG" || fail 'update installed retired herdr-codemode'
! grep -q 'herdr integration install pi' "$CALL_LOG" || fail 'update installed retired Herdr Pi extension'
# dirty な repo や依存導入失敗では後続の更新・配信へ進まない。
: >"$CALL_LOG"
if DIRTY_REPO=1 run update >/dev/null 2>&1; then fail 'dirty repo accepted'; fi
! grep -Eq '^(brew|pi|herdr) ' "$CALL_LOG" || fail 'dirty update had side effects'
: >"$CALL_LOG"
if FAIL_BREW=1 run init >/dev/null 2>&1; then fail 'dependency failure ignored'; fi
! grep -q '^install.sh$' "$CALL_LOG" || fail 'deployment followed dependency failure'
# 退役した置き場にある別管理の実体を上書きしない。
mkdir -p "$HOME/.pi/agent/extensions/subagent"
printf 'keep\n' >"$HOME/.pi/agent/extensions/subagent/index.ts"
run stow >/dev/null
[ "$(<"$HOME/.pi/agent/extensions/subagent/index.ts")" = keep ] || fail 'foreign extension changed'
: >"$CALL_LOG"
if run nonsense >/dev/null 2>&1; then fail 'unknown command accepted'; fi
[ ! -s "$CALL_LOG" ] || fail 'invalid command had side effects'
printf 'PASS bootstrap CLI\n'
