# agent-workflow

エージェントと開発するための、マシンごとの道具立て。

Herdr の pane で Pi を立ち上げ、Codex と必要な拡張を選んで使える状態を目指す。

## 何を置くか

| 置き場                     | 中身                                                       |
| -------------------------- | ---------------------------------------------------------- |
| `home/.agents/skills/`     | 動詞ごとの共有skill。Stowで `~/.agents/skills/` へ置く |
| `home/`                    | マシンの設定。`~` と同じ形の木。stow で張る                |
| `home/.pi/agent/extensions/` | Pi の拡張。秘密スキャンを含む |
| `home/.pi/agent/themes/` | Piのthemeと外部source・license記録 |
| `home/.pi/agent/keybindings.json` | Pi標準selectorの追加keybinding |
| `home/.pi/agent/mcp.json` | PiのMCP安全設定（管理対象serverなし） |
| `packages/pi-packages.txt` | 全環境へ導入するPi package |

スキルの正本は `home/.agents/skills/` で、Stow後は `~/.agents/skills/` にある。Pi はこのglobal skill pathを直接読む。

**プロジェクトの中には何も置かない。** 例外は各 repo の `AGENTS.md` 1枚だけで、それは生成物である。

## 3つの原則

**1. 文書は「引けない事実」だけを持つ。**
行番号・キー名・テスト本数・実測値は書かない。**引くコマンドを書く。**
1コマンドで引ける事実を文書に写すと、写した瞬間から腐りはじめる。

**2. 並列は「観点」で分ける。「誰か」では分けない。**
エージェントの種類で役割を決めると、同じ種類が2つ動いた瞬間に識別できなくなる。
観点（何を見るか）で分ければ、誰がやっても混ざらない。

**3. 毎回読まれる文書を短く保つ。**
長い文書は、1行1行が正しくても失敗する。注意が薄まるからである。
だから **context に毎回載る文書**——各 repo の `AGENTS.md` と各 `SKILL.md`——は 10KB を超えない。

積み上がる台帳（`DECISIONS.md`）はこの上限を持たない。
節ごとに引かれるので注意は薄まらないし、**上限を課せば「記録できる判断の数」に上限を課すことになる。**

## 入れ方

```sh
# Homebrew を https://brew.sh/ の公式手順で導入してから
./dot init
```

`dot init` は`packages/Brewfile`の依存、未導入ならPi、`packages/pi-packages.txt`のpackage、設定と
`home/.config/herdr/plugins.txt`のpluginを揃える。HerdrのPi状態通知extensionは導入しない。MCP serverは管理せず、既存Piの更新、シェル、エディタ、認証も変更しない。
Pi は npm のグローバル導入を前提にする。他の導入経路で同梱例を見つけられない場合は止まる。

| コマンド | 役割 |
| --- | --- |
| `./dot init` | 依存導入と初期構築（ネットワーク・HOME への変更あり） |
| `./dot update` | clean な repo を fast-forward、管理依存と Pi packages を更新し、再配信 |
| `./dot stow` | 導入済みの設定とskillを再配信。依存導入・更新なし |
| `./dot doctor` | 配信・観点定義・連携・Pi default model・Brewfile の依存・任意の Rex 設定を診断 |
| `./dot worktrees` | 呼び出し元の Git repo の worktree を一覧する。現在地、ブランチ、未コミットの変更、ロック状態を表示 |

`install.sh` は低水準の配信処理として残す。`dot` は既定の `~/.pi/agent` 配置を対象とする。
稼働中の Herdr session を再起動せず、Pi の `/reload` や Herdr 設定の再読込みは人が行う。
`dot update` はこの repo と既存 Pi packages の更新も含むため、変更内容を確認できるときに実行する。

`home/` の中身を `~` へStowする。skillは `home/.agents/skills/` から `~/.agents/skills/` へ届き、Pi専用copyは作らない。冪等。
**既に実体のファイルやディレクトリがある場合は、上書きせず止まる。**

