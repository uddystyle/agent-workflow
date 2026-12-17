# pstack の Rex の子の待ち方の提案（michael-denyer/pstack-claude への提出用）

対象：`plugins/pstack/pi/rex-child.ts`・`tab-child.ts`（50e2604 で読んだ）。

## 今の形

- `driveTabRun` は `SETTLE_POLL_MS`（500 ms）ごとに子の会話の記録を頭から読み直し（`readFileSync(file).subarray(from)`）、`settledRun` で終わりを判定する。会話が長くなるほど1回が重くなる。
- Rex への操作（`window new`・`block call process`・`window rename`・`window ls`・`window move`・`block call program_status`・`api call block.event`・`send-key`・`capture`・`block close`）は、毎回 `rex` の CLI を起動し直す。

## 提案

1. 終わりの判定の引き金を、Rex の出来事にする。子の Pi は自分の状態を OSC 7501 で知らせるので、`rex events -s <block> --json`（または `rex do` の `rex.on("terminal.program_status_changed", …)`）を1本開いたままにし、その block の `state` が `done`・`error`・`idle` になったときだけ記録を読んで `settledRun` を当てる。プログラムが終わったことは `terminal.child_exited` で受ける。0.5 秒ごとの読み直しは、出来事の流れが切れたときに戻る形として残す。
2. 記録は前回読んだ所から先だけを読む（位置を持っておく）。
3. `steer` の前の確認（`program_status` の `blocked`）も、1 の流れの最新の状態から読めば CLI の起動が1回減る。

## 確かめたこと（Rex 0.1.0-preview.25、API の版 24）

- `rex block call -b <block> program_status` が、子の Pi の `{"state":"working","app":"pi"}` を返す。
- 出来事の一覧に `terminal.program_status_changed`（`id`・`record`・`reason`）と `terminal.child_exited`（`exit_code`）がある。
- `pi agent host: rex` の設定で、子のタブは今の形のまま正しく開き、閉じる。提案は速さと負荷の改善で、不具合の直しではない。
