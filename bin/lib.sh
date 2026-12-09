#!/usr/bin/env bash
# 共通ライブラリ: タスク管理システムの全スクリプトから source して使う。
# bash 3.2 (macOS標準) で動くこと。連想配列・mapfile は使わない。

# タスク管理のルート。環境変数で上書き可能。
# 既定は「呼び出された bin/ の親」。タスクリポの bin/* は共有リポ（task-system）の実体への symlink なので、
# symlink を解決せずに求めることで呼び出し元のタスクリポがルートになる。
# ルートの決め方はここ 1 箇所に置く。各スクリプトは SCRIPT_DIR（絶対パス）経由で source する。
# 絶対パスなら fork せずに求める（on-task-edit は Edit/Write ごとに走る hook のため）。
_lib_src="${BASH_SOURCE[0]}"
case "$_lib_src" in
  /*/*) _lib_bin_dir="${_lib_src%/*}" ;;
  *)    _lib_bin_dir="$(cd "$(dirname "$_lib_src")" && pwd)" ;;
esac
TASKS_ROOT="${TASKS_ROOT:-${_lib_bin_dir%/*}}"

# tasks_root_ok
#   TASKS_ROOT がタスクリポか（目印の AGENTS.md があるか）。task-system の実体を直接実行したときに
#   task-system 側をルートとして黙って動かないようにするための判定。
tasks_root_ok() { [ -f "$TASKS_ROOT/AGENTS.md" ]; }

# require_tasks_root
#   tasks_root_ok でなければエラーを出して終了する。
require_tasks_root() {
  tasks_root_ok && return 0
  echo "ERROR: $TASKS_ROOT はタスクリポではない（AGENTS.md が無い）。タスクリポの bin/ から実行すること" >&2
  exit 1
}

# tasks_env_get KEY
#   タスクリポの .claude/task-system.env（KEY=value 形式）から値を取り出す。無ければ空文字。
tasks_env_get() {
  [ -f "$TASKS_ROOT/.claude/task-system.env" ] || return 0
  sed -n "s/^$1=//p" "$TASKS_ROOT/.claude/task-system.env" 2>/dev/null | tail -1
}

# タスク id の形式（ERE）。2 形式を両方受け付ける。
#   - 接頭辞付き: 「人ごとの接頭辞-4桁の個人連番」（例: alice-0001）。複数人で 1 つのタスクリポを共有するとき用。
#     各自が自分の接頭辞の中だけで採番するので、互いの変更を pull していなくても衝突しない
#   - 接頭辞なし: 従来の4桁グローバル連番（例: 0001）。1 人で使うタスクリポと既存タスク用
# 接頭辞にハイフンを許さないのは、ファイル名 {id}-{slug} から id を一意に切り出すため
# （許すと alice-0001-fix-2026-... の切れ目が決まらない）。
TASK_ID_ERE='([a-z][a-z0-9]*-)?[0-9]{4}'

# task_id_from_filename FILE
#   タスクファイルのパス（またはファイル名）から id を取り出す。形式に合わなければ空文字。
#   直後の区切り `-` まで含めて一致させる（00012-foo.md を 0001 と誤って切り出さないため）。
task_id_from_filename() {
  local b="${1##*/}"
  printf '%s\n' "$b" | { grep -oE "^${TASK_ID_ERE}-" || true; } | sed 's/-$//'
}

# task_id_prefix
#   .claude/task-system.env の TASK_ID_PREFIX を返す。未設定なら空文字（従来のグローバル連番）。
#   形式（英小文字始まりの英小文字・数字）に合わなければエラーで終了する。
task_id_prefix() {
  local p
  p="$(tasks_env_get TASK_ID_PREFIX)"
  if [ -n "$p" ] && ! printf '%s\n' "$p" | grep -qE '^[a-z][a-z0-9]*$'; then
    echo "ERROR: TASK_ID_PREFIX='$p' は使えない。英小文字で始まる英小文字・数字のみ（ハイフン不可）" >&2
    exit 1
  fi
  printf '%s\n' "$p"
}

# check_slack_posted FILE
#   daily / weekly-review skill が Slack 投稿後に FILE 末尾へ書く slack-posted マーカーで、
#   ヘッドレス実行の成否を判定する（claude -p は max-turns 打ち切りでも exit=0 を返すため）。
#   投稿先が未設定のタスクリポでは skill が投稿しないので、成功扱いにする。
check_slack_posted() {
  local file="$1"
  if [ -z "$(tasks_env_get SLACK_TIMES_CHANNEL_ID)" ]; then
    echo "$(date '+%F %T') skip: 投稿先未設定（.claude/task-system.env の SLACK_TIMES_CHANNEL_ID）"
    return 0
  fi
  if grep -q '<!-- slack-posted:' "$file" 2>/dev/null; then
    echo "$(date '+%F %T') posted: $file"
    return 0
  fi
  echo "$(date '+%F %T') FAILED: $file に slack-posted マーカーが無い（Slack 未投稿）" >&2
  return 1
}