`home/` は `~` と同じ形の木にしておくだけでよい。設置の手続きは書かない——stow が形から決める。

秘密スキャンは Pi extension として、`write`・`edit`・`bash` の書き出し直前と、`herdr_*` がpaneへ文字を送る直前に走る。
道具の出力（`bash`・Codemode・`rex capture` など）は `secret-output-redact.ts` が、同じ表（`secret-scan/secret-patterns`）の形の値を
モデルへ渡す前に `<伏せた:名前>` へ置き換える。表が読めなければ出力ごと伏せる。
Pi 全体の共通の進め方は `home/.pi/agent/AGENTS.md` に置き、`~/.pi/agent/AGENTS.md` としてどの repo でも読まれる。

### 追跡していない Pi 拡張

`home/.pi/agent/extensions/` には、**この repo が持たない拡張**が入る。
参考先にライセンスが無く、公開 repo で再配布できないため、**置き場だけ借りて中身は追跡しない**（`.gitignore`）。

🔴 **clone しただけでは入らない。** 取得してから `./install.sh` を走らせる。

```sh
D=home/.pi/agent/extensions/<name>
U=https://raw.githubusercontent.com/dmmulroy/.dotfiles/main/home/.pi/agent/extensions/<name>
mkdir -p "$D"
for f in index.ts package.json tsconfig.json README.md; do
  curl -fsSL -o "$D/$f" "$U/$f" || echo "取得失敗: $f"
done
```

⚠️ ファイル構成は拡張ごとに違う。1ファイルだけのものもある。
⚠️ **走らせる前に中身を読む。** 自分で書いていないコードを、読まずに動かさない。

`./tests/doctor.sh` は張られているかを見る。**読み込まれたかは見られない**——`pi` を起動して、その拡張のコマンドが出るかを目で確かめる。

## 検査

```sh
./tests/bootstrap.sh     # dot の導入・更新・衝突保護を偽の依存で検査
bash ./tests/skills.sh   # 残すskillの契約・退役境界
./tests/install.sh       # 道具が正しいか
./tests/secret-scan.sh   # Pi のガードレールが止めるべきものを止めるか
bash ./tests/herdr-opencode-lifecycle.sh # 導入済みV2連携へ模擬イベントを渡して状態と帰属を検査
./tests/doctor.sh        # 現場が想定どおりか
./tests/doctor-integration.sh # doctor の隔離検査
./tests/worktrees.sh          # canonical worktree helper を隔離して確かめる
bash ./tests/rex-session.sh   # Pi の Rex 連携の拡張を偽の rex で確かめる
bash ./tests/secret-output-redact.sh # 道具の出力の秘密を伏せる拡張を確かめる
```

前者は一時ディレクトリだけを使い、`install.sh` の受入条件を確認する。
後者は**いまのマシン**を見る。**読むだけで何も書かない**ので、そのまま走らせてよい。

役割が違う。前者は「張る道具が壊れていないか」、後者は「**張った先が想定どおりか**」。

HerdrのOpenCode検査は導入済み連携コードと隔離socketを使い、実行中のHerdrやモデルには接続しない。
未導入ならskipする。画面操作・実際のイベント発行・schedulerの保証を含むE2Eではない。
`HERDR_CHECK_CHILD_LIVENESS=1 bash tests/herdr-opencode-lifecycle.sh`は、親の完了後も子が動く場合に
`working`を維持できるかを追加検査する。ここで失敗する連携では、親の`idle`／`done`を子の完了根拠にしない。

## 使い方

Herdr の pane で対象の repo を開き、`pi` を起動する。
スキルは名前で呼ぶ。

```
/skill:agents-md       この repo の AGENTS.md を作り直す
/skill:worktrees       canonical root に worktree を作成・再利用する
/skill:plannotator-tui 文書を人のレビューへ渡す
```

