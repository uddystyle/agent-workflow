#!/usr/bin/env bash
# いまのマシンが想定どおりかを言う。
#
# 🔴 読むだけで、何も書かない。だから本物の置き場に対してそのまま走らせてよい。
#    install.sh（書く側）とは役割が違う——あちらは道具が正しいか、こちらは現場が想定どおりか。
#
# 道具が入っていない項目は飛ばす。入れていないことは異常ではない。
set -uo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

# 🔴 worktree から走らせても、見るのは実際に張った本体である。
# canonical layout では bare root と同じ階層の main が正本である。worktree list の
# 順序は topic の名前で変わるため、main が無いときだけ最初の linked worktree へ fallback する。
canonical_bare=$(git -C "$repo" worktree list --porcelain 2>/dev/null | awk '
	BEGIN { RS=""; FS="\n" }
	$2 == "bare" { sub(/^worktree /, "", $1); print $1; exit }
')
canonical_main="${canonical_bare:+$(dirname "$canonical_bare")/main}"
if [ -n "$canonical_main" ] && [ -d "$canonical_main" ]; then
	repo=$canonical_main
else
	main_worktree=$(git -C "$repo" worktree list --porcelain 2>/dev/null | awk '
		BEGIN { RS=""; FS="\n" }
		$2 != "bare" { sub(/^worktree /, "", $1); print $1; exit }
	')
	[ -n "$main_worktree" ] && [ -d "$main_worktree" ] && repo=$main_worktree
fi
agents="$HOME/.agents/skills"

ok_count=0
warn_count=0
bad_count=0

ok() {
	printf 'OK   %s\n' "$*"
	ok_count=$((ok_count + 1))
}
warn() {
	printf 'WARN %s\n' "$*"
	warn_count=$((warn_count + 1))
}
bad() {
	printf 'BAD  %s\n' "$*" >&2
	bad_count=$((bad_count + 1))
}
skip() { printf 'SKIP %s\n' "$*"; }

# symlink をたどった実体の絶対パスを返す。たどれなければ空。
resolve() {
	local link=$1 target
	target=$(readlink "$link" 2>/dev/null) || return 0
	case "$target" in
	/*) ;;
	*) target="$(cd -P "$(dirname "$link")" 2>/dev/null && pwd)/$target" ;;
	esac
	[ -e "$target" ] || return 0
	printf '%s' "$(cd -P "$(dirname "$target")" && pwd)/$(basename "$target")"
}

# 1. skill の唯一の正本が Stow を通じて global discovery path に届いているか（D-13）
for src in "$repo"/home/.agents/skills/*/; do
	[ -d "$src" ] || continue
	name=$(basename "$src")
	if [ -f "$agents/$name/SKILL.md" ] && [ "$(resolve "$agents/$name/SKILL.md")" = "${src%/}/SKILL.md" ]; then
		ok "$name はglobal skillに届いている"
	else
		bad "$name がglobal skillに無い。./install.sh を走らせる"
	fi
done

# 2. 設定が repo を指しているか（D-11）
if [ -d "$repo/home" ]; then
	while IFS= read -r f; do
		rel=${f#"$repo"/home/}
		# Rex は任意配信。後段で実際に使われる設定を診断する。
		[[ $rel != .config/rex/* ]] || continue
		dest="$HOME/$rel"
		if [ ! -e "$dest" ]; then
			bad "$rel が張られていない。./install.sh を走らせる"
		elif [ ! -L "$dest" ]; then
			bad "$rel が実体になっている。repo の変更が届かない"
		elif [ "$(resolve "$dest")" = "$f" ]; then
			ok "$rel は repo を指している"
		else
			bad "$rel がよそを指している"
		fi
	done < <(find "$repo/home" -type f)
fi

# 3. Herdr の agent 観測に必要な表示と通知が有効か。
# 設定の存在だけでなく、日常運用で使う値まで見る。
herdr_config="${HERDR_DOCTOR_CONFIG:-$HOME/.config/herdr/config.toml}"
if HERDR_CONFIG="$herdr_config" python3 - <<'PY'
import os, re, sys

def required_values(path):
    section = ""
    values = {}
    with open(path, encoding="utf-8") as file:
        for raw in file:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("[") and line.endswith("]"):
                section = line[1:-1]
                continue
            match = re.match(r'([A-Za-z0-9_]+)\s*=\s*(?:"([^"]*)"|(true|false))', line)
            if match and section in {"keys", "theme", "theme.custom", "ui", "ui.toast"}:
                values[(section, match.group(1))] = match.group(2) or match.group(3)
    return values

try:
    values = required_values(os.environ["HERDR_CONFIG"])
    assert values[("keys", "navigate_workspace_down")] == "ctrl+j"
    assert values[("keys", "navigate_workspace_up")] == "ctrl+k"
    assert values[("keys", "next_agent")] == "prefix+ctrl+j"
    assert values[("keys", "previous_agent")] == "prefix+ctrl+k"
    assert values[("theme", "name")] == "terminal"
    assert ("theme.custom", "sidebar_bg") not in values
    assert values[("theme.custom", "active_row_bg")] == "reset"
    assert values[("theme.custom", "selection_bg")] == "#4c3743"
    assert ("theme.custom", "panel_bg") not in values
    assert values[("theme.custom", "text")] == "#d3c6aa"
    assert values[("theme.custom", "accent")] == "#a7c080"
    assert values[("theme.custom", "surface0")] == "#1e2326"
    assert values[("theme.custom", "surface1")] == "#374145"
    assert values[("theme.custom", "surface_dim")] == "#15191b"
    assert values[("theme.custom", "overlay0")] == "#7a8478"
    assert values[("theme.custom", "overlay1")] == "#859289"
    assert values[("theme.custom", "subtext0")] == "#9da9a0"
    assert values[("theme.custom", "mauve")] == "#d699b6"
    assert values[("theme.custom", "green")] == "#a7c080"
    assert values[("theme.custom", "yellow")] == "#dbbc7f"
    assert values[("theme.custom", "red")] == "#e67e80"
    assert values[("theme.custom", "blue")] == "#7fbbb3"
    assert values[("theme.custom", "teal")] == "#83c092"
    assert values[("theme.custom", "peach")] == "#e69875"
    assert values[("ui", "pane_borders")] == "auto"
    assert values[("ui", "pane_outer_borders")] == "true"
    assert values[("ui", "pane_gaps")] == "true"
    assert values[("ui", "agent_panel_sort")] == "priority"
    assert values[("ui", "status_indicators")] == "symbols"
    assert values[("ui.toast", "delivery")] == "herdr"
except Exception:
    sys.exit(1)
PY
then
	ok "herdr はEverforest配色と注意順・状態記号・画面内 toastでagentを観測する"
else
	bad "herdr のthemeまたはagent観測設定が足りない。Everforest配色、agent_panel_sort=priority、status_indicators=symbols、ui.toast.delivery=herdrを設定する"
fi

# 4. repoが配るPi agent定義は、読む道具だけに限る。
agent_definitions="${PI_AGENT_DEFINITIONS_DIR:-$repo/home/.pi/agent/agents}"
if PI_AGENT_DEFINITIONS_DIR="$agent_definitions" python3 - <<'PY'
import os, pathlib, re, sys

allowed = {"read", "grep", "find", "ls"}
try:
    files = sorted(pathlib.Path(os.environ["PI_AGENT_DEFINITIONS_DIR"]).glob("*.md"))
    if not files:
        raise ValueError("no definitions")
    for path in files:
        text = path.read_text(encoding="utf-8")
        match = re.match(r"^---\n(.*?)\n---\n", text, re.DOTALL)
        if not match:
            raise ValueError(path.name)
        tools = re.search(r"^tools:\s*(.+)$", match.group(1), re.MULTILINE)
        if not tools:
            raise ValueError(path.name)
        names = [name.strip() for name in tools.group(1).split(",")]
        if len(names) != len(set(names)) or set(names) != allowed:
            raise ValueError(path.name)
except Exception:
    sys.exit(1)
PY
then
	ok "Pi agent定義は読む道具だけを持つ"
else
	bad "Pi agent定義に読む以外の道具がある。read/grep/find/lsに限る"
fi

# 5. 外部MCP serverを管理対象へ戻していないか。
mcp_config="$HOME/.pi/agent/mcp.json"
if MCP_CONFIG="$mcp_config" python3 - <<'PY'
import json, os, pathlib, sys
try:
    config = json.loads(pathlib.Path(os.environ["MCP_CONFIG"]).read_text())
    settings = config["settings"]
    assert settings["mcpFooterStatus"] == "compact"
    assert settings["hostConfigDiscovery"] == "off"
    assert settings["scriptMode"] is False
    assert settings["sampling"] is False
    assert settings["elicitation"] is False
    assert settings["autoAuth"] is False
    assert config["mcpServers"] == {}
except Exception:
    sys.exit(1)
PY
then
	ok "管理対象の外部MCP serverはない"
else
	bad "外部MCP serverが設定されているか、MCPの安全側設定が足りない"
fi

# 6. 管理下の置き場に、切れた symlink が無いか
broken=0
for dir in "$agents"; do
	[ -d "$dir" ] || continue
	while IFS= read -r link; do
		[ -e "$link" ] || {
			bad "切れた symlink: $link"
			broken=$((broken + 1))
		}
	done < <(find "$dir" -maxdepth 1 -type l)
done
[ "$broken" -eq 0 ] && ok "管理下の置き場に切れた symlink は無い"

# 7. 道具の連携フックが本体の版に追いついているか
herdr_cmd="${HERDR_BIN:-herdr}"
if command -v "$herdr_cmd" >/dev/null 2>&1; then
	if integration_status=$("$herdr_cmd" integration status 2>&1); then
		outdated=$(printf '%s\n' "$integration_status" | grep -c 'outdated' || true)
		if [ "$outdated" -eq 0 ]; then
			ok "herdr の連携は入っている分すべて最新"
		else
			warn "herdr の連携が $outdated 件古い。herdr integration status で見る"
		fi
	else
		warn "herdr の連携状態を読めない。herdr integration status を直接実行して見る"
	fi
else
	skip "herdr（入っていない）"
fi

# 8. 設定された提供元のうち、認証済みを1つ以上確認できるか。
#    D-15 は観点とモデルの選択を分ける方針であり、複数提供元の認証は必須ではない。
if command -v pi >/dev/null 2>&1 && [ -r "$HOME/.pi/agent/settings.json" ]; then
	ready=0
	while IFS= read -r provider; do
		[ -n "$provider" ] || continue
		if [ "$(pi auth check --provider "$provider" 2>/dev/null)" = ready ]; then
			ready=$((ready + 1))
		fi
	done < <(python3 -c "
import json,os
d=json.load(open(os.path.expanduser('~/.pi/agent/settings.json')))
providers={m.split('/')[0] for m in d.get('enabledModels',[]) if isinstance(m,str) and '/' in m}
default=d.get('defaultProvider')
if isinstance(default,str) and default:
    providers.add(default)
print('\n'.join(sorted(providers)))
" 2>/dev/null)
	if [ "$ready" -ge 1 ]; then
		ok "認証済みのモデル提供元を $ready 系統確認した"
	else
		warn "認証済みのモデル提供元を確認できない。Pi のモデル設定と認証状態を確認する"
	fi
else
	skip "pi（入っていない）"
fi

# 9. default provider/modelが、Piの利用可能model一覧に存在するか。
#    inference requestや認証操作はせず、pi --list-modelsだけを読む。
pi_settings="$HOME/.pi/agent/settings.json"
if command -v pi >/dev/null 2>&1 && [ -r "$pi_settings" ]; then
	defaults=$(PI_SETTINGS_FILE="$pi_settings" python3 - <<'PY' 2>/dev/null
import json, os, pathlib
settings = json.loads(pathlib.Path(os.environ["PI_SETTINGS_FILE"]).read_text())
provider = settings.get("defaultProvider")
model = settings.get("defaultModel")
if not provider and not model:
    print("unset")
elif not isinstance(provider, str) or not provider or not isinstance(model, str) or not model:
    print("incomplete")
else:
    print("configured")
    print(provider)
    print(model)
PY
) || defaults=unreadable
	default_state=${defaults%%$'\n'*}
	case "$default_state" in
	configured)
		default_provider=$(printf '%s\n' "$defaults" | sed -n '2p')
		default_model=$(printf '%s\n' "$defaults" | sed -n '3p')
		if model_catalog=$(pi --list-models 2>/dev/null); then
			if DEFAULT_PROVIDER="$default_provider" DEFAULT_MODEL="$default_model" python3 -c '
import os, sys
provider, model = os.environ["DEFAULT_PROVIDER"], os.environ["DEFAULT_MODEL"]
for line in sys.stdin:
    fields = line.split()
    if len(fields) >= 2 and fields[0] == provider and fields[1] == model:
        sys.exit(0)
sys.exit(1)
' <<<"$model_catalog"
			then
				ok "Pi のdefault provider/modelはcatalogに存在する"
			else
				warn "Pi のdefault provider/modelがcatalogに無い。Pi のモデル設定を確認する"
			fi
		else
			warn "Pi のmodel catalogを読めない。pi --list-modelsを直接実行して確認する"
		fi
		;;
	incomplete)
		warn "Pi のdefault provider/model設定が片方だけになっている"
		;;
	unset)
		skip "Pi default provider/model（未設定）"
		;;
	*)
		warn "Pi のdefault provider/model設定を読めない"
		;;
	esac
else
	skip "Pi default provider/model（piまたはsettingsが無い）"
fi

# 10. 管理対象のPi packagesがsettingsへ入っているか。
pi_packages="$repo/packages/pi-packages.txt"
pi_settings="$HOME/.pi/agent/settings.json"
if command -v pi >/dev/null 2>&1 && [ -r "$pi_settings" ] && [ -r "$pi_packages" ]; then
	if PI_PACKAGES_FILE="$pi_packages" PI_SETTINGS_FILE="$pi_settings" python3 - <<'PY'
import json, os, pathlib, sys
required = {
    line.split("#", 1)[0].strip()
    for line in pathlib.Path(os.environ["PI_PACKAGES_FILE"]).read_text().splitlines()
    if line.split("#", 1)[0].strip()
}
try:
    values = json.loads(pathlib.Path(os.environ["PI_SETTINGS_FILE"]).read_text()).get("packages", [])
except (OSError, ValueError):
    sys.exit(1)
configured = {
    value if isinstance(value, str) else value.get("source") if isinstance(value, dict) else None
    for value in values
}
sys.exit(0 if required <= configured else 1)
PY
	then
		ok "管理対象のPi packagesは設定済み"
	else
		warn "管理対象のPi packageが不足している。./dot initで導入する"
	fi
else
	skip "Pi package設定（pi、settings、またはmanifestが無い）"
fi

# 11. Piがrepo管理のEverforest themeを選んでいるか。
pi_theme="$HOME/.pi/agent/themes/everforest.json"
if [ -r "$pi_settings" ] && [ -r "$pi_theme" ]; then
	if PI_SETTINGS_FILE="$pi_settings" PI_THEME_FILE="$pi_theme" python3 - <<'PY'
import json, os, pathlib, sys
try:
    settings = json.loads(pathlib.Path(os.environ["PI_SETTINGS_FILE"]).read_text())
    theme = json.loads(pathlib.Path(os.environ["PI_THEME_FILE"]).read_text())
    valid = (
        settings.get("theme") == "everforest"
        and theme.get("name") == "everforest"
        and theme.get("colors", {}).get("accent") == "green"
        and theme.get("colors", {}).get("toolPendingBg") == "toolPendingBg"
        and theme.get("colors", {}).get("toolOutput") == "grey2"
        and theme.get("vars", {}).get("bg0", "").lower() == "#2d353b"
        and theme.get("vars", {}).get("green", "").lower() == "#a7c080"
        and theme.get("vars", {}).get("toolSuccessBg", "").lower() == "#232a2e"
        and theme.get("vars", {}).get("toolErrorBg", "").lower() == "#3a2e31"
    )
except (OSError, ValueError):
    valid = False
sys.exit(0 if valid else 1)
PY
	then
		ok "Piはrepo管理のEverforest themeを使う"
	else
		warn "PiのEverforest themeまたはsettingsが一致しない。themeをeverforestにする"
	fi
else
	skip "Pi Everforest theme（themeまたはsettingsが無い）"
fi

# 12. ローカルの main が origin より先行していないか
#    🔴 worktree は origin から分岐する。溜めると古い土台で作業が始まる。
if git -C "$repo" rev-parse --verify origin/main >/dev/null 2>&1; then
	ahead=$(git -C "$repo" rev-list --count origin/main..main 2>/dev/null || echo 0)
	if [ "$ahead" -eq 0 ]; then
		ok "main は origin と揃っている"
	else
		warn "main が origin より $ahead コミット先行。worktree が古い土台で始まる"
	fi
else
	skip "origin/main（まだ無い）"
fi

# 13. document review skill が呼ぶ standalone command があるか
#     Herdr plugin 内の binary は PATH に出ないため、skill だけ届いてもreviewを開始できない。
plannotator_bin="${PLANNOTATOR_TUI_BIN:-}"
if [ -n "$plannotator_bin" ]; then
	if [ -x "$plannotator_bin" ]; then
		ok "plannotator-tui は agent から呼べる"
	else
		bad "plannotator-tui を実行できない。./dot init を行う"
	fi
elif command -v plannotator-tui >/dev/null 2>&1; then
	ok "plannotator-tui は agent から呼べる"
else
	bad "plannotator-tui を実行できない。./dot init を行う"
fi

# 14. Brewfile の依存が導入済みか。古い版も導入済みとして扱う。
brewfile="$repo/packages/Brewfile"
if command -v brew >/dev/null 2>&1; then
	if brew_check=$(HOMEBREW_NO_AUTO_UPDATE=1 brew bundle check --no-upgrade --verbose --file="$brewfile" 2>&1); then
		ok "Brewfile の依存は導入済み"
	else
		warn "Brewfile の依存に不足があるか、確認に失敗した"
		[ -z "$brew_check" ] || printf '%s\n' "$brew_check"
	fi
else
	skip "Brewfile の依存（brew が無い）"
fi

# 15. Rex は任意。config check は CLI 内で読み込むだけで reload はしない。
# CLI の探し方は dot と共有する。canonical root の正本ではなく、このスクリプトの隣の lib を読む。
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/rex-cli.sh"
rex_app="${REX_APP_PATH:-/Applications/Rex Beta.app}"
find_rex_cli || true
rex_cli=$REX_CLI
if [ -d "$rex_app" ]; then
	ok "Rex Beta アプリは導入済み"
else
	skip "Rex Beta アプリ（見つからない）"
fi
if [ -n "$rex_cli" ]; then
	ok "Rex CLI は実行できる"
elif [ "$REX_CLI_UNVERIFIED" = yes ] || [ -d "$rex_app" ]; then
	warn "Rex CLI を確認できない。Rex の CLI 配置を確認する"
else
	skip "Rex CLI（見つからない）"
fi

rex_config="${REX_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/rex/init.lua}"
if [ ! -e "$rex_config" ] && [ ! -L "$rex_config" ]; then
	if [ -n "${REX_CONFIG:-}" ]; then
		warn "REX_CONFIG が指定した Rex 設定が見つからない"
	else
		skip "Rex 設定（未配置）"
	fi
elif [ ! -f "$rex_config" ] || [ ! -r "$rex_config" ]; then
	warn "Rex 設定を読めない。init.lua の配置を確認する"
elif [ -z "$rex_cli" ]; then
	skip "Rex 設定の検査（CLI が無い）"
elif "$rex_cli" config check -- "$rex_config" >/dev/null 2>&1; then
	ok "Rex 設定を読み込める"
else
	warn "Rex 設定を読み込めない。rex config check で確認する"
fi

# 16. Rex の端末定義（xterm-rex と SSH の守り）。rex terminfo status は読むだけ。
#     動いている Rex サーバーは起動時の環境で TERM を決めるので、設定後の初回は Rex の再起動で効く。
if [ -z "$rex_cli" ]; then
	skip "Rex の端末定義（CLI が無い）"
elif "$rex_cli" terminfo status 2>/dev/null | grep -q '^Ready:'; then
	ok "Rex の端末定義と SSH の守りは設定済み"
else
	warn "Rex の端末定義が無い。DOT_WITH_REX=1 ./dot stow で設定する"
fi

printf '\n通った %s / 気になる %s / 壊れている %s\n' "$ok_count" "$warn_count" "$bad_count"
exit $((bad_count > 0 ? 1 : 0))
