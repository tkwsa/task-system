---
name: tasks
description: タスク一覧を表示。status/領域でフィルタ可能。
---

# tasks

`TASKS.md` を Read してそのまま提示する。`TASKS.md` は既に active のみ (`todo` / `doing` / `review` / `blocked`)、空セクション省略済みなので awk フィルタは不要。

表の列は `| Status | Pri | ID | 分類 | タスク |`。各 epic 内は status → priority (high/mid/low/未設定) → id の順でソート済み。未設定の Pri / 分類 は `-`。

## 引数

`/tasks [filter1] [filter2] ...` の形でフリーワード指定。

- `status=<s>`: `todo` / `doing` / `review` / `blocked` のいずれか
- `area=<キーワード>`: 領域名（`## ...` 見出し）の部分一致
- `priority=<p>`: `high` / `mid` / `low` のいずれか（Pri 列で絞る）
- `kind=<k>`: `分析` / `デザイン` / `運用` / `スプリント` など（分類列で絞る）
- `by=kind`: 領域別ではなく分類別にグルーピングし直して提示（分類未設定は「未分類」にまとめる）
- 上記以外の素のキーワードはタスク行に対する部分一致

引数なしのときは `TASKS.md` の中身をそのまま提示する。

## 実行手順

1. `Read TASKS.md` で全文取得
2. 引数があれば該当行のみに絞って整形提示。0件なら「該当なし」
3. `by=kind` のときは全行を分類列の値で再グルーピングし、`## 分析` `## スプリント` ... `## 未分類` の見出しで table 提示（各グループ内の並びは TASKS.md の順を維持し、ID の後ろに領域名を添える）
4. 引数がなければ Read した内容を領域ごとの table としてそのまま提示

## 注意

- `TASKS.md` は派生物。古いと感じたら `/regen-tasks-md` を案内する
- done / archived は `TASKS.done.md` 側。`/tasks done` のような引数が来たらそちらを Read する
- 個別タスクの詳細を見たいときは `{領域}/{案件}/tasks/{id}-*.md` を直接 Read する（id は `0012` や `alice-0012`）
- Pri / 分類 の値はタスク .md の frontmatter `priority` / `kind` が真実ソース。直したいときはタスク .md 側を編集する（TASKS.md への反映は hook or `/regen-tasks-md`）
