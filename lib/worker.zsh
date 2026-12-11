zmodload -F zsh/datetime p:EPOCHSECONDS 2>/dev/null
zmodload -F zsh/system b:sysopen p:sysparams 2>/dev/null

typeset -g _zline_worker_pid=0
typeset -g _zline_worker_req_fd=-1
typeset -g _zline_worker_res_fd=-1
typeset -gi _zline_worker_seq=0
typeset -gi _zline_worker_last_acked=0
typeset -gi _zline_worker_sent_at=0
typeset -gi _zline_worker_timeout=5
typeset -g _zline_worker_pending_dir=""

_zline_worker_git_task() {
  local seq="$1"
  local dir="$2"

  if [[ "$_zline_git_provider" != "cli" && $+functions[_zline_git_provider_${_zline_git_provider}] -eq 1 ]]; then
    "_zline_git_provider_${_zline_git_provider}" "$seq" "$dir"
    return $?
  fi

  local -i staged=0 unstaged=0 untracked=0 ahead=0 behind=0 conflicts=0
  local branch=""

  local raw
  raw=$(GIT_OPTIONAL_LOCKS=0 git -C "$dir" status --porcelain=v2 --branch --untracked-files="$_zline_git_untracked" 2>/dev/null) || {
    print -r -- "${seq}:git:none:0:0:0:0:0:0:${dir}"
    return 0
  }

  local line
  while IFS= read -r line; do
    case "${line[1]}" in
      "#")
        if [[ "$line" == "# branch.head "* ]]; then
          branch="${line#\# branch.head }"
        elif [[ "$line" == "# branch.ab "* ]]; then
          local ab="${line#\# branch.ab }"
          local -a ab_parts=(${=ab})
          ahead="${ab_parts[1]#+}"
          behind="${ab_parts[2]#-}"
        fi
        ;;
      "1"|"2")
        local xy="${line[3,4]}"
        [[ "${xy[1]}" != "." ]] && (( staged += 1 ))
        [[ "${xy[2]}" != "." ]] && (( unstaged += 1 ))
        ;;
      "u")
        (( conflicts += 1 ))
        ;;
      "?")
        (( untracked += 1 ))
        ;;
    esac
  done <<< "$raw"

  print -r -- "${seq}:git:${branch}:${staged}:${unstaged}:${untracked}:${ahead}:${behind}:${conflicts}:${dir}"
}

_zline_worker_loop() {
  local -i fd="$1"
  local line next
  while read -u "$fd" -r line; do
    while read -t 0 -u "$fd" -r next; do
      line="$next"
    done
    local seq="${line%%:*}"
    local rest="${line#*:}"
    local type="${rest%%:*}"
    local dir="${rest#*:}"

    if [[ "$type" == "git" ]]; then
      _zline_worker_git_task "$seq" "$dir"
    fi
  done
}

_zline_worker_run() {
  emulate -L zsh
  setopt localtraps
  local tmpdir
  tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/zline-worker.XXXXXX") || return 1
  trap "rm -rf -- ${(q)tmpdir}" EXIT
  trap 'exit 0' HUP TERM
  trap '' PIPE

  local pipe="$tmpdir/req" req
  mkfifo "$pipe" || return 1
  print -r -- "$pipe" || return 1
  sysopen -r -o cloexec -u req "$pipe" || return 1
  _zline_worker_loop "$req"
}

_zline_worker_connect() {
  emulate -L zsh
  local fd="$1" pipe
  if ! read -u "$fd" -r pipe ||
     ! sysopen -w -o cloexec -u _zline_worker_req_fd "$pipe"; then
    _zline_worker_stop
    return 1
  fi
  if _zline_has_zle; then
    zle -F "$fd" _zline_worker_zle_handler
  fi
  local dir="$_zline_worker_pending_dir"
  [[ -z "$dir" ]] || _zline_worker_send git "$dir"
}

_zline_worker_start() {
  emulate -L zsh
  (( _zline_worker_pid > 0 )) && return 0
  if [[ "$1" != "--force" ]] && ! _zline_has_zle; then
    return 0
  fi

  _zline_worker_pending_dir=""
  exec {_zline_worker_res_fd}< <(_zline_worker_run </dev/null 2>/dev/null)
  _zline_worker_pid=$sysparams[procsubstpid]
  if [[ "$1" == "--force" ]]; then
    _zline_worker_connect "$_zline_worker_res_fd"
  else
    zle -F "$_zline_worker_res_fd" _zline_worker_connect
  fi
}

