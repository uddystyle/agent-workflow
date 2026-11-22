# Rex の CLI を探す（dot と tests/doctor.sh が source する）。
# REX_BIN_DIR → PATH → Rex サーバー同梱 → アプリ同梱 の順に、`rex version` が `rex <数字>` を返すものだけを採る。
# Rex のタブの外（Herdr など）では REX_BIN_DIR も PATH も無いので、同梱の場所まで見る。

# 見つかれば REX_CLI にパスを入れて 0 を返す。実行ファイルはあったが Rex と確かめられなければ
# REX_CLI_UNVERIFIED=yes にして 1 を返す。アプリの場所は REX_APP_PATH で替えられる（検査用）。
find_rex_cli() {
	local app="${REX_APP_PATH:-/Applications/Rex Beta.app}" candidate version
	local server_cli="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
	local app_cli="$app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
	REX_CLI=
	REX_CLI_UNVERIFIED=no
	for candidate in "${REX_BIN_DIR:+$REX_BIN_DIR/rex}" "$(type -P rex || true)" "$server_cli" "$app_cli"; do
		[ -n "$candidate" ] && [ -f "$candidate" ] && [ -x "$candidate" ] || continue
		REX_CLI_UNVERIFIED=yes
		if version=$("$candidate" version 2>/dev/null) && [[ $version == 'rex '[0-9]* ]]; then
			REX_CLI=$candidate
			REX_CLI_UNVERIFIED=no
			return 0
		fi
	done
	return 1
}
