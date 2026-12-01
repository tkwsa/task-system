---
name: daily
description: タスクリポの daily/ の日次ノートを扱う。朝は当日ノート作成、夜（/daily 夜）は GitHub/Notion/Slack から当日の実績を取得して「やったこと」に記載する。「日報」「デイリー作って」「今日のノート」「今日やったことまとめて」と言われたときに起動
---

# daily

`daily/{YYYY-MM-DD}.md` を扱う日次ノート skill。朝モード（作成）と夜モード（実績記載）の二部構成。

## 引数

`/daily [夜|night|wrap|メモ]`

- 引数なし: **朝モード**。当日ファイルを作成 or 既存を提示
- `夜` / `night` / `wrap`: **夜モード**。GitHub/Notion/Slack から当日の実績を取得して「やったこと」へ追記
- それ以外のテキスト: 「メモ」セクションの箇条書きに追記する（ファイルが無ければ作ってから追記）

## 共通の前提

1. 日付は必ず `date +%Y-%m-%d` を Bash で実行して取得する（会話文脈の日付を推測で使わない）
2. 対象ファイルは `daily/{日付}.md`
3. 既存ファイルは上書きしない。追記のみ

## 朝モード（引数なし）

1. 当日ファイルの存在を確認する
   - 無い: 下のテンプレで Write して「作成した」と報告
   - ある: Read して現在の中身を提示し、「既にある」と報告（上書きは絶対にしない）

### テンプレ

```markdown
# {YYYY-MM-DD}

## やること

-

## やったこと

-

## メモ

-
```

## 夜モード（`夜` / `night` / `wrap`）

当日ファイルが無ければ先にテンプレで作成してから進める。

**先に当日ファイル末尾を見る。`<!-- slack-posted:` の行があればこの日の夜モードは実行済み。**
収集も追記も投稿もせず「本日分は実行済み」と報告して終わる（launchd と手動実行が重なったときの重複追記よけ）。

以下 3 ソースを取得する（独立なので並列で叩いてよい）。**1 ソース失敗しても中断せず、残りは記載し、失敗したソースは「取得失敗」と明記する。**

### 1. GitHub（gh CLI）

```bash
gh api /users/{ログインユーザー}/events --paginate=false --jq '...'
```

だと欠けやすいので、次の 3 本を基本にする（`{today}` は当日日付）:

```bash
gh search prs --author @me --created {today} --json title,url,repository
gh search prs --author @me --merged --merged-at {today} --json title,url,repository 2>/dev/null || true
gh search prs --reviewed-by @me --updated {today} --json title,url,repository
```

- コミット単位まで欲しい場合は当日作成/更新 PR のコミットを見る程度に留める（全リポ走査はしない）
- 出力は「リポ名: PR タイトル (作成/マージ/レビュー)」の粒度でまとめる

### 2. Notion（ntn CLI）

- MCP ではなく公式 CLI `ntn` を使う（mise の shim パス。詳細は memory `reference_notion_ntn_cli`）
- `ntn` に search サブコマンドは無い。`ntn api /v1/search` で直近編集ページを取る:

```bash
ntn api /v1/search -d '{"sort":{"direction":"descending","timestamp":"last_edited_time"},"page_size":20}'
```

- 結果の `last_edited_time` は **UTC**。JST に直して当日分に絞る（前日 15:00 UTC 以降が当日 JST）
- タイトルは `properties` 内の `type: "title"` のプロパティから取る
- 自分が編集したものかはタイトル・文脈で判断し、確信が無いものは「(自分の編集か未確認)」を付ける
- 個人名・顧客名を含むページタイトルはノートに転記しない

### 3. Slack（claude.ai Slack MCP）

- `mcp__claude_ai_Slack__slack_search_public_and_private` を ToolSearch でロードして使う
- クエリ例: `from:me on:{today}`（`on:` が効かない場合は `after:{前日} before:{翌日}`）
- 発言の全文転記はしない。「どのチャンネルで何の件を話したか」を 1 行ずつに要約する
- **注意**: 機微情報（顧客名・財務・営業・認証基盤）はノートに転記しない。件名レベルの要約に留める

### 4. 記載

- 3 ソースの結果を要約し、「やったこと」セクションへ Edit で追記する
- 既存の手書き行は消さない。追記位置はセクション末尾
- フォーマット例:

```markdown
## やったこと

- （既存の手書き行はそのまま）
- [GitHub] {repo}: fix xxx PR 作成 (#123)
- [GitHub] {repo}: yyy PR レビュー
- [Notion] 定例ページ 2026-08-03 更新
- [Slack] #{channel}: デプロイ調整の相談
- [Slack] 取得失敗（認証エラー）  ← 失敗時はこう明記
```

- 最後に追記した内容をユーザーに提示して報告する

### 5. Slack の times へ投稿

「やったこと」を追記したら、同じ内容をタスクリポで設定した times チャンネルへ投稿する。

投稿先はタスクリポの `.claude/task-system.env`（`KEY=value` 形式）を Read し、`SLACK_TIMES_CHANNEL_ID` の値を使う。
環境ごとに違う ID を共有の task-system に置かないため、skill 本文には書かない。

ファイルが無い、または `SLACK_TIMES_CHANNEL_ID` が空なら投稿はスキップし、「投稿先未設定のためスキップ」と報告して終わる。

1. ノート末尾に `<!-- slack-posted:` の行があれば**投稿済み**。投稿はスキップして「投稿済みのためスキップ」と報告する
2. `mcp__claude_ai_Slack__slack_send_message` を ToolSearch でロードし、`channel_id: {SLACK_TIMES_CHANNEL_ID}` へ送る
3. 本文は md 全文ではなく Slack で読める長さの要約にする。この日に追記した「やったこと」の行だけを対象にし、
   手書きの既存行と「メモ」節は含めない

   ```
   *日次 {YYYY-MM-DD}*
   - [GitHub] {repo}: fix xxx PR 作成 (#123)
   - [Notion] 定例ページ更新
   - [Slack] #{channel}: デプロイ調整の相談
   ```

   取得失敗したソースがあれば `- {ソース}: 取得失敗` の1行を入れる
4. 投稿できたら、ノート末尾に `<!-- slack-posted: {投稿時刻 ISO8601} -->` を Edit で追記する（次回実行の二重投稿よけ）
5. 投稿に失敗しても**中断しない**。ノートはそのまま残し、「Slack 投稿失敗: {理由}」と報告して終わる

**公開チャンネルなので、顧客名・財務・営業・認証基盤に関わる内容は投稿しない。** ノートに書ける粒度でも
Slack へは件名レベルまで落とす。迷った行は投稿から外す（ノートには残してよい）。

## 注意

- 既存ファイルは上書きしない。追記のみ
- `daily/` はタスク管理体系（`{領域}/{案件}/tasks/`）とは別枠の日次ノート置き場。ここに置いたものは `TASKS.md` の再生成対象外
- タスク化すべき項目が出てきたら `add-task` skill を案内する
- 夜モードの外部取得はすべて read-only。書き込みは times チャンネル（`SLACK_TIMES_CHANNEL_ID`）への日次投稿だけ。他チャンネルへの投稿や Notion の編集はしない