_zline_worker_stop() {
  if (( _zline_worker_req_fd >= 0 )); then
    exec {_zline_worker_req_fd}>&-
    _zline_worker_req_fd=-1
  fi

  if (( _zline_worker_res_fd >= 0 )); then
    if _zline_has_zle; then
      zle -F "$_zline_worker_res_fd" 2>/dev/null
    fi
    exec {_zline_worker_res_fd}<&-
    _zline_worker_res_fd=-1
  fi

  if (( _zline_worker_pid > 0 )); then
    (( $+commands[pkill] )) && { pkill -TERM -P "$_zline_worker_pid" 2>/dev/null || true; }
    kill -TERM "$_zline_worker_pid" 2>/dev/null || true
    _zline_worker_pid=0
  fi
}

zline_hook add zshexit _zline_worker_stop

_zline_worker_restart() {
  _zline_worker_stop
  _zline_worker_last_acked=$_zline_worker_seq
  if _zline_has_zle; then
    _zline_worker_start
  else
    _zline_worker_start --force
  fi
}

_zline_worker_send() {
  local type="$1"
  local dir="$2"
  if (( _zline_worker_req_fd < 0 )); then
    (( _zline_worker_pid > 0 )) || return 1
    _zline_worker_pending_dir="$dir"
    return 0
  fi

  if (( _zline_worker_seq > _zline_worker_last_acked )); then
    if (( EPOCHSECONDS - _zline_worker_sent_at > _zline_worker_timeout )); then
      _zline_worker_restart || return 1
      if (( _zline_worker_req_fd < 0 )); then
        _zline_worker_pending_dir="$dir"
        return 0
      fi
    elif [[ "$dir" == "$_zline_worker_pending_dir" ]]; then
      return 0
    fi
  fi

  (( _zline_worker_seq += 1 ))
  _zline_worker_pending_dir="$dir"
  _zline_worker_sent_at=$EPOCHSECONDS
  print -u "$_zline_worker_req_fd" -r -- "${_zline_worker_seq}:${type}:${dir}"
}

_zline_worker_apply_reply() {
  local reply="$1"
  local -a parts=("${(@s/:/)reply}")
  local -i seq="${parts[1]}"
  local type="${parts[2]}"

  REPLY=0
  (( seq < _zline_worker_last_acked )) && return 0
  _zline_worker_last_acked=$seq

  local -i has_changed=0
  if [[ "$type" == "git" ]]; then
    local n_dir="${reply#*:*:*:*:*:*:*:*:*:}"
    [[ "$n_dir" == "$reply" || -z "$n_dir" ]] && n_dir="$_zline_worker_pending_dir"
    local n_branch="${parts[3]}"
    local n_staged="${parts[4]:-0}"
    local n_unstaged="${parts[5]:-0}"
    local n_untracked="${parts[6]:-0}"
    local n_ahead="${parts[7]:-0}"
    local n_behind="${parts[8]:-0}"
    local n_conflicts="${parts[9]:-0}"

    if [[ "$_zline_git_cache_valid" != "1" || \
          "$_zline_git_cache_dir" != "$n_dir" || \
          "$_zline_git_cache_branch" != "$n_branch" || \
          "$_zline_git_cache_staged" != "$n_staged" || \
          "$_zline_git_cache_unstaged" != "$n_unstaged" || \
          "$_zline_git_cache_untracked" != "$n_untracked" || \
          "$_zline_git_cache_ahead" != "$n_ahead" || \
          "$_zline_git_cache_behind" != "$n_behind" || \
          "$_zline_git_cache_conflicts" != "$n_conflicts" ]]; then
      has_changed=1
    fi

    _zline_git_cache_dir="$n_dir"
    _zline_git_cache_branch="$n_branch"
    _zline_git_cache_staged="$n_staged"
    _zline_git_cache_unstaged="$n_unstaged"
    _zline_git_cache_untracked="$n_untracked"
    _zline_git_cache_ahead="$n_ahead"
    _zline_git_cache_behind="$n_behind"
    _zline_git_cache_conflicts="$n_conflicts"
    _zline_git_cache_valid=1
    (( seq >= _zline_worker_seq )) && _zline_git_cache_stale=0
  fi
  REPLY=$has_changed
}

_zline_worker_zle_handler() {
  local fd="$1"
  local reply=""
  if read -u "$fd" -r reply; then
    _zline_worker_apply_reply "$reply"
    local -i has_changed=$REPLY
    if (( has_changed == 1 )); then
      zline_render
      zle reset-prompt 2>/dev/null
    fi
  else
    zle -F "$fd"
  fi
}
