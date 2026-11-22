#!/usr/bin/env bash
# 道具の出力の秘密を伏せる拡張を、偽の値と偽の Pi で確かめる。
#
# ⚠️ ここに置く鍵はすべて偽物である。鍵の形をした文字列を連続して置かず、組み立ててから使う。
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(cd -P "$(mktemp -d)" && pwd)
trap 'rm -rf "$tmp"' EXIT

# 表が読めない形を確かめるため、拡張だけを表の無い置き場へ写す。
mkdir -p "$tmp/no-table"
cp "$repo/home/.pi/agent/extensions/secret-output-redact.ts" "$tmp/no-table/"

EXTENSION="$repo/home/.pi/agent/extensions/secret-output-redact.ts" NO_TABLE="$tmp/no-table/secret-output-redact.ts" \
	node --no-warnings - <<'JS'
const assert = require("node:assert/strict");

async function handler(path) {
  const handlers = {};
  const mod = await import(`${path}?${Math.random()}`);
  mod.default({ on: (name, fn) => { handlers[name] = fn; } });
  return handlers.tool_result;
}

const stripe = ["sk", "live", "51AbCdEfGhIjKlMnOpQrStUvWxYz"].join("_");
const jwt = ["ey", "JhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9AbCdEfGhIjKlMnOp"].join("");
const assigned = "A".repeat(48);

(async () => {
  const onResult = await handler(process.env.EXTENSION);

  // 秘密が無ければ変えない
  assert.equal(await onResult({ toolName: "bash", content: [{ type: "text", text: "ok sk_live_ と書いただけ" }] }), undefined);

  // bash の出力：前置詞の値・代入の値・JWT を伏せ、名前は残し、伏せたことを添える
  const text = `key=${stripe}\nSTRIPE_SECRET_KEY = ${assigned}\ntoken ${jwt}\n`;
  const result = await onResult({
    toolName: "bash",
    content: [{ type: "text", text }, { type: "image", data: `${jwt}xx`, mimeType: "image/png" }],
    structuredContent: { output: text, exit_code: 0 },
    details: { fullOutput: text },
  });
  const out = result.content[0].text;
  for (const secret of [stripe.slice(8), assigned, jwt.slice(3)]) {
    assert.ok(!out.includes(secret), "content に値が残った");
    assert.ok(!JSON.stringify(result.structuredContent).includes(secret), "structuredContent に値が残った");
    assert.ok(!JSON.stringify(result.details).includes(secret), "details に値が残った");
  }
  assert.match(out, /key=sk_live_<伏せた:stripe_secret>/);
  assert.match(out, /STRIPE_SECRET_KEY = <伏せた:assign_stripe>/);
  assert.equal(result.content[1].data, `${jwt}xx`, "画像の base64 を書き換えた");
  assert.match(result.content.at(-1).text, /^（秘密の形をした値を伏せた：/);
  assert.equal(result.structuredContent.exit_code, 0);

  // 表が読めなければ出力ごと伏せる
  const noTable = await handler(process.env.NO_TABLE);
  const closed = await noTable({ toolName: "bash", content: [{ type: "text", text: "anything" }] });
  assert.equal(closed.isError, true);
  assert.match(closed.content[0].text, /道具の出力を伏せた/);
  assert.equal(closed.content.length, 1);
})().catch((error) => { console.error(`FAIL ${error.message}`); process.exit(1); });
JS
printf 'PASS secret-output-redact extension\n'
