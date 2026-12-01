---
name: regen-tasks-md
description: "TASKS.md を全 epic から再生成する。タスク .md を手で編集した後や、TASKS.md が古いと気付いたときに使う"
---

# regen-tasks-md Skill

`TASKS.md` を真実のソース（各 `_epic.md` と `tasks/*.md`）から再生成する薄いラッパー。

## 実行

```bash
bin/regen-tasks-md
```

引数なし。常にリポジトリ全体をスキャンする。

## いつ使う

- タスク .md を編集したが PostToolUse hook 未配線で TASKS.md が自動更新されていないとき
- `/tasks` でサマリ件数が現状と合わないとき
- epic 追加直後

## いつ使わない

- 個別タスクの追加・編集（直接 Edit/Write すればよい。hook 配線済みなら自動再生成される）
