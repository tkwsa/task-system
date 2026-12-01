---
name: next
description: わんこそば1サイクル。次タスクを選定→着手確認→自分で直接実装→PR作成→知識昇格まで進める。マージは人間。「〇〇のタスク進めて」「タスク進めて」「#0123 進めて」「#alice-0123 進めて」「次のタスクやって」と言われたときにも起動
argument-hint: "[タスクID or 案件名（省略可）]"
---

# /next — わんこそば1サイクル

タスクリポ を司令塔として、次のタスクを1つ選び、**自分（メインセッション）で直接実装し**、
PR作成まで自動で進め、得た知識を `_epic.md` に昇格する。

**subagent (Agent tool) には委譲しないこと。** token limit到達の主因になったため、実装は直接行う方針。

**マージは人間がやる。PR作成で必ず止まること。**

引数: `$ARGUMENTS`（タスクID・案件名。空なら自動選定）

自然文起動（「〇〇のタスク進めて」等）の場合は、その「〇〇」を引数相当として扱う。

---

## 手順

### 1. 次タスクの選定（**TASKS.md だけ**読む。トークン節約）
- **`TASKS.md` のみを読む**。この時点で `_epic.md` や個別タスク .md を舐めない
- 引数（自然文の「〇〇のタスク」を含む）があればそのタスク/案件を対象にする
- 空なら TASKS.md の表から次の優先順で1つ選ぶ:
  1. `status: doing` の行（やりかけ最優先）
  2. `status: todo` のうち優先度の高いもの（TASKS.md の並び順を信頼する）
- 詳細な文脈読み込みは **step 2 で「選んだ1件分だけ」**行う（全 _epic.md を先読みしない）

### 1.5. 着手前の確認（必須）
- 選んだタスク（`#id タイトル`）と選定理由を1〜2行で提示し、**このタスクを進めていいか AskUserQuestion で確認を取る**
- 選択肢は「進める / 別のタスクにする / やめる」の3択
  - 進める → step 2 へ
  - 別のタスクにする → 次点候補を提示して再確認
  - やめる → 何も変更せず終了
- GO をもらうまで文脈読み込み・実装・ファイル変更を一切始めないこと
- 引数でタスクが一意に指定されていた場合も、対象の取り違え防止のためこの確認は省略しない

### 2. 文脈の読み込み（3階層）
- 対象タスクファイル → その案件の `_epic.md` → 領域の `_README.md` を順に読む
- **対象リポジトリを特定する**（タスク本文 or `_epic.md` の `## How` 等に記載）
  - 特定できない場合は勝手に進めず、どのリポジトリで作業するか聞いて止まる

### 3. 実装を自分で直接行う
subagent に委譲せず、**このセッションで直接**実装する。必要なら `EnterWorktree` 等で
対象リポジトリの worktree に入り、汚さないようにする。次を必ず守ること:
- 対象リポジトリの絶対パスで作業すること
- そのリポジトリの `CLAUDE.md` / `AGENTS.md` / `.claude/rules/` を読んで厳守すること
- `main` / `develop` で直接作業せず、`feature/{タスクの短い説明}` ブランチを切ること
- タスクの受け入れ条件 (Acceptance Criteria) を満たす実装をすること
- **タスク .md の `## 作業ログ` に `- 今日: 着手 (N 回目)` を追記すること**（stop condition の再着手カウント用）
- 実装が一段落したら **`/finish` skill を呼び出す**こと。simplify → verify (format/lint/typecheck/test) → PR 作成までを定型で回してくれる
  - `/finish` が verify で詰まったら無理に PR を作らず、内容を完了報告に含めること
- **push する前に、対象リポの pre-push-check フックを必ず手動で通すこと**（重要・再発防止）
  - `/next` は タスクリポ をルートにしたセッションのため、対象リポの `.claude/settings.json` に登録された PreToolUse フック (`pre-push-check`) は**自動では発火しない**。`/finish` の verify (format/lint/typecheck/test) では「テストファイル存在チェック・build・変更分カバレッジ」など CI 固有チェックが漏れ、ローカル緑でも CI で落ちる
  - 対策: push の直前に `$REPO/.claude/hooks/pre-push-check.sh` が存在すれば、次の形で明示起動する:
    ```bash
    echo '{"tool_name":"Bash","tool_input":{"command":"git push"}}' \
      | CLAUDE_PROJECT_DIR="$REPO" "$REPO/.claude/hooks/pre-push-check.sh"
    ```
    出力に `"decision":"block"` が出たら **push せず**、指摘内容（不足テスト・build失敗等）を直してから再実行する。スクリプトが無いリポはこのステップを飛ばしてよい
