// 道具の出力（bash・Codemode・rex capture など）に含まれる秘密の形をした値を、モデルへ渡す前に伏せる。
// secret-scan は書き出す引数を、pi-cloak は read の .env などを守る。ここはそれ以外の出力を守る。
// 秘密の形は secret-scan と同じ表（secret-scan/secret-patterns）を正本にする。表が読めなければ出力ごと伏せる。
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const SECRET_PATTERNS_PATH = fileURLToPath(new URL("./secret-scan/secret-patterns", import.meta.url));
const BASE64URL = /[A-Za-z0-9_-]/;

type SecretPatternRow = { label: string; kind: "prefix" | "assignment"; pattern: string; minLen: number };
type SecretPatternTable = { rows: SecretPatternRow[] } | { error: string };

/** secret-patterns の表を読む（secret-scan.sh と同じ4つ組の形）。壊れていれば error を返す。 */
export function readSecretPatternTable(text: string): SecretPatternTable {
  const rows: SecretPatternRow[] = [];
  for (const raw of text.split("\n")) {
    const line = raw.split("#", 1)[0].trim();
    if (!line) continue;
    const parts = line.split(/\s+/);
    const minLen = Number(parts[3]);
    if (parts.length !== 4 || (parts[1] !== "prefix" && parts[1] !== "assignment") || !Number.isInteger(minLen)) {
      return { error: "秘密の表の形が壊れている" };
    }
    rows.push({ label: parts[0], kind: parts[1], pattern: parts[2], minLen });
  }
  return rows.length ? { rows } : { error: "秘密の表が空である" };
}

function runLength(text: string, start: number, isValueChar: (ch: string) => boolean): number {
  let n = 0;
  while (start + n < text.length && isValueChar(text[start + n])) n++;
  return n;
}

/** 秘密の形をした値を `<伏せた:label>` に置き換える。前置詞や代入先の名前は残す。 */
export function redactSecretValues(text: string, rows: SecretPatternRow[]): { text: string; labels: string[] } {
  const spans: { start: number; end: number; label: string }[] = [];
  for (const row of rows) {
    for (let i = text.indexOf(row.pattern); i >= 0; i = text.indexOf(row.pattern, i + 1)) {
      let j = i + row.pattern.length;
      if (row.kind === "assignment") {
        while (j < text.length && (text[j] === " " || text[j] === "\t")) j++;
        if (j >= text.length || (text[j] !== "=" && text[j] !== ":")) continue;
        j++;
        while (j < text.length && (text[j] === " " || text[j] === "\t")) j++;
      }
      const length = row.kind === "prefix"
        ? runLength(text, j, (ch) => BASE64URL.test(ch))
        : runLength(text, j, (ch) => !/\s/.test(ch));
      if (length >= row.minLen) spans.push({ start: j, end: j + length, label: row.label });
    }
  }
  if (!spans.length) return { text, labels: [] };
  spans.sort((a, b) => a.start - b.start || b.end - a.end);
  let out = "";
  let cursor = 0;
  const labels = new Set<string>();
  for (const span of spans) {
    if (span.start < cursor) continue;
    out += `${text.slice(cursor, span.start)}<伏せた:${span.label}>`;
    cursor = span.end;
    labels.add(span.label);
  }
  return { text: out + text.slice(cursor), labels: [...labels] };
}

function redactDeep(value: unknown, redact: (text: string) => string): unknown {
  if (typeof value === "string") return redact(value);
  if (Array.isArray(value)) return value.map((item) => redactDeep(item, redact));
  if (value !== null && typeof value === "object") {
    return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, redactDeep(item, redact)]));
  }
  return value;
}

export default function (pi: any) {
  let table: SecretPatternTable;
  try {
    table = readSecretPatternTable(readFileSync(SECRET_PATTERNS_PATH, "utf8"));
  } catch {
    table = { error: "秘密の表が読めない" };
  }

  pi.on("tool_result", async (event: any) => {
    if (!Array.isArray(event.content)) return undefined;
    if ("error" in table) {
      return {
        content: [{ type: "text", text: `${table.error}ため、道具の出力を伏せた。home/.pi/agent/extensions/secret-scan/secret-patterns を確かめる` }],
        details: {},
        isError: true,
      };
    }
    const rows = table.rows;
    const found = new Set<string>();
    const redact = (text: string) => {
      const result = redactSecretValues(text, rows);
      result.labels.forEach((label) => found.add(label));
      return result.text;
    };
    // 画像の base64 は偶然 `eyJ` などに当たるので、文字の塊だけを伏せる。
    const content = event.content.map((block: any) =>
      block?.type === "text" && typeof block.text === "string" ? { ...block, text: redact(block.text) } : block);
    const structuredContent = event.structuredContent === undefined ? undefined : redactDeep(event.structuredContent, redact);
    const details = event.details === undefined ? undefined : redactDeep(event.details, redact);
    if (!found.size) return undefined;
    content.push({ type: "text", text: `（秘密の形をした値を伏せた：${[...found].join("・")}）` });
    return { content, structuredContent, details };
  });
}
