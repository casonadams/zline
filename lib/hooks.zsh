autoload -Uz add-zsh-hook

typeset -ga _zline_hooks_chpwd=()
typeset -ga _zline_hooks_precmd=()
typeset -ga _zline_hooks_preexec=()
typeset -ga _zline_hooks_zshexit=()
typeset -ga _zline_hooks_pre_render=()
typeset -ga _zline_hooks_post_render=()
typeset -ga _zline_hooks_keymap_select=()
typeset -ga _zline_hooks_line_finish=()

# Rebuilds _zline_hook_run_<event> as a flat list of calls. It runs under the user's
# options, so it uses ${+...} (ksh_arrays-safe) and $+functions_source (no body deparse).
# Generated functions are defined with eval: zsh 5.9 `functions[x]=` corrupts multibyte text.
_zline_hook_build() {
  emulate -L zsh
  local event="$1" var="_zline_hooks_$1" hook_fn body=""
  for hook_fn in "${(@P)var}"; do
    body+="(( \${+functions_source[${(q)hook_fn}]} )) && ${(q)hook_fn} \"\$@\""$'\n'
  done
  eval "_zline_hook_run_$event() {"$'\n'"${body}return 0"$'\n'"}"
}

zline_hook() {
  emulate -L zsh
  local action="$1"
  local event="$2"
  local fn="${3:-}"
  local var="_zline_hooks_${event}"

  if (( ! ${(P)+var} )); then
    return 1
  fi

  case "$action" in
    add)
      local -a cur=("${(@P)var}")
      if (( ${cur[(Ie)$fn]} == 0 )); then
        set -A "$var" "${cur[@]}" "$fn"
        _zline_hook_build "$event"
      fi
      ;;
    remove)
      local -a cur=("${(@P)var}")
      local idx=${cur[(Ie)$fn]}
      if (( idx > 0 )); then
        cur[idx]=()
        set -A "$var" "${cur[@]}"
        _zline_hook_build "$event"
      fi
      ;;
    run)
      shift 2
      "_zline_hook_run_$event" "$@"
      ;;
    *)
      return 1
      ;;
  esac
}

() {
  emulate -L zsh
  local event
  for event in chpwd precmd preexec zshexit pre_render post_render keymap_select line_finish; do
    _zline_hook_build "$event"
  done
}

_zline_on_chpwd() {
  _zline_hook_run_chpwd "$@"
}

zmodload -F zsh/datetime p:EPOCHREALTIME 2>/dev/null
typeset -gi _zline_precmd_count=0
typeset -g _zline_prompt_gap=""
typeset -gF _zline_cmd_start_time=0.0
typeset -gF _zline_last_duration=0.0

_zline_on_precmd() {
  typeset -g _zline_last_exit_code=$?
  if (( _zline_cmd_start_time > 0.0 )); then
    _zline_last_duration=$(( EPOCHREALTIME - _zline_cmd_start_time ))
    _zline_cmd_start_time=0.0
  else
    _zline_last_duration=0.0
  fi
  _zline_prompt_gap=""
  (( _zline_add_newline && _zline_precmd_count > 0 )) && _zline_prompt_gap=$'\n'
  (( _zline_precmd_count += 1 ))
  _zline_hook_run_precmd "$@"
  zline_render
}

_zline_on_preexec() {
  _zline_cmd_start_time=$EPOCHREALTIME
  _zline_hook_run_preexec "$@"
}

_zline_on_zshexit() {
  _zline_hook_run_zshexit "$@"
}

_zline_has_zle() {
  [[ -o interactive ]] && (( $+builtins[zle] ))
}

typeset -g _zline_orig_trapwinch=""
if (( ${+functions[TRAPWINCH]} )) && [[ "${functions[TRAPWINCH]}" != *_zline_orig_trapwinch* ]]; then
  _zline_orig_trapwinch="${functions[TRAPWINCH]}"
fi

TRAPWINCH() {
  if _zline_has_zle && zle; then
    zline_render
    zle reset-prompt
  fi
  if [[ -n "$_zline_orig_trapwinch" ]]; then
    eval "$_zline_orig_trapwinch"
  fi
}

_zline_hooks_install() {
  add-zsh-hook chpwd _zline_on_chpwd
  add-zsh-hook precmd _zline_on_precmd
  add-zsh-hook preexec _zline_on_preexec
  add-zsh-hook zshexit _zline_on_zshexit
}

_zline_hooks_uninstall() {
  add-zsh-hook -d chpwd _zline_on_chpwd
  add-zsh-hook -d precmd _zline_on_precmd
  add-zsh-hook -d preexec _zline_on_preexec
  add-zsh-hook -d zshexit _zline_on_zshexit
}
