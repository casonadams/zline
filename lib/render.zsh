zmodload -F zsh/datetime p:EPOCHSECONDS 2>/dev/null
zmodload -F zsh/stat b:zstat 2>/dev/null

typeset -g _zline_style="lean"
typeset -g _zline_mode="nerdfont"
typeset -g _zline_sep_left=""
typeset -g _zline_sep_right=""
typeset -g _zline_sep_left_soft=""
typeset -g _zline_sep_right_soft=""
typeset -gi _zline_icons=1

typeset -ga _zline_compiled_left_names=()
typeset -ga _zline_compiled_left_args=()
typeset -ga _zline_compiled_right_names=()
typeset -ga _zline_compiled_right_args=()

typeset -gA _zline_registered_segments=(
  dir 1
  git 1
  status 1
  exec_time 1
  prompt_char 1
  venv 1
  k8s 1
  node 1
  time 1
  jobs 1
  aws 1
  rust 1
  golang 1
  terraform 1
  docker 1
  package 1
  user_host 1
  battery 1
  ruby 1
  php 1
  java 1
  dotnet 1
  load 1
  ram 1
  nix_shell 1
  direnv 1
  lua 1
  zig 1
  bun 1
  deno 1
  vi_mode 1
  gcp 1
  azure 1
  elixir 1
  os 1
  container 1
  shlvl 1
  crystal 1
  haskell 1
  scala 1
  kotlin 1
  swift 1
  dart 1
  julia 1
  ocaml 1
  helm 1
  pulumi 1
  cmake 1
  clojure 1
  erlang 1
  perl 1
  r 1
  solidity 1
  mise 1
  jj 1
  meson 1
  bazel 1
  text 1
  newline 1
)

_zline_find_up() {
  emulate -L zsh
  local cur="$PWD"
  local target
  while [[ "$cur" != "/" && -n "$cur" ]]; do
    for target in "$@"; do
      if [[ -f "${cur}/${target}" ]]; then
        REPLY="${cur}/${target}"
        return 0
      fi
    done
    [[ -e "${cur}/.git" ]] && break
    cur="${cur:h}"
  done
  REPLY=""
  return 1
}

_zline_find_git_root() {
  emulate -L zsh
  local cur="$1"
  while [[ "$cur" != "/" && -n "$cur" ]]; do
    if [[ -e "${cur}/.git" ]]; then
      REPLY="$cur"
      return 0
    fi
    cur="${cur:h}"
  done
  REPLY=""
  return 1
}

# REPLY = nearest $1 up to the repository root, else the nearest $2, else empty.
_zline_find_up_preferred() {
  emulate -L zsh
  local cur="$PWD" fallback=""
  while [[ "$cur" != "/" && -n "$cur" ]]; do
    [[ -f "${cur}/$1" ]] && { REPLY="${cur}/$1"; return 0; }
    [[ -z "$fallback" && -f "${cur}/$2" ]] && fallback="${cur}/$2"
    [[ -e "${cur}/.git" ]] && break
    cur="${cur:h}"
  done
  REPLY="$fallback"
  [[ -n "$REPLY" ]]
}

# REPLY = version of tool $2 listed in .tool-versions file $1.
_zline_tool_version_in() {
  local line
  while IFS= read -r line; do
    if [[ "$line" == "$2 "* ]]; then
      line="${line#$2 }"
      REPLY="${line%% *}"
      return 0
    fi
  done < "$1" 2>/dev/null
  REPLY=""
  return 1
}

_zline_read_tool_version() {
  emulate -L zsh
  _zline_find_up ".tool-versions" || { REPLY=""; return 1; }
  _zline_tool_version_in "$REPLY" "$1"
}

typeset -g _zline_connect_char=""
typeset -g _zline_connect_color="8"
typeset -gi _zline_rprompt_line=1
typeset -g _zline_frame_shape="rounded"
typeset -g _zline_sep_soft_color=""
typeset -gi _zline_add_newline=0
typeset -gi _zline_one_line=0

