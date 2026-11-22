#!/usr/bin/env bash
# doctor が隔離した配置と canonical worktree の正本を読むことを確かめる。
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(cd -P "$(mktemp -d)" && pwd)
trap 'rm -rf "$tmp"' EXIT

# 通常の検査は canonical root 外の写しで走らせる。呼び出した worktree の
# canonical layout が、ここで作る HOME の配置を指し替えないようにする。
doctor_repo="$tmp/doctor-repo"
mkdir "$doctor_repo" "$doctor_repo/tests"
cp -R "$repo/home" "$repo/packages" "$repo/lib" "$doctor_repo/"
cp "$repo/install.sh" "$repo/dot" "$doctor_repo/"
cp "$repo/tests/doctor.sh" "$doctor_repo/tests/doctor.sh"

fail() {
	printf 'FAIL %s\n' "$*" >&2
	exit 1
}

# install.sh が作る配置を使う。実際の HOME には書かない。
env HOME="$tmp" "$doctor_repo/install.sh" >/dev/null
printf '#!/usr/bin/env bash\nexit 0\n' >"$tmp/plannotator-tui"
chmod +x "$tmp/plannotator-tui"
export PLANNOTATOR_TUI_BIN="$tmp/plannotator-tui"

mkdir "$tmp/brew-bin"
cat >"$tmp/brew-bin/brew" <<'EOF'
#!/usr/bin/env bash
[ "$#" -eq 5 ] && [ "$1 $2 $3 $4" = 'bundle check --no-upgrade --verbose' ] &&
    [ "${HOMEBREW_NO_AUTO_UPDATE:-}" = 1 ] || exit 2
case "$5" in
--file=*/packages/Brewfile) [ -r "${5#--file=}" ] || exit 2 ;;
*) exit 2 ;;
esac
if [ "${BREW_CHECK_STATE:-ready}" = missing ]; then
	printf '%s\n' 'Formula jq needs to be installed.' >&2
	exit 1
fi
EOF
chmod +x "$tmp/brew-bin/brew"
export PATH="$tmp/brew-bin:$PATH"

run_doctor() {
	env HOME="$tmp" bash "$doctor_repo/dot" doctor 2>&1
}

set +e
out=$(run_doctor)
status=$?
set -e
[ "$status" -eq 0 ] || fail "隔離した配置を doctor が失敗とした: $out"
[[ $out == *'herdr はEverforest配色と注意順・状態記号・画面内 toastでagentを観測する'* ]] || fail 'Herdr のthemeとagent観測設定を確認しなかった'
[[ $out == *'Pi agent定義は読む道具だけを持つ'* ]] || fail '読み取り専用のagent定義を確認しなかった'
[[ $out == *'管理対象の外部MCP serverはない'* ]] || fail '外部MCP serverが無いことを確認しなかった'
[[ $out == *'plannotator-tui は agent から呼べる'* ]] || fail 'plannotator-tui の実行経路を確認しなかった'
[[ $out == *'OK   Brewfile の依存は導入済み'* ]] || fail 'Brewfile の依存を確認しなかった'

out=$(BREW_CHECK_STATE=missing run_doctor) || fail 'Brewfile の依存不足を BAD とした'
[[ $out == *'WARN Brewfile の依存に不足があるか、確認に失敗した'* ]] || fail 'Brewfile の依存不足を警告しなかった'
[[ $out == *'Formula jq needs to be installed.'* ]] || fail '不足している formula 名を表示しなかった'

# Rex の PATH 外 CLI と同梱 CLI を隔離し、設定の優先順位と警告を確かめる。
rex_app="$tmp/Rex Beta.app"
rex_app_cli="$rex_app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
mkdir -p "$tmp/rex-bin" "$tmp/wrong-rex" "${rex_app_cli%/*}" "$tmp/xdg/rex"
cat >"$tmp/rex-bin/rex" <<'EOF'
#!/usr/bin/env bash
if [ "$#" -eq 1 ] && [ "$1" = version ]; then
	printf 'rex 0.1.0-preview.fixture\n'
elif [ "$*" = 'terminfo status' ]; then
	[ "${REX_TERMINFO_READY:-}" = 1 ] && printf 'Ready: a terminal started here is given TERM=xterm-rex.\n'
	exit 0
