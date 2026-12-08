#!/usr/bin/env bash
input=$(cat)

# ANSI color codes. Real ESC bytes, not "\033" literals: the output is emitted
# with printf '%s', so Windows paths like C:\Users\... survive verbatim.
BLACK=$'\033[38;5;0m'
RED=$'\033[38;5;1m'
GREEN=$'\033[38;5;2m'
YELLOW=$'\033[38;5;3m'
BLUE=$'\033[38;5;4m'
MAGENTA=$'\033[38;5;5m'
CYAN=$'\033[38;5;6m'
WHITE=$'\033[38;5;7m'
GRAY=$'\033[38;5;8m'
BRIGHT_RED=$'\033[38;5;9m'
BRIGHT_GREEN=$'\033[38;5;10m'
BRIGHT_YELLOW=$'\033[38;5;11m'
BRIGHT_BLUE=$'\033[38;5;12m'
BRIGHT_MAGENTA=$'\033[38;5;13m'
BRIGHT_CYAN=$'\033[38;5;14m'
BRIGHT_WHITE=$'\033[38;5;15m'

# Claude brand orange (#D97757), 24-bit with a 256-color fallback.
# Windows Terminal sets WT_SESSION but not COLORTERM.
if [[ "$COLORTERM" == truecolor || "$COLORTERM" == 24bit || -n "$WT_SESSION" ]]; then
  CLAUDE_ORANGE=$'\033[38;2;217;119;87m'
else
  CLAUDE_ORANGE=$'\033[38;5;173m'
fi

RESET=$'\033[0m'

# Nerd Font icons
ICON_WORKTREE=$'\U000F0645' # nf-md-file_tree
ICON_GITHUB=$'\uF09B'       # nf-fa-github
ICON_GITLAB=$'\uF296'       # nf-fa-gitlab
ICON_CLAUDE=$'\uEC82'       # nf-cod-claude (Nerd Fonts 3.5+)