`handoff`、`plannotator-tui`は手動で呼ぶ。検査・実装・レビューは、その作業を直接依頼する。
原因不明のbugやperformance regressionでは`diagnosing-bugs`が再現loopから診断し、codeの追加・変更・renameでは
`write-discoverable-code`がplain-text searchで辿れる名前・型・literal・配置を補う。
worktreesはモデルからも呼べる。既存cloneの変換や未保存変更の破棄は確認を通す。
model-invoked／manual-onlyとrouterの規律は`home/.agents/skills/writing-for-agents/SKILL-MECHANICS.md`に置く。

`/parallel-review` は退役した。旧配信リンクは `install.sh` が所有元を確認して撤去する。


### Rex で Pi を使う（任意）

Rex を既に使っている場合は Herdr の代わりに選べる。Rex アプリ・CLI・skill はこの repo では導入・更新しない。
`./dot doctor` は Rex Beta、CLI、設定を別々に診断し、Rex が無くても失敗しない。

最小キーマップを使う場合だけ `DOT_WITH_REX=1 ./dot stow` を実行し、Rex で設定を手動再読込する。
`home/.config/rex/init.lua` が `~/.config/rex/init.lua` に張られる。既存設定は上書きしない。
`REX_CONFIG` や `XDG_CONFIG_HOME` で別の場所を選んでいる場合は、その設定が引き続き使われる。
通常の `dot stow` は新たに Rex を配信せず、配信済みリンクも外さない。

`Ctrl+;` の次に `c` でタブ作成、`n` / `p` でタブ切替、`v` / `s` で右／下に分割、
矢印で pane 移動、`z` でズーム、`r` で設定再読込。 `Ctrl+;` を続けて押すと端末へそのキーを送る。
`Ctrl+;` → `Shift+R` で pane のリサイズモードに入り、矢印で調整、`=` で等分、`Esc` で終了する。
`DOT_WITH_REX=1 ./dot stow` は `home/.config/rex/macos-defaults.conf` の Rex アプリ設定も `defaults write` で書く。
今は `Ctrl+;` の後に続きのキーの一覧を出す設定だけで、Rex の再起動で反映される。
同じ入口で、未設定なら `rex terminfo setup` も実行する。Rex 専用の端末定義（`TERM=xterm-rex`）と、SSH 先では
`xterm-256color` に戻す守りが入り、`~/.ssh/config` に `Include` が1行足される。動いている Rex は起動時の環境で
`TERM` を決めるので、新しいタブに効くのは次の再起動から。`./dot doctor` は `rex terminfo status` を読むだけで確かめる。
Rex の CLI の探し方（`REX_BIN_DIR` → `PATH` → 同梱）は `lib/rex-cli.sh` を `dot` と doctor が共有する。

Pi は Rex のフック（`rex skill setup` が Claude Code・Codex に入れるもの）に対応していないため、
`home/.pi/agent/extensions/rex-session.ts` が代わりを務める。Rex の端末で起動した Pi だけで、
`$REX_BIN_DIR` を `PATH` に足して `rex` を呼べるようにし、`rex __internal session-start --agent pi` の案内を
システムプロンプトの `<rex>` 節に加える。案内に従い、Pi も作業に合わせて Rex のセッション名を付ける。
Rex の外では何もしない。

1. `/skill:worktrees` で worktree を作成・再利用する。
2. Rex で worktree ごとに名前を付けたタブを開き、対象ディレクトリで `pi` を起動する。エージェントにタブ操作を頼むなら導入済みの Rex skill を使う。
3. テストやログを並行して見るときは必要に応じて別タブを使う。worktree の作成だけでは別の Pi を起動しない。

## 出自

Cloudflare が社内 3,900 repo で回している `AGENTS.md` 生成の考え方と、
dmmulroy/.dotfiles のスキル構成を土台にしている。
判断の理由は [DECISIONS.md](DECISIONS.md) を読む。