else
	[ "$#" -eq 4 ] && [ "$1 $2 $3" = 'config check --' ] && [ "$4" = "$REX_EXPECT_CONFIG" ] &&
		[ "$(<"$4")" = 'valid config' ]
fi
EOF
printf '#!/usr/bin/env bash\nprintf "unrelated CLI\\n"\n' >"$tmp/wrong-rex/rex"
chmod +x "$tmp/rex-bin/rex" "$tmp/wrong-rex/rex"
mv "$rex_app" "$tmp/uninstalled-rex"
run_rex_doctor() {
	local rex_bin_dir=$1 rex_config=$2 xdg_config=$3 expected=$4
	REX_APP_PATH="$rex_app" REX_BIN_DIR="$rex_bin_dir" REX_CONFIG="$rex_config" \
		XDG_CONFIG_HOME="$xdg_config" REX_EXPECT_CONFIG="$expected" PATH="$tmp/wrong-rex:$PATH" run_doctor
}

out=$(run_rex_doctor '' '' '' '') || fail 'Rex 未導入を BAD とした'
[[ $out == *'SKIP Rex Beta アプリ（見つからない）'* && $out == *'WARN Rex CLI を確認できない'* ]] || fail '無関係な rex CLI を Rex と判定した'
out=$(run_rex_doctor "$tmp/rex-bin" '' '' '') || fail 'Rex 設定なしを BAD とした'
[[ $out == *'OK   Rex CLI は実行できる'* && $out == *'SKIP Rex 設定（未配置）'* ]] || fail 'PATH 外のRex CLIか未配置の設定を報告しなかった'

printf 'valid config\n' >"$tmp/xdg/rex/init.lua"
out=$(run_rex_doctor "$tmp/rex-bin" '' "$tmp/xdg" "$tmp/xdg/rex/init.lua") || fail 'XDG のRex設定の検査に失敗した'
[[ $out == *'OK   Rex 設定を読み込める'* ]] || fail 'XDG_CONFIG_HOME のRex設定を読まなかった'

mv "$tmp/uninstalled-rex" "$rex_app"
cp "$tmp/rex-bin/rex" "$rex_app_cli"
printf 'valid config\n' >"$tmp/custom rex.lua"
out=$(run_rex_doctor '' "$tmp/custom rex.lua" "$tmp/xdg" "$tmp/custom rex.lua") || fail '同梱Rex CLIでの検査に失敗した'
[[ $out == *'OK   Rex Beta アプリは導入済み'* && $out == *'OK   Rex 設定を読み込める'* ]] || fail '同梱CLIでREX_CONFIGを読まなかった'
printf 'invalid config\n' >"$tmp/custom rex.lua"
out=$(run_rex_doctor '' "$tmp/custom rex.lua" "$tmp/xdg" "$tmp/custom rex.lua") || fail 'Rex 設定のエラーを BAD とした'
[[ $out == *'WARN Rex 設定を読み込めない'* ]] || fail 'Rex 設定のエラーを警告しなかった'
[[ $out == *'WARN Rex の端末定義が無い'* ]] || fail 'Rex の端末定義が無いことを警告しなかった'
out=$(REX_TERMINFO_READY=1 run_rex_doctor '' "$tmp/custom rex.lua" "$tmp/xdg" "$tmp/custom rex.lua") || fail 'Rex の端末定義の確認で BAD とした'
[[ $out == *'OK   Rex の端末定義と SSH の守りは設定済み'* ]] || fail 'Rex の端末定義を確かめなかった'

mkdir -p "$tmp/bad-agents"
printf '%s\n' '---' 'name: bad' 'description: test only' 'tools: read, write' '---' >"$tmp/bad-agents/bad.md"
set +e
out=$(env HOME="$tmp" PI_AGENT_DEFINITIONS_DIR="$tmp/bad-agents" "$doctor_repo/tests/doctor.sh" 2>&1)
status=$?
set -e
[ "$status" -ne 0 ] || fail '書き込み可能な subagent 定義で doctor が成功した'
[[ $out == *'Pi agent定義に読む以外の道具がある'* ]] || fail '書き込み可能なagent定義を報告しなかった'
rm "$tmp/bad-agents/bad.md"