- **PR のマージは絶対にしないこと**。base が `main`/`develop` でなく他の feature ブランチ（stacked PR の中間ブランチ）であっても対象。「まだ main に届いていないから」を理由に `gh pr merge` を叩かない。マージ判断は常に人間（違反実例: #0042 で stacked PR を自己判断でマージし、AC未達のまま status: done にした事故）
- 完了報告に次を含めること: PR URL、変更概要、実装で確定した「決定 / 前提 / 学び」、`/finish` の simplify が何を直したか

### 4. 知識昇格（実装完了後）
実装内容と、タスクの `## エピック昇格メモ` を読み、`_epic.md` の該当セクションへ転記する:
- 仕様確定 → `## 確定済み仕様` テーブルに行追加
- 戦略・判断 → `## 議題別戦略`
- 時系列の事実 → `## タイムライン` に `| 日付 | #id | 決定 |` を追加
- 業務用語 → `## 用語集`
- `## Status` の Now/Next/Later を更新

### 5. タスク締め（hard gate）
まず **hard gate を通ってから** frontmatter を触る。両方 pass しないと `review` に上げない。

**Gate A: 受け入れ条件が全部 `[x]`**
```bash
# `- [ ]` が残ってたら fail
grep -c '^- \[ \]' <task.md> | awk '$1>0 {exit 1}'
```
残ってたら → **`status: doing` のまま**にして「未達の受け入れ条件が N 件ある」と報告して止まる。

**Gate B: PR の CI が緑（もしくは in_progress で fail なし）**
```bash
gh pr checks <PR番号> --json state,conclusion
```
`FAILURE` や `CANCELLED` が混じっていたら → `status: doing` のまま。CI in_progress なら "CI 待ち" として `status: doing` を維持し、後で `/close-merged` or 手動で見直す。

両方 pass したときのみ:
- frontmatter を更新: `status: review`、`updated: 今日`、`epic_promoted: true`
- `## 作業ログ` に `- 今日: PR作成 <PR URL> / CI green` を追記
- （`_epic.md` と `TASKS.md` は PostToolUse hook が自動再生成するので手で触らない）

### 6. 報告と次の一手（わんこそば）
- 「#id 実装完了。PR: <URL>。Epic に知識 N 件昇格。status=review（マージ待ち）」と短く報告
- 次の候補タスクを1つ提示して流す:「次は #xx いける。続けるなら `/next`」

---

## 注意（安全弁）
- **マージは人間**。PR作成で止める。セルフマージ・force push・本番影響操作は禁止。
- 対象リポジトリが不明なら勝手に進めず聞く。
- test / lint / typecheck を通せなかった場合は、`status` を `review` にせず `doing` のままにし、何が詰まったかを報告する（中途半端な PR を「完了」扱いしない）。
- ローカル verify が緑でも CI は別。対象リポに `pre-push-check.sh` があれば push 前に必ず手動起動して CI 固有チェック（テスト存在・build・カバレッジ）を担保すること。PR 作成後は可能なら `gh pr checks <PR番号>` で CI 緑を確認してから `status: review` を確定する。
- 1回の `/next` で扱うタスクは1つ。複数同時には進めない。
- タスクリポ のタスク番号（`#0123` / `#alice-0123` 等）は個人管理用。接頭辞付きは人名を含むので特に漏らさない。**対象リポの PR タイトル・本文・コミットメッセージ・コード内コメントに記載しない**（完了報告やタスク .md 内での言及は OK）。チケット参照は JIRA 番号を使う。
- **同一タスクの再着手は最大 3 回まで**。着手前にタスク `## 作業ログ` の "着手:" 行を数え、3 回目以降で完了できない場合は `status: blocked` に落として人にエスカレーションする。Ralph Wiggum loop（同じ壁に無限にぶつかる）を避けるための stop condition。

## マージ後（人間が PR をマージしたら）
ユーザーが「#id マージした」等と言ったら:
- タスク frontmatter を `status: done` に更新
- `## タイムライン` に `| 日付 | #id | マージ完了 |` を追記
- 次の一手を提示
