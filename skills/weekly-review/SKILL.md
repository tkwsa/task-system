---
name: weekly-review
description: 直近1週間（月曜〜実行日）にやったことをまとめて出力する。金曜のふりかえり用。「週次ふりかえり」「今週やったこと出して」「weekly review」と言われたときに起動
---

# weekly-review

`daily/` の日次ノート（daily skill が毎日生成・夜に実績記入済み）を主ソースに、直近1週間の作業サマリを `weekly/{ISO週}.md` に保存して会話にも出力する。daily が無い日だけ GitHub / Slack で補完する。

## 引数

`/weekly-review [開始日 YYYY-MM-DD]`

- 引数なし: 今週の月曜〜実行日を対象にする
- 引数あり: その日付を開始日として実行日までを対象にする

## 実行手順

1. 日付範囲と ISO 週番号を Bash で算出する（会話文脈の日付を推測で使わない）。MONDAY だけは `date -v` が通るなら macOS（BSD date）、通らなければ Linux（GNU date）の書き方を使う

   ```bash
   TODAY=$(date +%Y-%m-%d)
   WEEK=$(date +%G-W%V)   # 例: 2026-W32。今週の月曜と同じ ISO 週
   # 今週の月曜。今日が月曜ならそのまま今日になる
   MONDAY=$(date -v-mon +%Y-%m-%d)                            # macOS (BSD date)
   MONDAY=$(date -d "-$(($(date +%u) - 1)) days" +%Y-%m-%d)   # Linux (GNU date)
   ```

   保存先 `weekly/{WEEK}.md` が既にあれば Read して提示し、上書きせず終了する（追記したい場合のみ Edit）

2. 対象期間の daily ノートを収集して Read する（主ソース。ここから週次をまとめる）

   ```bash
   ls daily/*.md 2>/dev/null
   ```

   ファイル名（YYYY-MM-DD.md）が範囲内のものだけ読む。「やったこと」「メモ」を中心に拾う

3. daily ノートが無い平日だけ GitHub / Slack で補完する（全日分揃っていればこのステップは丸ごとスキップ）
   - GitHub PR: `gh search prs --author=@me --updated={開始日}..{終了日} --limit 50 --json repository,title,state,number,updatedAt`
   - Slack: MCP `slack_search_public_and_private` で `from:<@{SLACK_USER_ID}> after:{開始日前日} before:{終了日翌日}` を `sort: timestamp` で検索。1ページ20件なので期間を分割して数ページ取る。`SLACK_USER_ID` はタスクリポの `.claude/task-system.env` から読む（未設定なら `from:me`）
   - Notion: search API は「自分が編集したページ」でのフィルタ不可のため原則スキップ。Slack メッセージ中の Notion リンクで補足する（ntn api /v1/search は遅いので多用しない）

4. 期間内に更新されたタスクを集める（2系統）
   - git 履歴: `git -c core.quotepath=false log --since="$MONDAY 00:00" --name-only --pretty=format:'%ad %s' --date=short -- '*/tasks/*.md'`
   - 未コミット分: `git -c core.quotepath=false status --porcelain -- '*/tasks/*.md'`

   ヒットしたタスク .md は frontmatter（title / status / epic / updated）と作業ログだけ読めば十分。全文精読はしない。
   日本語パスが octal escape されるので git には必ず `-c core.quotepath=false` を付ける。
   一括メタデータ更新コミットで大量ヒットした場合は、status が todo のままのタスクは「やったこと」から除外してよい（作業ログに期間内の記載があるものだけ拾う）

5. サマリを以下の構成で `weekly/{WEEK}.md` に Write し、会話にも同じ内容を出力する

   ```markdown
   # 週次ふりかえり {WEEK}（{MONDAY} 〜 {TODAY}）

   ## 完了したこと
   - {status が done/review になったタスク}

   ## 進行中
   - {doing のタスクとその進捗（作業ログから1行）}

   ## 日ごとのハイライト
   - {日付}: {daily ノートの「やったこと」の要点}

   ## 気になったこと・持ち越し
   - {daily のメモや blocked から拾えたもの}
   ```

   材料が無いセクションは省略してよい

6. Slack の times へ投稿する

   - 投稿先はタスクリポの `.claude/task-system.env` の `SLACK_TIMES_CHANNEL_ID`。
     環境ごとに違う ID を共有の task-system に置かないため、skill 本文には書かない。
     ファイルが無い、または値が空なら投稿はスキップし「投稿先未設定のためスキップ」と報告する

   - 週次ファイルが**既にあって手順1で終了した場合は投稿しない**（再実行での二重投稿よけ）
   - ファイル末尾に `<!-- slack-posted:` の行があれば投稿済み。スキップして「投稿済みのためスキップ」と報告する
   - `mcp__claude_ai_Slack__slack_send_message` を ToolSearch でロードし、`channel_id: {SLACK_TIMES_CHANNEL_ID}` へ送る
   - 本文は md 全文ではなく要約。各セクション最大 5 行程度に絞る:

     ```
     *週次ふりかえり {WEEK}（{MONDAY} 〜 {TODAY}）*
     *完了したこと*
     - ...
     *進行中*
     - ...
     *気になったこと・持ち越し*
     - ...
     ```

     「日ごとのハイライト」は長くなるので投稿には含めない
   - 投稿できたら週次ファイル末尾に `<!-- slack-posted: {投稿時刻 ISO8601} -->` を Edit で追記する
   - 投稿に失敗しても**中断しない**。ファイルはそのまま残し「Slack 投稿失敗: {理由}」と報告する
   - **公開チャンネルなので、顧客名・財務・営業・認証基盤に関わる内容は投稿しない。** 件名レベルまで落とし、
     迷った行は投稿から外す（ファイルには残してよい）

## 注意

- 書くのは `weekly/{WEEK}.md` と times チャンネル（`SLACK_TIMES_CHANNEL_ID`）への週次投稿のみ。タスク .md の編集はしない。既存の週次ファイルは上書きしない
- `weekly/` は `daily/` と同じくタスク管理体系の外。`TASKS.md` の再生成対象外
- 日付計算は手順1の `date` コマンドで行う。MONDAY は BSD date と GNU date でオプションが違うので、環境に合う方だけを使う
- ふりかえりから新タスクが出てきたら add-task skill を案内する