# fm_get FILE KEY
#   ファイル先頭の YAML frontmatter (--- で囲まれたブロック) から
#   "key: value" の value を取り出す。前後空白とクオートは除去する。
#   未クオート値の末尾インラインコメント (" # ...") も除去する。
#   見つからなければ空文字。
fm_get() {
  awk -v key="$2" '
    NR==1 && $0=="---" { infm=1; next }
    infm && $0=="---" { exit }
    infm {
      idx=index($0, ":")
      if (idx>0) {
        k=substr($0,1,idx-1)
        gsub(/^[ \t]+|[ \t]+$/,"",k)
        if (k==key) {
          v=substr($0,idx+1)
          gsub(/^[ \t]+|[ \t]+$/,"",v)
          c=substr(v,1,1)
          if (c!="\"" && c!="'"'"'") {
            sub(/[ \t]+#.*$/,"",v)
            gsub(/[ \t]+$/,"",v)
          }
          gsub(/^"|"$/,"",v)
          gsub(/^'"'"'|'"'"'$/,"",v)
          print v
          exit
        }
      }
    }
  ' "$1"
}

# replace_between FILE BEGIN_MARKER END_MARKER CONTENT_FILE
#   FILE 内の BEGIN_MARKER 行と END_MARKER 行の「間」を CONTENT_FILE の中身で
#   差し替える。マーカー行自体は残す。マーカーが無ければ何もしない。
replace_between() {
  local file="$1" begin="$2" end="$3" content="$4" tmp
  tmp="$(mktemp "${TMPDIR:-/tmp}/epic.XXXXXX")"
  if awk -v b="$begin" -v e="$end" -v cf="$content" '
    index($0, b) > 0 {
      print
      while ((getline line < cf) > 0) print line
      close(cf)
      skip=1
      next
    }
    index($0, e) > 0 { skip=0 }
    !skip { print }
  ' "$file" > "$tmp" && [ -s "$tmp" ]; then
    chmod 644 "$tmp"
    mv "$tmp" "$file"
  else
    rm -f "$tmp"
    return 1
  fi
}

# today
#   ローカル日付を YYYY-MM-DD で返す。
today() { date +%F; }

# date_to_epoch DATE(YYYY-MM-DD)
#   その日のローカル 00:00:00 の unix 秒。macOS (BSD date) を先に試し、失敗したら Linux (GNU date) で計算する。
#   BSD date は時刻を省くと実行時点の時刻を流用し、閾値ちょうど付近で数秒ずれて誤判定するため、0 時に固定する。
#   GNU date は "today" や時刻付きも受け付けてしまうので、先に形式を確かめて両 OS とも YYYY-MM-DD 以外は失敗させる。
date_to_epoch() {
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
  date -j -f '%Y-%m-%d' -v0H -v0M -v0S "$1" '+%s' 2>/dev/null || date -d "$1" '+%s' 2>/dev/null
}

# fm_set_updated FILE
#   frontmatter の "updated:" 行を今日の日付に書き換える。無ければ何もしない。
fm_set_updated() {
  local file="$1" d tmp
  d="$(today)"
  tmp="$(mktemp "${TMPDIR:-/tmp}/epic.XXXXXX")"
  if awk -v d="$d" '
    NR==1 && $0=="---" { infm=1; print; next }
    infm && $0=="---" { infm=0; print; next }
    infm && $0 ~ /^updated:/ { print "updated: \"" d "\""; next }
    { print }
  ' "$file" > "$tmp" && [ -s "$tmp" ]; then
    chmod 644 "$tmp"
    mv "$tmp" "$file"
  else
    rm -f "$tmp"
    return 1
  fi
}

# status_rank STATUS
#   ダッシュボードの並び順用ランク。小さいほど上に出す。
status_rank() {
  case "$1" in
    doing)    echo 0 ;;
    review)   echo 1 ;;
    todo)     echo 2 ;;
    blocked)  echo 3 ;;
    done)     echo 4 ;;
    archived) echo 9 ;;
    *)        echo 5 ;;
  esac
}

# priority_rank PRIORITY
#   優先度の並び順用ランク。小さいほど上に出す。未設定は最後。
priority_rank() {
  case "$1" in
    high) echo 0 ;;
    mid)  echo 1 ;;
    low)  echo 2 ;;
    *)    echo 3 ;;
  esac
}

# find_epics
#   TASKS_ROOT 配下のすべての _epic.md のパスを出力する。
#   templates/ と inbox/ と隠しディレクトリは除外する。
find_epics() {
  find "$TASKS_ROOT" \
    \( -path "$TASKS_ROOT/templates" -o -path "$TASKS_ROOT/inbox" -o -name ".*" \) -prune \
    -o -type f -name "_epic.md" -print 2>/dev/null
}
