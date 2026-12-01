---
name: close-merged
description: "review状態のタスクを、対応PRがマージされていたら done に締める。/close-merged で起動"
---

# close-merged Skill

このファイルは `/close-merged` の **起動定義 (SKILL)** にすぎない。
実装本体と仕様は別ファイルに分かれている。役割分担:

| ファイル | 役割 |
|---|---|
| `SKILL.md` (本ファイル) | `/close-merged` の起動定義・使い分けガイド |
| `SPEC.md` | 仕様の正典 (Why/スコープ/分岐/Verifier/Decisions) |
| `bin/close-merged` | 実装本体 (bash) |

挙動の詳細は再記述しない。仕様は `SPEC.md`、コードは `bin/close-merged` を参照。

## Use when

- ユーザーが `/close-merged` を叩いたとき
- 人間が PR をマージした直後で、対応する task の status を `review` → `done` に締めたいとき
- タスクリポ配下に `status: review` の滞留タスクが溜まっていないか定期確認したいとき
  (まず `--dry-run --all` で偵察)

## When NOT to use

- **PR がまだ OPEN** のとき。スクリプト側で `[skip]` するが、無駄に叩かない
- **PR が CLOSED (unmerged)** だと分かっていて、task をどう扱うか人間判断が要るとき
  (スクリプトは `[hold]` を出すだけで自動破棄はしない)
- **PR を自動マージしてほしい** とき。マージは人間ルール厳守、本 skill は触らない
- **複数 task を機械的に締めたい** とき、いきなり `--all` を叩かない。必ず `--dry-run --all`
  で差分を確認してから実行する

## 起動引数

`/close-merged` は内部でタスクリポの `bin/close-merged` を呼ぶ。
引数はそのまま透過する。

| 引数 | 動作 |
|---|---|
| `/close-merged --help` | ヘルプを表示 |
| `/close-merged <id>` | 単一タスク (例: `0019` / `alice-0019`) を処理 |
| `/close-merged --all` | `status: review` の全タスクを直列処理 |
| `/close-merged --dry-run <id>` | 書き換えず unified diff を stdout に出す |
| `/close-merged --dry-run --all` | 全件 dry-run |

引数なしはエラー (exit 2)。誤って全件走らせない安全側既定。

## 実行フロー (起動側がやること)

1. 引数をそのまま `bin/close-merged` に渡して実行する
2. stdout の `[done] / [skip] / [hold] / [error] / [dry-run]` 行をそのまま転記
3. `--all` の場合は末尾の `summary: done=N skip=N hold=N error=N` をそのまま転記
4. 想定外 stderr が出た場合は警告として併記
5. **bash ロジックを再実装しない**。判定・書き換え・Verifier はすべてスクリプト側責務
6. `[done]` が出た task に作業用 worktree が残っていれば削除する（下記）

## done にした task の worktree を消す

worktree が溜まると `git worktree list` が読めなくなるため、`[done]` とセットで片付ける。
スクリプト側の責務ではなく、起動側でやる。

1. 対象リポで `git worktree list` を見て、その task 用の worktree があるか確認する
2. 無ければ何もしない
3. ある場合、**消す前に安全確認**
   - `git fetch origin main` してから `git merge-base --is-ancestor <merge-sha> origin/main`
     （squash merge だとブランチのコミットは main の祖先にならないので、ブランチ側の log では判断しない）
   - `git -C <path> status --porcelain -uno` が空（未コミットの追跡ファイルが無い）
4. `git worktree remove --force <path>`（`--force` は node_modules 等の無視ファイルで拒否されるため必要）
5. **ブランチは消さない**。ローカル／リモートのブランチ削除は指示があったときだけ

## 自動 commit はしない

書き換えは タスクリポ の作業ツリーに残るだけ。`git add` / `commit` は人間が lazygit 等で
確認してから行う (SPEC §12 #3 で確定)。skill 側からも commit を促さない。

## 運用フロー例

```
人間が PR をマージ
  ↓
/close-merged --dry-run 0019    # 差分確認 (task: status/updated, epic: timeline 1行)
  ↓
/close-merged 0019              # 確定書き戻し ([done] が出る)
  ↓
人間が タスクリポ で git diff を見てから手動 commit
```

複数滞留を一括処理する場合:

```
/close-merged --dry-run --all   # まず全件偵察
  ↓
/close-merged --all             # 問題なければ実行
```

## 構築順上の位置付け

Epic「Loop Agent 導入戦略」の構築順における **②skill化** が本 skill のスコープ。

1. ①手動1回成功 — 完了済 (`bin/close-merged` MVP、#0031 で reliable run)
2. **②skill化** ← *本 skill* (`/close-merged` で起動可能に)
3. ③ループ化 — 別タスク (`/loop 30m /close-merged --all` 等)
4. ④スケジュール化 — 別タスク (`/schedule` で cron 化)

**③④は本 skill のスコープ外**。ループ・スケジュール化したくなったら別タスクで設計する。
本 skill は手動起動の薄いラッパーに留め、ロジックは `bin/close-merged` に集約する。