_zline_visual_len() {
  local s="$1"
  [[ -z "$s" ]] && { REPLY=0; return 0; }
  if [[ "$s" != *[%$'\e']* ]] && { (( ! _zline_ps )) || [[ "$s" != *\\* ]]; }; then
    REPLY=${#${(m)s}}
    return 0
  fi
  setopt localoptions extended_glob
  s="${s//\%\{[^\%]#%\}/}"
  s="${s//\%[FK]\{[^\}]#\}/}"
  s="${s//\%[fkbuUsS]/}"
  s="${(%)s}"
  local esc=$'\e'
  s="${s//${esc}\[[0-9;]#([a-zA-Z]|~)/}"
  s="${s//${esc}\]*($'\a'|${esc}\\\\)/}"
  if (( _zline_ps )) && [[ "$s" == *\\* ]]; then
    s="${s//\\\\/\\}"
    s="${s//\\\$/\$}"
    s="${s//\\\`/\`}"
  fi
  REPLY=${#${(m)s}}
}

_zline_escape() {
  local s="${1//\%/%%}"
  if (( _zline_ps )); then
    s="${s//\\/\\\\}"
    s="${s//\$/\\\$}"
    s="${s//\`/\\\`}"
  fi
  REPLY="$s"
}

typeset -gA _zline_escaped_segments=(
  aws 1 azure 1 gcp 1 k8s 1 docker 1 venv 1 terraform 1 cmake 1 meson 1
  nix_shell 1 direnv 1 helm 1 pulumi 1 mise 1 bazel 1 container 1
  node 1 bun 1 deno 1 rust 1 golang 1 ruby 1 php 1 java 1 dotnet 1 elixir 1
  erlang 1 lua 1 zig 1 crystal 1 haskell 1 scala 1 kotlin 1 swift 1 dart 1
  julia 1 ocaml 1 clojure 1 perl 1 r 1 solidity 1 package 1 user_host 1 os 1
)

typeset -gi _zline_is_pl=0

# Parses the standard segment flags into the caller's local `opts` assoc.
_zline_std_opts() {
  zparseopts -E -A opts -K -color:=opts -icon:=opts -bg:=opts -fg:=opts
}

# REPLY = "mtime:size" of a file, used as a cache key. Empty when stat is unavailable
# or the file changed in the last 2 seconds, since a same-size edit within one mtime
# tick would be indistinguishable from the cached version.
_zline_file_stamp() {
  REPLY=""
  (( $+builtins[zstat] )) || return 0
  local -A st=()
  zstat -H st "$1" 2>/dev/null || return 0
  (( EPOCHSECONDS - st[mtime] < 2 )) && return 0
  REPLY="${st[mtime]}:${st[size]}"
}

# Sets content and styling from the calling segment's local `opts` (dynamic scope).
# Args: content default_fg default_bg powerline_fg ascii_icon nerd_icon
# _zline_segment_fn inlines this body with the first line rewritten, so it must
# start with the args line and must not `return`.
_zline_segment_emit() {
  local -a _zline_emit_args=("$@")
  _zline_ret_content="${_zline_emit_args[1]}"
  if [[ -n "$_zline_ret_content" ]]; then
    _zline_ret_fg="${opts[--color]:-${_zline_emit_args[2]}}"
    _zline_ret_bg="${opts[--bg]:-${_zline_emit_args[3]}}"
    (( _zline_is_pl )) && _zline_ret_fg="${opts[--fg]:-${_zline_emit_args[4]}}"
    if [[ -n "${opts[(i)--icon]}" ]]; then
      _zline_ret_icon="${opts[--icon]}"
    elif [[ "$_zline_mode" == "ascii" ]]; then
      _zline_ret_icon="${_zline_emit_args[5]}"
    else
      _zline_ret_icon="${_zline_emit_args[6]}"
    fi
  fi
}

_zline_set_style_separators() {
  _zline_is_pl=0
  [[ "$_zline_style" == "powerline" || "$_zline_style" == "rainbow" ]] && _zline_is_pl=1
  _zline_set_separator_glyphs
}

_zline_set_separator_glyphs() {
  case "$_zline_style" in
    powerline|rainbow)
      if [[ "$_zline_mode" == "ascii" ]]; then
        _zline_sep_left=">"
        _zline_sep_right="<"
        _zline_sep_left_soft="|"
        _zline_sep_right_soft="|"
      else
        _zline_sep_left=$'\uE0B0'
        _zline_sep_right=$'\uE0B2'
        _zline_sep_left_soft=$'\uE0B1'
        _zline_sep_right_soft=$'\uE0B3'
      fi
      ;;
    *)
      _zline_sep_left=" "
      _zline_sep_right=" "
      _zline_sep_left_soft=" "
      _zline_sep_right_soft=" "
      ;;
  esac
}

