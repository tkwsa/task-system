# close-merged SPEC — review→done 自動締めループ (B案)

`/next` でタスクを `status: review` まで進めた後、人間が PR をマージしたら、
そのタスクを `status: done` に書き換え `_epic.md` のタイムラインに1行追記するまでを
自動化する仕組みの設計時の仕様。実装済み（`bin/close-merged`）。構築順や「次に作るもの」の記述は設計当時の計画。

---

## 1. 目的 / Why

- `/next` 起動で `status: review` まで自動で進むようになった一方、PR マージ後は人間が
  「#0019 マージした」と Claude に伝えて初めて `status: done` + タイムライン追記が走る。
  この**手動トリガー1回**が運用負債として残り、忘れると `review` のタスクが滞留する。
- マージは `gh pr view --json state,mergedAt,mergeCommit` で機械的に判定できる。
  Loop Agent 4条件テスト (繰り返す/自動 reject/AI 自走/客観完了判定) を全て満たす。
- B案として Epic で「ループ化 1 着手」に確定済み (#0020 エピック昇格メモ参照)。
  本 SPEC はその実装の出発点となる**単発スクリプト**の仕様を固める。

## 2. スコープ / 非スコープ

### スコープ

- タスクリポ配下で `status: review` の task ファイルを発見する
- 当該 task に書かれた PR URL からマージ状態を取得する
- マージ済みなら task frontmatter を `status: done` / `updated: <today>` に更新
- `_epic.md` の `## タイムライン` 末尾に `| YYYY-MM-DD | #id | マージ完了 |` を追記
- 上記書き戻しの差分を自前 verifier で機械検査し、想定外の差分が混じれば abort

### 非スコープ (このループでは絶対やらない)

- **PR の自動マージ** (`gh pr merge` 等)。マージは人間ルール厳守
- **CLOSED(unmerged) PR の自動破棄** (task を todo に戻す等)。判断は人間に渡す
- **archived 化** (14日経過判定)。別ジョブの責務
- **新しい task の起票** や `/next` の代替実行

## 3. トリガー (MVP〜将来)

| 段階 | トリガー | 形態 |
|---|---|---|
| ①手動1回成功 | `bash close-merged.sh [id|--all]` 単発実行 | shell script (本 SPEC の対象) |
| ②skill化 | `/close-merged [id|--all]` | `skills/close-merged/` |
| ③ループ化 | `/next` 終了時の post-hook / `/loop 30m /close-merged --all` | 別タスクで設計 |
| ④スケジュール化 | `/schedule` で cron 起動 | 別タスクで設計 |

本 SPEC は ①〜② の境界を確定させる。③④は別タスク。

## 4. 入力

- 引数なし: 即時 error。`--all` か `id` を要求 (誤って全件走らせない安全側既定)
- `--all`: タスクリポ配下を `grep -lR '^status: review' --include='*.md'` で列挙
- 単一 id (例: `0019`): `find . -path '*/tasks/0019-*.md'` で1件解決
  - 実装は `find | head -1` なので、同一 id のファイルが複数あると先勝ちで誤爆する。id 操作の前に候補数を確認すること（過去に重複 id 0251/0328/0329/0330 → 0354〜0357 へ振り直した実績あり）

## 5. 検知ロジック

1. task ファイル本文から PR URL を抽出
   - 正規表現候補: `https://github\.com/[^/]+/[^/]+/pull/[0-9]+`
   - 複数ヒット時は **最後のもの** を採用 (再 push でURL更新するケースを想定)
   - 抽出ゼロ → skip (stdout に `[skip] #id no PR URL found`)
2. `gh pr view <url> --json state,mergedAt,mergeCommit` で状態取得
   ```bash
   gh pr view "$pr_url" --json state,mergedAt,mergeCommit -q '{state,mergedAt,mergeCommit:.mergeCommit.oid}'
   ```
   出力例:
   ```json
   {"state":"MERGED","mergedAt":"2026-06-23T10:12:00Z","mergeCommit":"03b0e97..."}
   ```
3. 分岐:
   - `state == "MERGED"` → 6. 書き戻しへ
   - `state == "CLOSED"` (unmerged) → 据え置き + `[hold] #id PR closed without merge: <url>` を stdout
   - `state == "OPEN"` → no-op (静かに skip)
   - `gh` 失敗 (network / auth / not found) → no-op + stderr に1行警告

## 6. 書き戻し

両方が atomic に成功した時のみ commit。片方失敗なら全 rollback。

### 6.1 task frontmatter

- `status: review` → `status: done`
- `updated: "YYYY-MM-DD"` → 今日の日付に更新
- `epic_promoted` は触らない (知識昇格は `/next` 側責務)
- 書き換え対象は frontmatter ブロック (`^---$` 〜 次の `^---$`) のみ。本文は不可侵

### 6.2 `_epic.md` タイムライン追記

- task frontmatter の `epic:` 値から `<epic>/_epic.md` を解決
- `## タイムライン` テーブルの末尾(`|---|---|---|` 以降の最終行の次)に
  `| YYYY-MM-DD | #<id> | マージ完了 |` を1行追加
- 既に同じ `#<id>` + `マージ完了` 行があれば**idempotent skip** (二重実行安全)

## 7. Verifier (差分検査)

書き戻し**直後**、commit する前に `git diff` を取って機械的に検査する。

```bash
diff_output=$(git diff --unified=0)  # タスクリポのルートで実行
```

許容パターン (これ以外があれば abort & rollback):

1. task ファイル: `status: review` → `status: done` の1行置換のみ
2. task ファイル: `updated: "..."` の1行置換のみ
3. `_epic.md`: タイムラインテーブルへの `| <date> | #<id> | マージ完了 |` 1行追加のみ

検査方法 (疑似):

```bash
# 許容外の hunk があれば exit 1
git diff --unified=0 -- . | awk '
  /^@@/ { hunk++; next }
  /^[+-]/ && !/^(\+\+\+|---)/ {
    if ($0 !~ /^[+-]status: (review|done)$/ \
     && $0 !~ /^[+-]updated: "[0-9-]+"$/ \
     && $0 !~ /^\+\| [0-9-]+ \| #([a-z][a-z0-9]*-)?[0-9]+ \| マージ完了 \|$/) {
       print "unexpected:", $0; bad=1
    }
  }
  END { exit bad }
'
```

abort 時挙動: `git checkout -- <touched files>` で書き戻しを破棄 + stderr 出力。
**自動 commit はしない**。書き戻しは作業ツリー上にだけ反映し、ユーザーが
`bin/regen-*` の PostToolUse hook 経由 or 手動 commit する想定
(タスクリポ 側の運用慣習に従う)。

## 8. 失敗時挙動 (まとめ)

| 状況 | 挙動 |
|---|---|
| `gh` コマンド非存在 / 認証切れ | no-op + stderr 警告 1 行 |
| PR URL 抽出失敗 | skip + stdout `[skip] #id no PR URL` |
| `state: OPEN` | 静かに skip |
| `state: CLOSED` (unmerged) | 据え置き + stdout `[hold] #id PR closed without merge` |
| `state: MERGED` で書き戻し成功 | stdout `[done] #id closed (PR #N merged)` |
| Verifier が想定外 diff 検知 | rollback + stderr + 非 0 exit |
| `_epic.md` が無い | task 側は更新せず skip + stderr (整合性優先) |

`--all` 時は1件失敗で全停止せず、件ごとに try/continue。最後にサマリ出力。

## 9. 何をループ化しないか (再掲)

- マージ操作 (`gh pr merge`)
- CLOSED(unmerged) の自動破棄 / 自動再オープン
- archived 化 (done 後 14 日経過判定)
- 知識昇格 (`## エピック昇格メモ` の `_epic.md` 転記) — これは `/next` の責務

理由: 「機械的 pass/fail が取れる」かつ「判断不要」な遷移だけをループに載せる。
人間の判断が要る箇所を混ぜると Ralph Wiggum loop 化する。

## 10. 構築順上の位置付け

Epic「Loop Agent 導入戦略」の構築順:

1. **①手動1回成功** ← *本 SPEC が対象*: 単発 `bash close-merged.sh 0019` で
   1タスクを review→done に締められることを実機で確認
2. **②skill化**: `skills/close-merged/SKILL.md` + 実装スクリプトを置き
   `/close-merged` で起動可能にする
3. ③ループ化: `/loop 30m /close-merged --all` or `/next` post-hook で連続化 (別タスク)
4. ④スケジュール化: `/schedule` で cron 化 (別タスク)

**③④は本 SPEC のスコープ外**。①が安定して10回連続で破綻ゼロを確認するまで②に進まない。

## 11. Open Questions

仕様確定前に決め切れなかった点。実装着手前にここを潰す。
**※ 2026-06-25 全7件 resolved。下記 §12 Decisions 参照。**

1. **PR URL の保存場所** — 現状 task ファイルに必ず URL が書かれている保証はない。
   `/next` の subagent 出力に URL を確実に残させるか、別フィールド (`pr_url:` frontmatter) を
   足すかで挙動が変わる。frontmatter 化したほうが grep が安定するが既存タスクへの後付けが要る。
2. **タイムライン日付の出所** — マージ実日 (`mergedAt`) を JST 変換するか、スクリプト実行日を使うか。
   Epic の他行は実行日ベースなので統一するなら後者だが、`mergedAt` のほうが事実として正確。
3. **commit 自動化の是非** — verifier 通過後に タスクリポ 側で自動 `git add` + commit するか、
   作業ツリーに残してユーザー判断に委ねるか。タスクリポ は personal repo なので自動 commit でも
   実害は薄いが、③ループ化で大量に commit が積まれる懸念あり。MVP は手動 commit に倒す案。
4. **`--all` 時の並列度** — `gh pr view` を直列で叩くと N 件で N*0.5s 程度かかる。並列化するか
   どうかは件数次第 (review が常時 5 件未満なら直列で十分)。
5. **`_epic.md` が複数ある case** — 1 task が複数 epic に紐づく運用は無い想定だが、`epic:` 値の
   検証 (実在ディレクトリかどうか) はやるか。やらないとタイポで silent skip になる。
6. **Verifier の許容パターンを bash で書くか別言語に切るか** — bash の awk 縛りは将来の拡張で
   壊れやすい。Python or Node にしても良いが、依存を増やすと skill 化時に環境差で詰まる。
   MVP は bash + awk、②skill化のタイミングで判断見直し。
7. **dry-run モード** — `--dry-run` で「書き戻し内容を stdout に出すだけ」モードを持たせるかどうか。
   MVP に含めるなら verifier が常に diff を出してくれるので実装は軽い。

---

## 12. Decisions (resolved 2026-06-25)

§11 Open Questions の全7件について、以下のとおり確定。実装は本セクションに従うこと。

| # | Open Question | Decision | 理由 |
|---|---|---|---|
| 1 | PR URL の保存場所 (本文 grep vs frontmatter化) | **本文 grep MVP**。task 本文の作業ログ行 `- YYYY-MM-DD: PR作成 <URL>` を正規表現で抽出 | MVP 最短。frontmatter 化すると過去タスクを遡って手で埋める必要があり初期コストが高い。後で必要になれば移行可 |
| 2 | 日付の出所 (`mergedAt` vs 実行日) | **`mergedAt` を採用** | 実行日だと再実行や遅延実行で日付がブレる。`mergedAt` は GitHub 側の事実で再現性あり |
| 3 | 自動 commit 是非 | **no-commit (デフォルト)**。書き換えは作業ツリーに残し、人間が lazygit 等で確認後に commit | AI の暴走で git history が AI commit だらけになるリスクを回避。`/next` の PR 作成と違い、ここはタスク管理リポ自体への変更なので慎重に |
| 4 | `--all` 並列度 | **直列実行で確定**。`grep -lR '^status: review' .` (タスクリポのルートで実行) の結果を1件ずつ順に処理 | review 状態のタスクは常時せいぜい数件規模。並列化の旨味なし。`gh` API のレートリミット回避にもなる |
| 5 | epic 実在検証 | **task の frontmatter `epic:` フィールドからパスを組み立て、ファイル存在チェック必須**。無ければ skip + stderr 警告 | epic 名のリネームやタイポで黙って失敗するのを防ぐ |
| 6 | Verifier 実装言語 | **bash + awk + diff で MVP 実装**。Python/Node には逃げない | 依存を増やすと skill 化時に環境差で詰まる。許容パターンが3種類しかないので awk で十分。複雑化したら ③ループ化のタイミングで再評価 |
| 7 | dry-run モード | **`--dry-run` フラグを MVP に含める**。書き戻し内容を unified diff で stdout に出すだけ | verifier が元々 diff を出すので実装コストほぼゼロ。①手動1回成功フェーズで安全に試せる |

### 派生決定
- **PR URL 抽出の正規表現**: `https://github\.com/[^/[:space:]]+/[^/[:space:]]+/pull/[0-9]+` を作業ログ行から `grep -oE` で1件目を採用。複数あれば最後の出現(=最新)を優先
- **`mergedAt` の日付化**: `gh pr view --json mergedAt -q .mergedAt` → ISO8601 (`YYYY-MM-DDTHH:MM:SSZ`) の形式を確かめて、日付部 (UTC) のみを文字列から切り出す。`date` は BSD/GNU でオプションが違うため使わない
- **CLOSED (unmerged) 通知の出し方**: stdout に `[skip] #<id> PR is CLOSED but not merged: <url>` を1行。stderr ではなく stdout で出して `/close-merged --all` の出力で一覧化できるようにする

### Open Questions 全件 resolved につき、次ステップは ②skill化
構築順 ①手動1回成功 → ②skill化 → ③ループ化 → ④スケジュール化 のうち、本仕様で **① の単発スクリプト** が記述完了。次タスクで以下を実装する:

1. `bin/close-merged` (bash) を実装 — 単一タスクID指定 / `--all` / `--dry-run` 対応
2. 手動で review 状態の既存タスクに対して1回 reliable run (③ループ化はまだしない)
3. 運用知見が溜まったら `.claude/skills/close-merged/SKILL.md` を書いて ②skill化完了
