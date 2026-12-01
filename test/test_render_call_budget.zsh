#!/usr/bin/env zsh
# Test suite: function calls per render stay within budget. On Linux zsh 5.9 each call
# costs ~8 us, so a new per-segment helper layer shows up here before it shows in timing.

set -e

SCRIPT_DIR="${${(%):-%x}:A:h}"
REPO_ROOT="${SCRIPT_DIR:h}"

typeset -i passed=0
typeset -i failed=0

assert_within() {
  local actual="$1"
  local limit="$2"
  local desc="$3"
  if (( actual > 0 && actual <= limit )); then
    (( passed += 1 ))
    print -P "  %F{10}✓%f ${desc} (${actual} <= ${limit})"
  else
    (( failed += 1 ))
    print -P "  %F{9}✗%f ${desc} (got ${actual}, budget 1..${limit})"
  fi
}

# Fresh process per preset: zprof can report nothing after profiled functions are redefined.
calls_per_render() {
  local work_dir
  work_dir="$(mktemp -d)"
  REPLY=$(cd "$work_dir" && env -u SSH_CLIENT -u SSH_TTY -u SSH_CONNECTION -u VIRTUAL_ENV \
    -u CONDA_DEFAULT_ENV -u POETRY_ACTIVE -u IN_NIX_SHELL -u DIRENV_DIR \
    zsh -f -c '
      zmodload zsh/zprof
      source "$1/zline.zsh"
      zline preset "$2" --no-osc
      zline init >/dev/null
      COLUMNS=120
      zline_render
      zprof -c
      for (( i = 0; i < 10; i++ )); do zline_render; done
      zprof
    ' _ "$REPO_ROOT" "$1" | awk '/^ *[0-9]+\)/ && !seen[$NF]++ { total += $2 } END { print int(total / 10) }')
  rm -rf "$work_dir"
}

print -P "%F{14}Running Render Call Budget Tests:%f"

calls_per_render lean
assert_within "$REPLY" 20 "lean render function calls"
calls_per_render classic
assert_within "$REPLY" 24 "classic render function calls"

print -P "\n%F{14}Render Call Budget Summary: %F{10}${passed} passed%f, %F{9}${failed} failed%f"

if (( failed > 0 )); then
  exit 1
fi
