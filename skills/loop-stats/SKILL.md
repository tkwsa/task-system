---
name: loop-stats
description: わんこそば loop の accept rate / 反復回数 / 領域別 done 数を集計する。ループ設計を見直したいときに叩く
---

# loop-stats

わんこそば loop がちゃんと "cost per accepted change" を稼いでいるかを可視化する skill。
無題.txt 記事の "measure accepted rate, not tokens" に対応。

## 使い方

```
/loop-stats           # 全領域まとめて
/loop-stats <epic>    # 特定 epic のみ
```

## 出す指標

`**/tasks/*.md` を frontmatter + `## 試行ログ` パースで集計:

1. **status 分布**: todo / doing / review / blocked / done / archived の件数
2. **accept rate**: `done / (done + blocked)`
3. **平均反復回数**: done タスクの `## 試行ログ` の「試行N」最大値の平均
4. **一発 green 率**: 試行1 で成功した done タスクの割合
5. **領域別 top-3 詰まり**: blocked が多い epic

## 実装

pure bash + awk で タスクリポ を走査すれば足りる。MCP や外部 API は使わない。

```bash
find . -path '*/tasks/*.md' -not -path './.*' \
  | while read f; do
      status=$(awk '/^status:/{print $2; exit}' "$f" | tr -d '"')
      trials=$(grep -c '^- 試行[0-9]' "$f" || echo 0)
      echo "$status $trials $f"
    done
```

出力はターミナルにテーブルで。永続化はしない（欲しくなったら後で追加）。

## いつ使わない

- 1〜2 タスクしか回してないとき（統計として意味がない）
- ダッシュボード化を求められたとき → 別 skill を作る
