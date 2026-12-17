#!/usr/bin/env bash
# rex-run-close-on-success を偽の rex で確かめる。実際の Rex にはタブを開かない。
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(cd -P "$(mktemp -d)" && pwd)
trap 'rm -rf "$tmp"' EXIT
fail() { printf 'FAIL %s\n' "$*" >&2; exit 1; }
script="$repo/home/.pi/agent/bin/rex-run-close-on-success"

mkdir "$tmp/bin"
cat >"$tmp/bin/rex" <<'REX'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$CALL_LOG"
case "$1" in
run)
	printf '{"window_id":"window:0a1b"}\n'
	exit "${REX_RUN_STATUS:-0}"
	;;
esac
REX
chmod +x "$tmp/bin/rex"
export PATH="$tmp/bin:$PATH" CALL_LOG="$tmp/calls"

run() { env REX_SESSION=s1 "$script" "$@" >/dev/null 2>&1; }

: >"$CALL_LOG"
run build -- true || fail '成功した実行を失敗とした'
grep -qx 'run -s s1 --label build --keep-open --focus=false --json --wait -- true' "$CALL_LOG" || fail 'rex run の引数が違う'
grep -qx 'window close -s s1 window:0a1b' "$CALL_LOG" || fail '成功したタブを閉じなかった'

: >"$CALL_LOG"
set +e; env REX_RUN_STATUS=3 REX_SESSION=s1 "$script" build -- false >/dev/null 2>&1; status=$?; set -e
[ "$status" -eq 3 ] || fail "失敗の終了コードを返さなかった: $status"
! grep -q '^window close' "$CALL_LOG" || fail '失敗したタブを閉じた'

: >"$CALL_LOG"
env -u REX_SESSION REX_BLOCK=b1 "$script" build -- true >/dev/null 2>&1 || fail 'REX_BLOCK だけの実行を失敗とした'
grep -qx 'run -s b1 --label build --keep-open --focus=false --json --wait -- true' "$CALL_LOG" || fail 'REX_BLOCK でセッションを指さなかった'
grep -qx 'window close -s b1 window:0a1b' "$CALL_LOG" || fail 'REX_BLOCK だけのときタブを閉じなかった'

set +e; env -u REX_SESSION -u REX_BLOCK "$script" build -- true >/dev/null 2>&1; status=$?; set -e
[ "$status" -ne 0 ] || fail 'Rex の外で成功した'
set +e; env REX_SESSION=s1 "$script" build true >/dev/null 2>&1; status=$?; set -e
[ "$status" -eq 2 ] || fail '引数の誤りを拒まなかった'
printf 'PASS rex-run-close-on-success\n'
