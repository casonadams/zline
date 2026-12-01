(( $+_zline_last_exit_code )) || typeset -gi _zline_last_exit_code=0

zline_segment_status() {
  local -A opts=()
  local -a flags=()
  zparseopts -E -D -A opts -K \
    -hide-zero=flags -show-zero=flags -signal=flags \
    -color:=opts -ok:=opts -ok-bg:=opts -icon:=opts -bg:=opts -fg:=opts

  local -i code=${_zline_last_exit_code:-0}

  if (( code == 0 )); then
    if (( ${flags[(Ie)--show-zero]} == 0 )); then
      _zline_ret_content=""
      return 0
    fi
    _zline_ret_content=$'\u2714'
    [[ "$_zline_mode" == "ascii" ]] && _zline_ret_content="0"
    _zline_ret_fg="${opts[--ok]:-10}"
    (( _zline_is_pl )) && _zline_ret_fg="${opts[--ok]:-${opts[--fg]:-15}}"
    _zline_ret_bg="${opts[--ok-bg]:-${opts[--bg]:-2}}"
    _zline_ret_icon="${opts[--icon]}"
    return 0
  fi

  _zline_ret_content="${code}"
  if (( ${flags[(Ie)--signal]} > 0 && code > 128 && code <= 156 )); then
    local -a sig_names=(HUP INT QUIT ILL TRAP ABRT BUS FPE KILL USR1 SEGV USR2 PIPE ALRM TERM)
    local sname="${sig_names[code - 128]}"
    [[ -n "$sname" ]] && _zline_ret_content="SIG${sname}"
  fi
  _zline_ret_fg="${opts[--color]:-9}"
  _zline_ret_bg="${opts[--bg]:-1}"

  if (( _zline_is_pl )); then
    _zline_ret_fg="${opts[--fg]:-15}"
  fi

  if [[ -n "${opts[(i)--icon]}" ]]; then
    _zline_ret_icon="${opts[--icon]}"
  elif [[ "$_zline_mode" == "ascii" ]]; then
    _zline_ret_icon="!"
  else
    _zline_ret_icon=$'\u2718 '
  fi
}
