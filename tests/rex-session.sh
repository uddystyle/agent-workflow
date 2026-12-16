#!/usr/bin/env bash
# Pi の Rex 連携の拡張を、偽の rex と偽の Pi で確かめる。実際の Rex には接続しない。
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(cd -P "$(mktemp -d)" && pwd)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/rex-bin" "$tmp/broken-bin"
cat >"$tmp/rex-bin/rex" <<'EOF'
#!/bin/sh
[ "$*" = "__internal session-start --agent pi" ] || exit 2
printf "You're running in a Rex terminal.\nREX_SESSION=session:fixture\n"
EOF
printf '#!/bin/sh\nexit 1\n' >"$tmp/broken-bin/rex"
chmod +x "$tmp/rex-bin/rex" "$tmp/broken-bin/rex"

EXTENSION="$repo/home/.pi/agent/extensions/rex-session.ts" REX_BIN="$tmp/rex-bin" BROKEN_BIN="$tmp/broken-bin" \
	node --no-warnings - <<'JS'
const assert = require("node:assert/strict");

async function load(env) {
  const saved = { ...process.env };
  for (const key of ["REX_SESSION", "REX_BLOCK", "REX_BIN_DIR"]) delete process.env[key];
  Object.assign(process.env, env);
  const handlers = {};
  const pi = { on: (name, fn) => { handlers[name] = fn; } };
  const mod = await import(`${process.env.EXTENSION}?${Math.random()}`);
  await mod.default(pi);
  const path = process.env.PATH;
  process.env = saved;
  return { handlers, path };
}

(async () => {
  const base = "/usr/bin:/bin";

  // Rex の外では何もしない
  let r = await load({ PATH: base, REX_BIN_DIR: process.env.REX_BIN });
  assert.deepEqual(Object.keys(r.handlers), [], "Rex の外で登録した");
  assert.equal(r.path, base, "Rex の外で PATH を変えた");

  // Rex の中：PATH に足し、案内を <rex> の節に入れる
  r = await load({ PATH: base, REX_SESSION: "session:fixture", REX_BIN_DIR: process.env.REX_BIN });
  assert.equal(r.path, `${process.env.REX_BIN}:${base}`, "REX_BIN_DIR を PATH の先頭に足さなかった");
  const event = { systemPrompt: "base", systemPromptOptions: { sections: {} } };
  assert.equal(r.handlers.before_agent_start(event), undefined);
  assert.match(event.systemPromptOptions.sections.rex, /^You're running in a Rex terminal\./, "案内を節に入れなかった");

  // 節が無いときは、システムプロンプトの末尾に足す
  const fallback = r.handlers.before_agent_start({ systemPrompt: "base" });
  assert.match(fallback.systemPrompt, /^base\n\n<rex>\nYou're running/, "節が無いときに足さなかった");

  // REX_SESSION が無く REX_BLOCK だけでも Rex の中として扱う
  r = await load({ PATH: base, REX_BLOCK: "block:fixture", REX_BIN_DIR: process.env.REX_BIN });
  assert.equal(r.path, `${process.env.REX_BIN}:${base}`, "REX_BLOCK だけのときに PATH に足さなかった");
  assert.equal(typeof r.handlers.before_agent_start, "function", "REX_BLOCK だけのときに登録しなかった");

  // 既に PATH にあれば重ねない
  r = await load({ PATH: `${process.env.REX_BIN}:${base}`, REX_SESSION: "session:fixture", REX_BIN_DIR: process.env.REX_BIN });
  assert.equal(r.path, `${process.env.REX_BIN}:${base}`, "PATH に重ねて足した");

  // CLI が無い・案内が読めないときは何も登録しない
  r = await load({ PATH: base, REX_SESSION: "session:fixture", REX_BIN_DIR: "/nonexistent" });
  assert.deepEqual(Object.keys(r.handlers), [], "CLI が無いのに登録した");
  assert.equal(r.path, base, "CLI が無いのに PATH を変えた");
  r = await load({ PATH: base, REX_SESSION: "session:fixture", REX_BIN_DIR: process.env.BROKEN_BIN });
  assert.deepEqual(Object.keys(r.handlers), [], "案内が読めないのに登録した");
})().catch((error) => { console.error(`FAIL ${error.message}`); process.exit(1); });
JS
printf 'PASS rex-session extension\n'