_zline_compile_tokens() {
  emulate -L zsh
  local side="$1"
  shift
  local -a items=("$@")
  local -a names=()
  local -a args=()
  local cur_name=""
  local cur_args=""
  local -i expect_val=0
  local item

  for item in "${items[@]}"; do
    local first_word="${item%% *}"
    if (( expect_val == 0 )) && [[ -n "${_zline_registered_segments[$first_word]}" || $+functions[zline_segment_${first_word}] == 1 ]]; then
      if [[ -n "$cur_name" ]]; then
        names+=("$cur_name")
        args+=("${cur_args# }")
        cur_name=""
        cur_args=""
      fi
      if [[ "$item" == *" "* ]]; then
        names+=("$first_word")
        args+=("${item#* }")
      else
        cur_name="$item"
      fi
    else
      cur_args+=" ${(q)item}"
      if (( expect_val == 1 )); then
        expect_val=0
      elif [[ "$item" == --* && "$item" != *=* ]]; then
        case "$item" in
          --submodule|--ignore-submodules|--text|--hide-zero|--show-zero|--signal|--always|--hide-insert)
            expect_val=0
            ;;
          *)
            expect_val=1
            ;;
        esac
      fi
    fi
  done

  if [[ -n "$cur_name" ]]; then
    names+=("$cur_name")
    args+=("${cur_args# }")
  fi

  if [[ "$side" == "left" ]]; then
    _zline_compiled_left_names=("${names[@]}")
    _zline_compiled_left_args=("${args[@]}")
  else
    _zline_compiled_right_names=("${names[@]}")
    _zline_compiled_right_args=("${args[@]}")
  fi
}

