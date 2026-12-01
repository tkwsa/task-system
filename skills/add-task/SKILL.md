---
name: add-task
description: タスクリポ配下にタスク .md を追加する。文脈から領域/案件を推定し、templates/task.md を雛形に {id}-{slug}.md を生成する。「これタスク化して」「タスク追加」と言われたとき、または文脈からタスク化が妥当と判断したときに起動
---

# add-task

`{領域}/{案件}/tasks/{id}-{kebab-slug}.md` を作る最小フロー。

## 手順

### 1. 領域/案件の決定
- 引数または直近の会話文脈から領域(タスクリポ直下のディレクトリ)と案件ディレクトリを推定する
- 既存ディレクトリと一致させる。新規案件の場合は `_epic.md` / `_README.md` の有無を確認し、無ければ作成是非をユーザーに1回だけ確認
- 迷ったら候補2-3個を提示して選ばせる

### 2. id 採番

```bash
bin/next-task-id
```

出力をそのまま id にする。形式は `.claude/task-system.env` の `TASK_ID_PREFIX` で決まる:

- 設定あり（例: `TASK_ID_PREFIX=alice`）: `alice-0004` のような「接頭辞-個人連番4桁」。
  複数人で 1 つのタスクリポを共有するときはこれを使う。各自が自分の接頭辞の中だけで採番するので、
  互いの変更を pull していなくても衝突しない。接頭辞は英小文字始まりの英小文字・数字（ハイフン不可）で、
  チーム内で被らないものにする
- 設定なし: 従来どおりの4桁グローバル連番（例: `0042`）。1 人で使うタスクリポ向け

`bin/next-task-id` が無い（symlink 未作成の）タスクリポでは、`ln -s ../.task-system/bin/next-task-id bin/next-task-id` で張ってから使う。

同じ人の並行セッションでは同じ id を採番しうるため、ファイル生成後に `bin/next-task-id --check-dup` を実行する。
重複した id が出力されたら（exit 1）、後から作った方を `bin/next-task-id` で取り直した id に振り直す。

### 3. slug 生成
- タスク名から kebab-case で生成。日本語は意味を保った英語短句に
- 既存ファイル名と衝突しないこと
- 例: `0047-add-task-skill-extraction.md`（接頭辞ありなら `alice-0047-add-task-skill-extraction.md`）

### 4. ファイル生成
- `templates/task.md` を読んで雛形にする
- frontmatter 置換:
  - `id` → `bin/next-task-id` の出力
  - `title` → タスク名
  - `epic` → `領域/案件名`
  - `priority` → `high` / `mid` / `low`。文脈から緊急度・重要度を推定して埋める。判断材料が無ければ空のまま
  - `kind` → `分析` / `デザイン` / `運用` / `スプリント` のいずれか。文脈から推定して埋める。どれにも当たらなければ空のまま
  - `created` / `updated` → 今日の日付 (YYYY-MM-DD)
- 本文の `# {title}` を実タイトルに、`{date}` を今日に置換
- 概要・受け入れ条件は会話文脈から埋められる範囲で書く。情報が無ければ空のままで OK
- 出力先: `{領域}/{案件}/tasks/{id}-{slug}.md`

### 5. 報告（1〜2行）

- 「`領域/案件/tasks/{id}-{slug}.md` を作成。次は X」のように察した結果＋次の一手を返す
- `TASKS.md` と `_epic.md` の再生成は PostToolUse hook (`bin/regen-*`) が自動でやるので明示実行不要

## やらないこと

- TASKS.md / _epic.md の手編集（自動生成対象）
- TaskCreate ツール呼び出し（タスクリポ配下ではファイル作成が「タスク化」）
- ユーザー確認の取りすぎ。推定に自信があれば即作る