printf '%s\n' '---' 'name: duplicate' 'description: test only' 'tools: read, grep, find, ls, read' '---' >"$tmp/bad-agents/duplicate.md"
set +e
out=$(env HOME="$tmp" PI_AGENT_DEFINITIONS_DIR="$tmp/bad-agents" "$doctor_repo/tests/doctor.sh" 2>&1)
status=$?
set -e
[ "$status" -ne 0 ] || fail '重複した tools 定義で doctor が成功した'
[[ $out == *'Pi agent定義に読む以外の道具がある'* ]] || fail '重複したtools定義を報告しなかった'
rm "$tmp/bad-agents/duplicate.md"

printf '[ui]\nagent_panel_sort = "spaces"\n' >"$tmp/bad-herdr.toml"
set +e
out=$(env HOME="$tmp" HERDR_DOCTOR_CONFIG="$tmp/bad-herdr.toml" "$doctor_repo/tests/doctor.sh" 2>&1)
status=$?
set -e
[ "$status" -ne 0 ] || fail '不十分な Herdr agent 観測設定で doctor が成功した'
[[ $out == *'herdr のthemeまたはagent観測設定が足りない'* ]] || fail '不十分なHerdr themeまたはagent観測設定を報告しなかった'

# herdr の状態取得に失敗しても、最新版だと誤って報告しない。
printf '#!/usr/bin/env bash\nexit 1\n' >"$tmp/unreadable-herdr"
chmod +x "$tmp/unreadable-herdr"
set +e
out=$(env HOME="$tmp" HERDR_BIN="$tmp/unreadable-herdr" "$doctor_repo/tests/doctor.sh" 2>&1)
status=$?
set -e
[ "$status" -eq 0 ] || fail "読めない herdr を doctor が BAD とした: $out"
[[ $out == *'herdr の連携状態を読めない'* ]] || fail '読めない herdr を報告しなかった'
[[ $out != *'herdr の連携は入っている分すべて最新'* ]] || fail '読めない herdr を最新と報告した'
# 提供元の数は選択の自由であり、複数認証を必須にしない。
mkdir -p "$tmp/model-bin"
printf '%s\n' '#!/usr/bin/env bash' \
 'if [ "${1:-}" = --list-models ]; then' \
 '  [ "${MODEL_CATALOG:-ready}" = unreadable ] && exit 1' \
 '  printf "provider model context max-out thinking images\\n"' \
 '  [ "${MODEL_CATALOG:-ready}" != missing ] && printf "alpha model-a 128K 16K yes no\\n"' \
 '  exit 0' \
 'elif [ "${4:-}" = alpha ] && [ "${READY_PROVIDERS:-}" != none ]; then echo ready;' \
 'elif [ "${4:-}" = beta ] && [ "${READY_PROVIDERS:-}" = both ]; then echo ready;' \
 'else echo not_ready; fi' >"$tmp/model-bin/pi"
chmod +x "$tmp/model-bin/pi"
check_providers() {
	local settings=$1 ready=$2 expected=$3
	printf '%s\n' "$settings" >"$tmp/.pi/agent/settings.json"
	out=$(env HOME="$tmp" PATH="$tmp/model-bin:$PATH" READY_PROVIDERS="$ready" "$doctor_repo/tests/doctor.sh" 2>&1)
	[[ $out == *"$expected"* ]] || fail "提供元の判定が違う: $expected"
	[[ $out != *'D-15 は働いていない'* ]] || fail '提供元数を D-15 の必須条件にした'
}
check_providers '{"enabledModels":["alpha/model-a","alpha/model-b"]}' one 'OK   認証済みのモデル提供元を 1 系統確認した'
check_providers '{"defaultProvider":"alpha"}' one 'OK   認証済みのモデル提供元を 1 系統確認した'
check_providers '{"defaultProvider":"alpha","enabledModels":["alpha/model-a","beta/model-b"]}' both 'OK   認証済みのモデル提供元を 2 系統確認した'
check_providers '{"defaultProvider":"alpha"}' none 'WARN 認証済みのモデル提供元を確認できない'
check_default_model() {
	local catalog=$1 expected=$2
	printf '%s\n' '{"defaultProvider":"alpha","defaultModel":"model-a"}' >"$tmp/.pi/agent/settings.json"
	out=$(env HOME="$tmp" PATH="$tmp/model-bin:$PATH" MODEL_CATALOG="$catalog" "$doctor_repo/tests/doctor.sh" 2>&1)
	[[ $out == *"$expected"* ]] || fail "default model の判定が違う: $expected"
}
check_default_model ready 'OK   Pi のdefault provider/modelはcatalogに存在する'
check_default_model missing 'WARN Pi のdefault provider/modelがcatalogに無い'
check_default_model unreadable 'WARN Pi のmodel catalogを読めない'
printf '%s\n' '{"defaultProvider":"alpha","theme":"everforest","packages":["npm:pi-web-access"]}' >"$tmp/.pi/agent/settings.json"
out=$(env -u XDG_DATA_HOME HOME="$tmp" PATH="$tmp/model-bin:$PATH" "$doctor_repo/tests/doctor.sh" 2>&1)
[[ $out == *'管理対象のPi packagesは設定済み'* ]] || fail '管理対象のPi packageを確認しなかった'
[[ $out == *'Piはrepo管理のEverforest themeを使う'* ]] || fail 'PiのEverforest themeを確認しなかった'
[[ $out != *'herdr-codemode'* ]] || fail '退役したherdr-codemodeを診断した'
rm "$tmp/.pi/agent/settings.json"

