---
name: regen-epic-md
description: "指定 epic の _epic.md を tasks/*.md から再生成する。epic 配下のタスク一覧テーブルを最新化したいときに使う"
---

# regen-epic-md Skill

特定 epic の `_epic.md` 内タスクテーブルを、その配下 `tasks/*.md` から再生成する。

## 実行

```bash
bin/regen-epic-md <epic_dir_or_epic_md_path>
```

- `<epic_dir>`: epic ディレクトリのパス（例: `{領域}/{案件}`）
- または `_epic.md` ファイル自体のパス

## いつ使う

- 個別 epic のタスク一覧だけ手早く最新化したいとき
- リポ全体の再生成は重い場合の代替

## いつ使わない

- 全 epic 再生成したいときは `regen-tasks-md` を使う