# Extract every field in one jq call. Fields are joined with the ASCII unit
# separator (\x1f): unlike tab, it is not IFS whitespace, so empty fields survive.
IFS=$'\x1f' read -r \
  VERSION CURRENT_DIR MODEL_DISPLAY_NAME EFFORT_LEVEL THINKING_ENABLED FAST_MODE \
  REPO REPO_HOST WORKTREE_NAME PR_NUMBER PR_REVIEW_STATE \
  SESSION_ID TOTAL_COST_USD TOTAL_LINES_ADDED TOTAL_LINES_REMOVED \
  CONTEXT_WINDOW_SIZE CURRENT_TOKENS CONTEXT_USED_PCT CACHE_HIT_RATIO CACHE_WARM \
  FIVE_HOUR_PCT FIVE_HOUR_RESET SEVEN_DAY_PCT SEVEN_DAY_RESET SPEND_LIMIT_PCT SPEND_LIMIT_RESET \
  < <(jq -r '[
    .version,
    .workspace.current_dir,
    (.model.display_name // "Claude"),
    .effort.level,
    (if .thinking.enabled then 1 else null end),
    (if .fast_mode then 1 else null end),
    (.workspace.repo | if .owner and .name then "\(.owner)/\(.name)" else null end),
    .workspace.repo.host,
    # worktree.* is set for --worktree sessions; workspace.git_worktree for any linked git worktree
    (.worktree.name // .workspace.git_worktree),
    .pr.number,
    .pr.review_state,
    .session_id,
    (.cost.total_cost_usd // 0),
    (.cost.total_lines_added // 0),
    (.cost.total_lines_removed // 0),
    (.context_window.context_window_size // 0),
    (.context_window.current_usage | if . == null then null
      else (.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0) end),
    # percentage reported by Claude Code; null early in a session
    (.context_window.used_percentage | if . == null then null else round end),
    (.prompt_cache.hit_ratio | if . == null then null else . * 100 | round end),
    (.prompt_cache.warm | if . == null then null else tostring end),
    # Subscription rate limits: only present for Claude.ai Pro/Max (or a spend-limit
    # gateway), and only after the first API response.
    .rate_limits.five_hour.used_percentage,
    .rate_limits.five_hour.resets_at,
    .rate_limits.seven_day.used_percentage,
    .rate_limits.seven_day.resets_at,
    .rate_limits.spend_limit.used_percentage,
    .rate_limits.spend_limit.resets_at
  ] | map(. // "" | tostring) | join("\u001f")' <<<"$input")

# Defaults in case jq failed (e.g. malformed input)
: "${MODEL_DISPLAY_NAME:=Claude}" "${TOTAL_COST_USD:=0}" "${TOTAL_LINES_ADDED:=0}" "${TOTAL_LINES_REMOVED:=0}" "${CONTEXT_WINDOW_SIZE:=0}"
[ -n "$CURRENT_DIR" ] || CURRENT_DIR=$PWD

# Get git branch using $CURRENT_DIR as the working directory
# (empty outside a repo; --show-current prints nothing on a detached HEAD, so
# fall back to the short hash)
get_git_branch() {
  local branch
  branch=$(git -C "$CURRENT_DIR" branch --show-current 2>/dev/null)
  [ -n "$branch" ] || branch=$(git -C "$CURRENT_DIR" rev-parse --short HEAD 2>/dev/null)
  printf '%s' "$branch"
}

GIT_BRANCH=$(get_git_branch)

progress_bar() {
  local pct="${1:-0}" width="${2:-10}" filled empty
  [[ "$pct" =~ ^[0-9]+$ ]] || pct=0
  ((pct > 100)) && pct=100
  filled=$((pct * width / 100))
  empty=$((width - filled))
  printf '%*s' "$filled" '' | tr ' ' '='
  printf '%*s' "$empty" '' | tr ' ' '-'
}

# Display width of a string: strip ANSI color codes, then count terminal columns
visible_width() {
  printf '%s' "$1" | sed 's/\x1b\[[0-9;]*m//g' | wc -L
}

format_number() {
  local n="$1" result=""
  while [ ${#n} -gt 3 ]; do
    result=",${n: -3}${result}"
    n="${n:0:${#n}-3}"
  done
  echo "${n}${result}"
}

format_reset() {
  local epoch="$1" fmt="$2"
  [ -n "$epoch" ] && date -d "@$epoch" +"$fmt" 2>/dev/null
}

# label, used_percentage, resets_at (epoch), date format for the reset time
rate_limit_segment() {
  local label="$1" pct_raw="$2" reset_epoch="$3" fmt="$4"
  [ -z "$pct_raw" ] && return
  local pct=$(printf '%.0f' "$pct_raw")
  local color="$GREEN"
  if ((pct >= 90)); then
    color="$BRIGHT_RED"
  elif ((pct >= 70)); then
    color="$BRIGHT_YELLOW"
  fi
  local reset=$(format_reset "$reset_epoch" "$fmt")
  printf '%s' "${GRAY}${label}${RESET} ${color}${pct}%${RESET} [$(progress_bar "$pct" 8)]${reset:+ ${GRAY}(${reset})${RESET}} "
}

# Join a left and a right part with enough spaces to push the right part to the
# right edge. Claude Code pipes stdout (so tput can't see the terminal) but
# exports COLUMNS; per the docs, keep each line at least 4 columns narrower than
# the terminal or it gets truncated with "...". Falls back to one space.
align_line() {
  local left="$1" right="$2" gap=1
  if [ -z "$right" ]; then
    printf '%s' "$left"
    return
  fi
  if ((${COLUMNS:-0} > 0)); then
    local free=$((COLUMNS - 4 - $(visible_width "$left") - $(visible_width "$right")))
    ((free > 1)) && gap=$free
  fi
  printf '%s%*s%s' "$left" "$gap" '' "$right"
}

# Line 1: 'claude icon' 'user@host' 'path' 'repo' 'branch' 'worktree' 'PR' <spacer> 'model' 'fast' 'effort' 'thinking' 'version'
# Show $HOME as ~ (only on a path-component boundary)
case "$CURRENT_DIR" in
"$HOME") DISPLAY_DIR="~" ;;
"$HOME"/*) DISPLAY_DIR="~${CURRENT_DIR#"$HOME"}" ;;
*) DISPLAY_DIR="$CURRENT_DIR" ;;
esac
# $USER and bash's $HOSTNAME avoid spawning whoami/hostname on every update
left="${CLAUDE_ORANGE}${ICON_CLAUDE}${RESET} ${CYAN}[${USER:-$(id -un)}@${HOSTNAME%%.*}] ${DISPLAY_DIR}${RESET}"
if [ -n "$REPO" ]; then
  case "$REPO_HOST" in
  github.com) repo_icon="${ICON_GITHUB} " ;;
  gitlab.com) repo_icon="${ICON_GITLAB} " ;;
  *) repo_icon="" ;;
  esac
  left="${left} ${GRAY}(${repo_icon}${REPO})${RESET}"
fi
[ -n "$GIT_BRANCH" ] && left="${left} ${RED}:: ${GIT_BRANCH}${RESET}"
[ -n "$WORKTREE_NAME" ] && left="${left} ${MAGENTA}${ICON_WORKTREE} ${WORKTREE_NAME}${RESET}"
if [ -n "$PR_NUMBER" ]; then
  case "$PR_REVIEW_STATE" in
  approved) pr_color="$GREEN" ;;
  changes_requested) pr_color="$BRIGHT_RED" ;;
  *) pr_color="$YELLOW" ;;
  esac
  left="${left} ${BLUE}#${PR_NUMBER}${RESET}${PR_REVIEW_STATE:+ ${pr_color}${PR_REVIEW_STATE//_/ }${RESET}}"
fi

right="${CLAUDE_ORANGE}${MODEL_DISPLAY_NAME}${RESET}"
[ -n "$FAST_MODE" ] && right="${right} ${CLAUDE_ORANGE}fast${RESET}"
[ -n "$EFFORT_LEVEL" ] && right="${right} ${CLAUDE_ORANGE}${EFFORT_LEVEL}${RESET}"
[ -n "$THINKING_ENABLED" ] && right="${right} ${CLAUDE_ORANGE}(thinking)${RESET}"
right="${right} ${GREEN}(v${VERSION})${RESET}"

line1=$(align_line "$left" "$right")

# Line 2: 'context' · 'cache' · 'lines +/-' · 'cost' <spacer> '5h limit' '7d limit' 'spend limit' '[session id]'
DOT="${GRAY}·${RESET}"

# Current context = input + cache creation + cache read tokens of the last request
context_seg=""
if [ -n "$CURRENT_TOKENS" ] && ((CONTEXT_WINDOW_SIZE > 0)); then
  PERCENT_USED=${CONTEXT_USED_PCT:-$((CURRENT_TOKENS * 100 / CONTEXT_WINDOW_SIZE))}
  context_seg="$(format_number "$CURRENT_TOKENS")/$(format_number "$CONTEXT_WINDOW_SIZE") ($PERCENT_USED%)"
fi

# Prompt cache: hit ratio, green while warm, yellow "cold" once the TTL lapsed
cache_seg=""
if [ -n "$CACHE_HIT_RATIO" ] || [ -n "$CACHE_WARM" ]; then
  cache_color="$GREEN"
  cache_text=""
  [ -n "$CACHE_HIT_RATIO" ] && cache_text="${CACHE_HIT_RATIO}%"
  if [ "$CACHE_WARM" = "false" ]; then
    cache_color="$BRIGHT_YELLOW"
    cache_text="${cache_text:+${cache_text} }cold"
  fi
  [ -n "$cache_text" ] && cache_seg="${GRAY}cache${RESET} ${cache_color}${cache_text}${RESET}"
fi

lines_seg=""
if [ "$TOTAL_LINES_ADDED" != "0" ] || [ "$TOTAL_LINES_REMOVED" != "0" ]; then
  lines_seg="("
  [ "$TOTAL_LINES_ADDED" != "0" ] && lines_seg="${lines_seg}${BRIGHT_GREEN}+${TOTAL_LINES_ADDED}${RESET}"
  [ "$TOTAL_LINES_ADDED" != "0" ] && [ "$TOTAL_LINES_REMOVED" != "0" ] && lines_seg="${lines_seg}, "
  [ "$TOTAL_LINES_REMOVED" != "0" ] && lines_seg="${lines_seg}${BRIGHT_RED}-${TOTAL_LINES_REMOVED}${RESET}"
  lines_seg="${lines_seg})"
fi

cost_seg="${BRIGHT_YELLOW}\$$(printf '%.3f' "$TOTAL_COST_USD")${RESET}"

# Join the segments that are present; sep is put before a segment unless it comes first
left=""
for pair in "context_seg:" "cache_seg:$DOT" "lines_seg:$DOT" "cost_seg:$DOT"; do
  name=${pair%%:*}
  seg=${!name}
  [ -z "$seg" ] && continue
  sep=${pair#*:}
  left="${left:+${left} ${sep:+${sep} }}${seg}"
done

right=""
right="${right}$(rate_limit_segment '5h' "$FIVE_HOUR_PCT" "$FIVE_HOUR_RESET" '%H:%M')"
right="${right}$(rate_limit_segment '7d' "$SEVEN_DAY_PCT" "$SEVEN_DAY_RESET" '%a %H:%M')"
right="${right}$(rate_limit_segment '$' "$SPEND_LIMIT_PCT" "$SPEND_LIMIT_RESET" '%b %-d')"

right="${right}${GRAY}[${SESSION_ID:0:8}]${RESET}"

line2=$(align_line "$left" "$right")

printf '%s\n%s\n' "$line1" "$line2"