zline_compile() {
  emulate -L zsh
  (( ${#_zline_segment_fns} )) && unfunction ${(v)_zline_segment_fns}
  _zline_segment_fns=()
  _zline_set_style_separators
  _zline_compile_tokens "left" "${zline_left[@]}"
  _zline_compile_tokens "right" "${zline_right[@]}"

  local seg
  for seg in "${_zline_compiled_left_names[@]}" "${_zline_compiled_right_names[@]}"; do
    [[ "$seg" == "newline" ]] && continue
    _zline_load_segment "$seg"
  done
}

_zline_render_left_segment_lean() {
  local icon="$1"
  local content="$2"
  local fg="$3"

  local fg_code=""
  if [[ "$fg" == <-> ]]; then
    fg_code="%F{$fg}"
  elif [[ -n "$fg" ]]; then
    _zline_fg "$fg"
    fg_code="$REPLY"
  fi

  REPLY=""
  if [[ -n "$icon" ]]; then
    REPLY+="${fg_code}${icon}%f"
    [[ -n "$content" ]] && REPLY+=" "
  fi
  if [[ -n "$content" ]]; then
    REPLY+="${fg_code}${content}%f"
  fi
}

_zline_render_left_segment_powerline() {
  local icon="$1" content="$2" fg="${3:-7}" bg="${4:-0}" last_bg="$5"
  local out="" fg_code bg_code
  [[ "$fg" == <-> ]] && fg_code="%F{$fg}" || { _zline_fg "$fg"; fg_code="$REPLY"; }
  [[ "$bg" == <-> ]] && bg_code="%K{$bg}" || { _zline_bg "$bg"; bg_code="$REPLY"; }

  if [[ "$last_bg" != "none" ]]; then
    local sep_glyph="${_zline_sep_left}" sep_color="$last_bg"
    if [[ "$last_bg" == "$bg" ]]; then
      sep_color="${_zline_sep_soft_color:-$fg}"
      sep_glyph="${_zline_sep_left_soft}"
    fi
    [[ "$sep_color" == <-> ]] && REPLY="%F{$sep_color}" || _zline_fg "$sep_color"
    out+="${bg_code}${REPLY}${sep_glyph}%f"
  fi

  out+="${bg_code}${fg_code} "
  [[ -n "$icon" ]] && out+="${icon} "
  out+="${content} %f"
  REPLY="$out"
}

typeset -gA _zline_segment_fns=()
typeset -g _zline_ret_content="" _zline_ret_fg="" _zline_ret_bg="" _zline_ret_icon=""

# REPLY = segment body $1 with the shared option and emit helpers inlined.
# Lines that do not match exactly keep their call, so the result is always valid.
_zline_inline_segment_body() {
  setopt localoptions extendedglob
  local nl=$'\n' std_call='_zline_std_opts "$@"'
  local emit="${functions[_zline_segment_emit]#*$nl}"
  REPLY="$1"
  [[ "$REPLY" == *"$std_call"* ]] && REPLY="${REPLY//$std_call/${functions[_zline_std_opts]}}"
  [[ "$REPLY" == *_zline_segment_emit\ * ]] || return 0
  REPLY="${REPLY//(#b)(${nl}[[:blank:]]#)_zline_segment_emit ([^$nl]#)/${match[1]}local -a _zline_emit_args=( ${match[2]} )$nl$emit}"
}

# REPLY = name of a generated function that runs segment $1 with args $2 pre-split,
# with built-in segment bodies inlined; it leaves results in the _zline_ret_* globals.
_zline_segment_fn() {
  local key="$1 $2"
  REPLY="${_zline_segment_fns[$key]}"
  [[ -n "$REPLY" ]] && return 0

  local name="$1" raw_args="$2" fn="zline_segment_$1"
  local -a s_args=()
  [[ -n "$raw_args" ]] && s_args=( "${(@Q)${(@z)raw_args}}" )
  local -A u_opts=()
  if [[ "$raw_args" == *--(prefix|suffix|format)* ]]; then
    () {
      zparseopts -D -E -A u_opts -K -prefix:=u_opts -suffix:=u_opts -format:=u_opts 2>/dev/null
      s_args=( "$@" )
    } "${s_args[@]}"
  fi
  _zline_load_segment "$name"

  local nl=$'\n'
  local body='_zline_ret_content="" _zline_ret_fg="" _zline_ret_bg="" _zline_ret_icon=""'$nl
  body+="{${nl}set -- ${(j: :)${(@q)s_args}}$nl"
  if [[ "${functions_source[$fn]}" == "${ZLINE_DIR}/segments/${name}.zsh"(|.zwc) ]]; then
    _zline_inline_segment_body "${functions[$fn]}"
    body+="$REPLY$nl"
  else
    body+="(( \$+functions_source[$fn] )) && $fn \"\$@\"$nl"
  fi
  body+="} always {$nl"
  [[ -n "${_zline_escaped_segments[$name]}" ]] &&
    body+='[[ -n "$_zline_ret_content" ]] && { _zline_escape "$_zline_ret_content"; _zline_ret_content="$REPLY"; }'$nl
  (( ${s_args[(Ie)--icon]} )) || body+='(( _zline_icons )) || _zline_ret_icon=""'$nl
  local post=""
  [[ -n "${u_opts[--prefix]}" ]] && post+="_zline_ret_content=${(q)u_opts[--prefix]}\"\$_zline_ret_content\"$nl"
  [[ -n "${u_opts[--suffix]}" ]] && post+="_zline_ret_content+=${(q)u_opts[--suffix]}$nl"
  if [[ -n "${u_opts[--format]}" ]]; then
    local fmt="${(q)u_opts[--format]}"
    post+="(( \$+functions_source[$fmt] )) && { $fmt \"\$_zline_ret_content\"; _zline_ret_content=\"\$REPLY\"; }$nl"
  fi
  [[ -n "$post" ]] && body+="if [[ -n \"\$_zline_ret_content\" ]]; then$nl${post}fi$nl"
  body+='}'

  REPLY="_zline_seg_fn_$(( ${#_zline_segment_fns} + 1 ))"
  eval "$REPLY() {$nl$body$nl}"
  _zline_segment_fns[$key]="$REPLY"
}

typeset -gA _zline_frame_shapes=(
  rounded $'\u256D\u2500 \u2570\u2500 \u2500\u256E'
  sharp   $'\u250C\u2500 \u2514\u2500 \u2500\u2510'
  double  $'\u2554\u2550 \u255A\u2550 \u2550\u2557'
)

_zline_frame_glyph() {
  local -i idx=$1
  if [[ "$_zline_mode" == "ascii" ]]; then
    (( idx == 3 )) && REPLY=" -+" || REPLY="+- "
    return 0
  fi
  local -a g=( ${=_zline_frame_shapes[$_zline_frame_shape]:-${_zline_frame_shapes[rounded]}} )
  if (( idx == 3 )); then
    REPLY=" %F{8}${g[3]}%f"
  else
    REPLY="%F{8}${g[idx]}%f "
  fi
}

_zline_render_left() {
  emulate -L zsh
  local out="" seg_fn=""
  local last_bg="none"
  local count=${#_zline_compiled_left_names}
  local -i i

  local frame_top=""
  local frame_bot=""
  if [[ "$_zline_frame" == "left" || "$_zline_frame" == "full" ]]; then
    _zline_frame_glyph 1
    frame_top="$REPLY"
    _zline_frame_glyph 2
    frame_bot="$REPLY"
    out+="$frame_top"
  fi

  for (( i = 1; i <= count; i++ )); do
    local name="${_zline_compiled_left_names[i]}"
    local raw_args="${_zline_compiled_left_args[i]}"

    if [[ "$name" == "newline" ]]; then
      if (( _zline_is_pl )); then
        if [[ "$last_bg" != "none" ]]; then
          [[ "$last_bg" == <-> ]] && REPLY="%F{$last_bg}" || _zline_fg "$last_bg"
          out+="%k${REPLY}${_zline_sep_left}%f"
          last_bg="none"
        fi
      fi
      out+=$'\n'
      [[ -n "$frame_bot" ]] && out+="$frame_bot"
      continue
    fi

    [[ -n "${_zline_dropped[$i]}" ]] && continue
    seg_fn="${_zline_segment_fns[$name $raw_args]}"
    [[ -z "$seg_fn" ]] && { _zline_segment_fn "$name" "$raw_args"; seg_fn="$REPLY"; }
    "$seg_fn"
    [[ -n "$_zline_ret_content$_zline_ret_icon" ]] || continue

    if (( _zline_is_pl )); then
      local seg_bg="${_zline_ret_bg:-0}"
      _zline_render_left_segment_powerline "$_zline_ret_icon" "$_zline_ret_content" "$_zline_ret_fg" "$seg_bg" "$last_bg"
      out+="$REPLY"
      last_bg="$seg_bg"
    else
      _zline_render_left_segment_lean "$_zline_ret_icon" "$_zline_ret_content" "$_zline_ret_fg"
      [[ -n "$out" && "$out" != *$'\n' ]] && out+=" "
      out+="$REPLY"
    fi
  done

  if (( _zline_is_pl )); then
    if [[ "$last_bg" != "none" ]]; then
      [[ "$last_bg" == <-> ]] && REPLY="%F{$last_bg}" || _zline_fg "$last_bg"
      out+="%k${REPLY}${_zline_sep_left}%f "
    fi
  else
    [[ -n "$out" && "$out" != *$'\n' && "$out" != *" " ]] && out+=" "
  fi

  REPLY="$out"
}

_zline_render_right_segment_powerline() {
  local icon="$1" content="$2" fg="${3:-7}" bg="${4:-0}" last_bg="$5"
  local out="" fg_code bg_code sep_bg="%k"
  [[ "$fg" == <-> ]] && fg_code="%F{$fg}" || { _zline_fg "$fg"; fg_code="$REPLY"; }
  [[ "$bg" == <-> ]] && bg_code="%K{$bg}" || { _zline_bg "$bg"; bg_code="$REPLY"; }

  local sep_glyph="${_zline_sep_right}" sep_color="$bg"
  if [[ "$last_bg" == "$bg" ]]; then
    sep_color="${_zline_sep_soft_color:-$fg}"
    sep_glyph="${_zline_sep_right_soft}"
  fi
  if [[ "$last_bg" != "none" ]]; then
    [[ "$last_bg" == <-> ]] && sep_bg="%K{$last_bg}" || { _zline_bg "$last_bg"; sep_bg="$REPLY"; }
  fi
  [[ "$sep_color" == <-> ]] && REPLY="%F{$sep_color}" || _zline_fg "$sep_color"

  out+="${sep_bg}${REPLY}${sep_glyph}%f"
  out+="${bg_code}${fg_code} "
  [[ -n "$icon" ]] && out+="${icon} "
  out+="${content} %f"
  REPLY="$out"
}

typeset -gi _zline_right_active=0

_zline_render_right() {
  emulate -L zsh
  local -i max_w="${1:-0}"
  local count=${#_zline_compiled_right_names}
  local -i i
  local seg_fn=""

  local -a r_icons=()
  local -a r_contents=()
  local -a r_fgs=()
  local -a r_bgs=()
  local out=""
  local last_bg="none"

  for (( i = 1; i <= count; i++ )); do
    local name="${_zline_compiled_right_names[i]}"
    local raw_args="${_zline_compiled_right_args[i]}"

    seg_fn="${_zline_segment_fns[$name $raw_args]}"
    [[ -z "$seg_fn" ]] && { _zline_segment_fn "$name" "$raw_args"; seg_fn="$REPLY"; }
    "$seg_fn"
    [[ -n "$_zline_ret_content$_zline_ret_icon" ]] || continue

    r_icons+=("$_zline_ret_icon")
    r_contents+=("$_zline_ret_content")
    r_fgs+=("$_zline_ret_fg")
    r_bgs+=("${_zline_ret_bg:-0}")

    if (( _zline_is_pl )); then
      _zline_render_right_segment_powerline "$_zline_ret_icon" "$_zline_ret_content" "$_zline_ret_fg" "${_zline_ret_bg:-0}" "$last_bg"
      out+="$REPLY"
      last_bg="${_zline_ret_bg:-0}"
    else
      _zline_render_left_segment_lean "$_zline_ret_icon" "$_zline_ret_content" "$_zline_ret_fg"
      [[ -n "$out" ]] && out+=" "
      out+="$REPLY"
    fi
  done

  local -i active_cnt=${#r_contents}
  _zline_right_active=$active_cnt
  if (( active_cnt == 0 )); then
    _zline_right_len=0
    REPLY=""
    return 0
  fi

  if (( _zline_is_pl )); then
    [[ -n "$out" ]] && out+="%k"
  fi

  if (( max_w < 0 )); then
    _zline_right_len=0
    REPLY=""
    return 0
  fi

  if (( max_w == 0 )); then
    _zline_right_len=0
    REPLY="$out"
    return 0
  fi

  _zline_visual_len "$out"
  _zline_right_len=$REPLY
  if (( _zline_right_len <= max_w )); then
    REPLY="$out"
    return 0
  fi

  # Overflow: drop segments from the left. Per-segment width is independent
  # of position (powerline separators have constant width), so measure once.
  local -i is_pl=$_zline_is_pl gap=1 k total=0
  (( is_pl )) && gap=0
  local -a seg_w=()
  last_bg="none"
  for (( k = 1; k <= active_cnt; k++ )); do
    if (( is_pl )); then
      _zline_render_right_segment_powerline "${r_icons[k]}" "${r_contents[k]}" "${r_fgs[k]}" "${r_bgs[k]}" "$last_bg"
      last_bg="${r_bgs[k]}"
    else
      _zline_render_left_segment_lean "${r_icons[k]}" "${r_contents[k]}" "${r_fgs[k]}"
    fi
    _zline_visual_len "$REPLY"
    seg_w[k]=$REPLY
    (( total += REPLY + gap ))
  done
  (( total -= gap ))

  local -i start
  for (( start = 2; start <= active_cnt; start++ )); do
    (( total -= seg_w[start - 1] + gap ))
    (( total <= max_w )) && break
  done

  local right_str=""
  if (( start > active_cnt )); then
    _zline_right_len=0
  else
    last_bg="none"
    for (( k = start; k <= active_cnt; k++ )); do
      if (( is_pl )); then
        _zline_render_right_segment_powerline "${r_icons[k]}" "${r_contents[k]}" "${r_fgs[k]}" "${r_bgs[k]}" "$last_bg"
        right_str+="$REPLY"
        last_bg="${r_bgs[k]}"
      else
        _zline_render_left_segment_lean "${r_icons[k]}" "${r_contents[k]}" "${r_fgs[k]}"
        [[ -n "$right_str" ]] && right_str+=" "
        right_str+="$REPLY"
      fi
    done
    (( is_pl )) && right_str+="%k"
    _zline_right_len=$total
  fi
  REPLY="$right_str"
}

typeset -gi _zline_shrink=0
typeset -gA _zline_segment_priority=(
  dir 100 prompt_char 100 vi_mode 100 status 90 git 80 exec_time 60 jobs 60
)

# REPLY = widest line of $1; reply = (widest first_line last_line) widths.
_zline_max_line_len() {
  local line
  local -i max=0 first=-1
  REPLY=0
  for line in "${(@f)1}"; do
    _zline_visual_len "$line"
    (( first < 0 )) && first=$REPLY
    (( REPLY > max )) && max=$REPLY
  done
  reply=( $max $(( first < 0 ? 0 : first )) $REPLY )
  REPLY=$max
}

# Fits the rendered left prompt (in REPLY) to $COLUMNS: shrink dir, shorten the
# git branch, then drop the lowest-priority segments. Leaves reply as _zline_max_line_len.
_zline_fit_left() {
  local body="$REPLY"
  _zline_max_line_len "$body"
  (( REPLY < COLUMNS )) && { REPLY="$body"; return 0; }
  emulate -L zsh

  local -i _zline_shrink=0 i prio inv
  local -A _zline_dropped=()
  for (( _zline_shrink = 1; _zline_shrink <= 4; _zline_shrink++ )); do
    _zline_render_left
    body="$REPLY"
    _zline_max_line_len "$body"
    (( REPLY < COLUMNS )) && { REPLY="$body"; return 0; }
  done

  local -a order=()
  local name
  for (( i = 1; i <= ${#_zline_compiled_left_names}; i++ )); do
    name="${_zline_compiled_left_names[i]}"
    [[ "$name" == "newline" ]] && continue
    prio=${_zline_segment_priority[$name]:-50}
    (( prio >= 100 )) && continue
    inv=$(( 999 - i ))
    order+=("${(l:3::0:)prio}:${(l:3::0:)inv}")
  done
  for name in "${(@o)order}"; do
    _zline_dropped[$(( 999 - 10#${name#*:} ))]=1
    _zline_render_left
    body="$REPLY"
    _zline_max_line_len "$body"
    (( REPLY < COLUMNS )) && break
  done
  REPLY="$body"
}

zline_render() {
  local -i _zline_ps=0
  [[ -o promptsubst ]] && _zline_ps=1
  emulate -L zsh
  (( ${#_zline_hooks_pre_render} )) && zline_hook run pre_render
  local -i have_cols=0 left_len=0 last_len=0 frame_w=0 indent=1
  local -i multi=0 on_top=0 max_right=0 right_len=0
  [[ -n "$COLUMNS" ]] && (( COLUMNS > 0 )) && have_cols=1
  local -a reply=()

  _zline_render_left
  (( have_cols )) && _zline_fit_left
  local left_body="$REPLY"
  local left_top="${left_body%%$'\n'*}"
  [[ "$left_body" == *$'\n'* ]] && multi=1
  if (( have_cols )); then
    left_len=${reply[2]}
    last_len=${reply[3]}
    (( multi && _zline_rprompt_line == 1 )) && on_top=1
    [[ "$ZLE_RPROMPT_INDENT" == (-|)<-> ]] && indent=$ZLE_RPROMPT_INDENT
    (( indent < 0 )) && indent=0
    [[ "$_zline_frame" == "full" ]] && frame_w=3
    max_right=$(( COLUMNS - (on_top ? left_len : last_len) - indent - 1 - frame_w ))
    (( max_right < 1 )) && max_right=-1
  fi

  _zline_render_right "$max_right"
  local right_body="$REPLY"

  if (( have_cols )); then
    local -i fill_ok=0
    if [[ -n "$right_body" ]] && (( on_top )); then
      (( _zline_right_len + frame_w + left_len + 2 + 2 < COLUMNS )) && fill_ok=1
    fi
    if (( on_top && ! fill_ok && _zline_right_active )); then
      local -i max_last=$(( COLUMNS - last_len - indent - 1 - frame_w ))
      if (( max_last > max_right )); then
        _zline_render_right "$max_last"
        right_body="$REPLY"
      fi
    fi
  fi

  if [[ -n "$right_body" ]] && (( have_cols )); then
    right_len=$(( _zline_right_len + frame_w ))
    if (( frame_w )); then
      _zline_frame_glyph 3
      right_body="${right_body}${REPLY}"
    fi

    if (( fill_ok )); then
      local -i rem=$(( COLUMNS - left_len - right_len - 2 ))
      local fill_char="${_zline_connect_char:- }"
      local filler="${(l:rem:: :)}"
      filler="${filler// /${fill_char}}"
      left_body="${left_top} %F{${_zline_connect_color}}${filler}%f ${right_body}"$'\n'"${left_body#*$'\n'}"
      right_body=""
    elif (( last_len + right_len + indent >= COLUMNS )); then
      right_body=""
    fi
  fi

  local osc_pre="" osc_suf=""
  if (( _zline_osc && $+functions[_zline_osc_prompt_prefix] )); then
    _zline_osc_prompt_prefix
    osc_pre="$REPLY"
    _zline_osc_prompt_suffix
    osc_suf="$REPLY"
  fi
  PROMPT="${_zline_prompt_gap}${osc_pre}${left_body}${osc_suf}"

  RPROMPT="$right_body"
  (( ${#_zline_hooks_post_render} )) && zline_hook run post_render
  return 0
}
