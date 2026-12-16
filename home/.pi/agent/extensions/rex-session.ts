// Rex の端末で動く Pi に、Claude Code・Codex の Rex フック（rex skill setup）と同じ
// セッション開始の案内を渡し、Rex の CLI を PATH に足す。Pi はフック非対応なので拡張で埋める。
// Rex の外（REX_SESSION も REX_BLOCK も無い）では何もしない。今の Rex は REX_SESSION を渡さず REX_BLOCK だけを渡すことがある。
import { execFile } from "node:child_process";
import { accessSync, constants } from "node:fs";
import { delimiter, join } from "node:path";

/** システムプロンプトの節の名（<rex>…</rex> で包まれる）。 */
const REX_PROMPT_SECTION = "rex";
const REX_SESSION_START_TIMEOUT_MS = 5000;
const REX_SESSION_START_MAX_CHARS = 8000;

/** Rex の CLI の置き場 REX_BIN_DIR を PATH の先頭に足し、CLI のパスを返す。使えなければ undefined。 */
export function addRexBinDirToPath(env: NodeJS.ProcessEnv = process.env): string | undefined {
  const dir = env.REX_BIN_DIR;
  if (!dir) return undefined;
  const cli = join(dir, "rex");
  try {
    accessSync(cli, constants.X_OK);
  } catch {
    return undefined;
  }
  const entries = (env.PATH ?? "").split(delimiter).filter(Boolean);
  if (!entries.includes(dir)) env.PATH = [dir, ...entries].join(delimiter);
  return cli;
}

/** Rex のセッション開始の案内（rex __internal session-start）を読む。読めなければ undefined。 */
export function readRexSessionStartGuide(cli: string): Promise<string | undefined> {
  return new Promise((resolve) => {
    execFile(
      cli,
      ["__internal", "session-start", "--agent", "pi"],
      { timeout: REX_SESSION_START_TIMEOUT_MS, maxBuffer: 64 * 1024 },
      (error, stdout) => {
        const guide = error ? "" : String(stdout).trim();
        resolve(guide !== "" && guide.length <= REX_SESSION_START_MAX_CHARS ? guide : undefined);
      },
    );
  });
}

export default async function rexSession(pi: any) {
  if (!process.env.REX_SESSION && !process.env.REX_BLOCK) return;
  const cli = addRexBinDirToPath();
  if (!cli) return;
  const guide = await readRexSessionStartGuide(cli);
  if (!guide) return;

  pi.on("before_agent_start", (event: any) => {
    const sections = event?.systemPromptOptions?.sections;
    if (sections && typeof sections === "object") {
      sections[REX_PROMPT_SECTION] = guide;
      return undefined;
    }
    return { systemPrompt: `${event.systemPrompt}\n\n<${REX_PROMPT_SECTION}>\n${guide}\n</${REX_PROMPT_SECTION}>` };
  });
}
