<!--
タスクリポのルートに置く AGENTS.md の雛形。
- このファイルはタスクリポの目印を兼ねる。bin/lib.sh の require_tasks_root はルートに AGENTS.md があるかで
  タスクリポかどうかを判定するので、無いと bin/* は「AGENTS.md が無い」で止まる
- {...} を自分のタスクリポの値に置き換え、使わない節（「チームのタスクとの関係」など）は消す
- CLAUDE.md には `@AGENTS.md` の 1 行だけ書いて読み込ませる
- 詳細手順は skill 側にあるので、ここには最小原則だけを書く。毎セッション読まれる固定コストなので長くしない
- このコメントブロックはコピー後に消す
-->

# AGENTS.md - タスク管理システム

`~/{タスクリポ名}` はHermesAgent思想（完了で賢くなる）の個人タスク管理。詳細は [README.md](README.md)。
詳細手順は各 skill を参照すること（このファイルは最小原則のみ）。

## 中核

- 真実のソース = Markdown。`TASKS.md` は自動生成、手編集禁止
- セッションは `~/{タスクリポ名}` で起動する（memory 探索パスが cwd 固定）。他リポで使う project skill は `.claude/skills` への symlink で配る
- タスク管理の汎用 skill / bin / templates の実体は共有リポ task-system で、`.task-system/` に取り込んでいる（submodule か、手元の clone への symlink）。このリポの `.claude/skills/*` `bin/*` `templates` のうち汎用分はそこへの相対 symlink なので、汎用の改善は task-system 側に入れる（submodule の場合はマージ後に `git submodule update --remote .task-system` で取り込む）。このリポ固有の skill・スクリプトは実ファイルで置く
- 汎用 skill 内のパスはタスクリポのルート（＝セッションの起動ディレクトリ）からの相対
- 環境固有の値（Slack の投稿先 ID、`TASK_ID_PREFIX` など）は共有リポに置かず `.claude/task-system.env` に書く。`.gitignore` の `*.env` で追跡外
- このリポは `main` で直接編集・コミットする（コード変更を伴わない Markdown 台帳のため）。実装作業は各プロダクトリポの worktree 側で行い、そちらではブランチを切る
- 完了時は知識を `_epic.md` へ昇格して永続化
- 「察して配置 → 次の一手提示」のわんこそば

<!-- チームの issue / Project を正とする場合だけ残す。個人だけで使うなら節ごと消す -->
## チームのタスクとの関係

- チームのタスクは {チームのリポ / Project 名} の issue が正。このリポは個人の作業台帳で、チームのタスクに対応するタスク .md には issue 番号を書いて紐付ける（Status 更新や報告は issue で行う）

## 3階層

```
~/{タスクリポ名}/AGENTS.md          ← 行動原則
{領域}/_README.md               ← 領域固有ルール
{領域}/{案件}/_epic.md           ← 案件の全て
{領域}/{案件}/tasks/{id}-x.md   ← 個別タスク
```

タスクを扱うときは親階層を辿って文脈を読む。

## ファイル規約

- frontmatter は `key: value` 1行（bashパース）
- タスク: `tasks/{id}-{kebab-slug}.md`。採番は `bin/next-task-id` に任せる
  <!-- 次の 2 つのうち使う方だけ残す -->
  - 1人で使うリポ: `id` は全体グローバル連番4桁（例: `0042`）。`TASK_ID_PREFIX` は書かない
  - 複数人が push するリポ: `id` は「人ごとの接頭辞-個人連番4桁」（例: `alice-0004`）。各自 `.claude/task-system.env` に `TASK_ID_PREFIX`（チーム内で被らない、英小文字始まりの英小文字・数字）を書く。`bin/next-task-id` の出力が接頭辞で始まらなかったら env 未設定なので、採番を止めて先に設定する
- テンプレ: `templates/{task,_epic,_README}.md`
- `_epic.md` の `<!-- TASKS:BEGIN/END -->` は自動生成、手で触らない
- `_epic.md` の `repo:` は `/next` の作業対象リポジトリ絶対パス

### status

`todo | doing | review(PR作成済) | blocked | done(マージ済) | archived(14日経過)`

## 主要フロー（詳細は skill 側）

- **タスク追加**: `add-task` skill
- **完了時の知識昇格**: ロードマップ更新 → 仕様/戦略/タイムライン/用語を `_epic.md` 該当節へ転記 → 汎用則のみ `.claude/memory/` に昇格（実体はリポで追跡。探索パスへの symlink は `bin/link-claude-memory`） → AC チェック → frontmatter を `done` / `epic_promoted: true`
  - **memory 昇格の判定**: プロジェクト固有語（リポ名・サービス名・環境名）を含む知識は memory に置かず `_epic.md` か project skill へ。memory はプロジェクトをまたいで効く行動則のみ。`MEMORY.md` の index は毎セッション固定コストなので hook は1行・短文（判定基準の詳細は `end-run` skill）
- **`/next`**: 次タスク選定 → 実装 → PR作成（マージはしない）→ 知識昇格 → `review` 締め
- **マージ後**: 「#id マージ」と言われたら `done` 化 + タイムライン追記 + **作業用 worktree を削除**
  （`git worktree remove --force <path>`。消す前に merge commit が `origin/main` の祖先か確認する。ブランチは消さない）

## ダッシュボード

- `bin/regen-epic-md [epic]` / `bin/regen-tasks-md` が PostToolUse hook で自動実行
- `TASKS.md` は絶対に手編集しない

## 出力

{回答言語・口調・報告の長さ。例: 日本語、絵文字なし、報告は短く「察した結果 + 次の一手」}