# canonical root は bare repository を .git から参照する。doctor は bare root や
# 辞書順で先に現れる topic ではなく、canonical layout の main を正本として読まなければならない。
canonical="$tmp/canonical"
canonical_home="$tmp/canonical-home"
git clone --bare "$repo" "$canonical/.bare" >/dev/null 2>&1
printf 'gitdir: ./.bare\n' >"$canonical/.git"
git -C "$canonical" worktree add "$canonical/main" HEAD >/dev/null 2>&1
git -C "$canonical" worktree add "$canonical/a-topic" HEAD >/dev/null 2>&1
# main より辞書順で先に現れる topic worktree 上で、作業中の doctor を実行する。
cp "$repo/tests/doctor.sh" "$canonical/a-topic/tests/doctor.sh"
rm -rf "$canonical/a-topic/lib" && cp -R "$repo/lib" "$canonical/a-topic/lib"
cp "$repo/install.sh" "$canonical/main/install.sh"
rm -rf "$canonical/main/home"
cp -R "$repo/home" "$canonical/main/home"
mkdir -p "$canonical_home"
env HOME="$canonical_home" "$canonical/main/install.sh" >/dev/null

set +e
out=$(env HOME="$canonical_home" "$canonical/a-topic/tests/doctor.sh" 2>&1)
status=$?
set -e
[ "$status" -eq 0 ] || fail "canonical main ではなく bare root または topic を正本にした: $out"
[[ $out == *'agents-md はglobal skillに届いている'* ]] || fail 'canonical main のスキルを確認しなかった'

# canonical .bare root に main が無い場合、doctor は呼び出した topic ではなく、
# 最初の linked worktree を正本として fallback する。
fallback_canonical="$tmp/fallback-canonical"
fallback_home="$tmp/fallback-home"
mkdir "$fallback_canonical"
git clone --bare "$repo" "$fallback_canonical/.bare" >/dev/null 2>&1
printf 'gitdir: ./.bare\n' >"$fallback_canonical/.git"
git -C "$fallback_canonical" worktree add "$fallback_canonical/a-fallback" HEAD >/dev/null 2>&1
git -C "$fallback_canonical" worktree add "$fallback_canonical/z-topic" HEAD >/dev/null 2>&1
[ ! -e "$fallback_canonical/main" ] || fail 'fallback 用 canonical root に main がある'
cp "$repo/tests/doctor.sh" "$fallback_canonical/z-topic/tests/doctor.sh"
rm -rf "$fallback_canonical/z-topic/lib" && cp -R "$repo/lib" "$fallback_canonical/z-topic/lib"
cp "$repo/install.sh" "$fallback_canonical/a-fallback/install.sh"
rm -rf "$fallback_canonical/a-fallback/home"
cp -R "$repo/home" "$fallback_canonical/a-fallback/home"
mkdir -p "$fallback_home"
env HOME="$fallback_home" "$fallback_canonical/a-fallback/install.sh" >/dev/null

set +e
out=$(env HOME="$fallback_home" "$fallback_canonical/z-topic/tests/doctor.sh" 2>&1)
status=$?
set -e
[ "$status" -eq 0 ] || fail "main の無い canonical root で linked worktree へ fallback しなかった: $out"
[[ $out == *'agents-md はglobal skillに届いている'* ]] || fail 'fallback linked worktree のスキルを確認しなかった'
printf 'PASS doctor integration checks\n'
