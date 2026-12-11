typeset -g ZLINE_VERSION="0.1.0"
typeset -g ZLINE_DIR="${${(%):-%x}:A:h}"

typeset -ga zline_left=()
typeset -ga zline_right=()
typeset -gi _zline_osc=1 _zline_osc_hyperlinks=0
typeset -gi _zline_title_enabled=1
typeset -g _zline_title_format="%~"
typeset -gi _zline_notify_enabled=0 _zline_notify_threshold=30
typeset -g _zline_git_provider="cli" _zline_git_untracked="normal"
typeset -gi _zline_initialized=0

typeset -gU manpath
manpath=("${ZLINE_DIR}/man" "${manpath[@]}")

typeset -gU fpath
fpath=("${ZLINE_DIR}/completion" "${fpath[@]}")

source "${ZLINE_DIR}/lib/color.zsh"
source "${ZLINE_DIR}/lib/hooks.zsh"
source "${ZLINE_DIR}/lib/render.zsh"
source "${ZLINE_DIR}/lib/transient.zsh"

# Segments are sourced on first use: by zline_compile for configured segments, or
# by these stubs when called directly. A user-defined zline_segment_* always wins.
typeset -gA _zline_segment_stubs=()

_zline_load_segment() {
  emulate -L zsh
  local file="${_zline_segment_stubs[$1]}"
  [[ -z "$file" ]] && return 0
  unset "_zline_segment_stubs[$1]"
  [[ "${functions[zline_segment_$1]}" == *"_zline_load_segment $1 "* ]] || return 0
  source "$file"
  [[ "${functions[zline_segment_$1]}" != *"_zline_load_segment $1 "* ]]
}

() {
  emulate -L zsh
  local file name
  for file in "${ZLINE_DIR}"/segments/*.zsh(N); do
    name="${file:t:r}"
    _zline_segment_stubs[$name]="$file"
    eval "zline_segment_$name() { _zline_load_segment $name && zline_segment_$name \"\$@\" }"
  done
}

typeset -gA _zline_lib_stubs=(
  zline_doctor doctor zline_configure configure zline_generate_config configure
  zline_compile_file compile zline_compile_all compile zline_clean_compiled compile
  zline_migrate migrate zline_update update zline_compare compare
)
typeset -gA _zline_loaded_libs=()

_zline_load_lib() {
  emulate -L zsh
  (( $+_zline_loaded_libs[$1] )) && return 0
  local fn
  for fn in ${(k)_zline_lib_stubs[(R)$1]}; do
    unset "_zline_lib_stubs[$fn]"
    unfunction "$fn"
  done
  source "${ZLINE_DIR}/lib/$1.zsh" || return
  _zline_loaded_libs[$1]=1
}

() {
  emulate -L zsh
  local fn
  for fn in ${(k)_zline_lib_stubs}; do
    eval "$fn() { _zline_load_lib ${_zline_lib_stubs[$fn]} && $fn \"\$@\" }"
  done
}

_zline_install_prompt_features() {
  if (( _zline_osc )); then _zline_load_lib osc || return; fi
  if (( _zline_title_enabled )); then _zline_load_lib title || return; fi
  if (( _zline_notify_enabled )); then _zline_load_lib notify || return; fi
}

_zline_parse_flags() {
  emulate -L zsh
  while (( $# > 0 )); do
    case "$1" in
      --transient) _zline_transient=1 ;;
      --transient-dir) _zline_transient=1; _zline_transient_show_dir=1 ;;
      --no-transient) _zline_transient=0; _zline_transient_show_dir=0 ;;
      --no-osc) _zline_osc=0 ;;
      --transient-symbol) shift; _zline_transient_symbol="$1" ;;
      --transient-color) shift; _zline_transient_color="$1" ;;
      --ascii) _zline_mode="ascii" ;;
      --nerdfont) _zline_mode="nerdfont" ;;
      --no-icons) _zline_icons=0 ;;
      --icons) _zline_icons=1 ;;
      --title) _zline_title_enabled=1 ;;
      --no-title) _zline_title_enabled=0 ;;
      --notify)
        _zline_notify_enabled=1
        if [[ -n "$2" && "$2" == <-> ]]; then
          shift
          _zline_notify_threshold="$1"
        fi
        ;;
      --no-notify) _zline_notify_enabled=0 ;;
      --title-format) shift; _zline_title_format="$1" ;;
      --hyperlinks) _zline_osc_hyperlinks=1 ;;
      --no-hyperlinks) _zline_osc_hyperlinks=0 ;;
      --frame) shift; _zline_frame="$1" ;;
      --frame-shape) shift; _zline_frame_shape="$1" ;;
      --connect)
        shift
        case "$1" in
          solid) _zline_connect_char="─" ;;
          dashed) _zline_connect_char="┄" ;;
          dotted) _zline_connect_char="┈" ;;
          none) _zline_connect_char="" ;;
          *) _zline_connect_char="$1" ;;
        esac
        ;;
      --connect-color) shift; _zline_connect_color="$1" ;;
      --rprompt-line) shift; _zline_rprompt_line="$1" ;;
      --one-line) _zline_one_line=1 ;;
      --add-newline) _zline_add_newline=1 ;;
      --no-add-newline) _zline_add_newline=0 ;;
    esac
    shift
  done
}

zline() {
  local -i _zline_user_ps=0
  [[ -o promptsubst ]] && _zline_user_ps=1
  emulate -L zsh
  local cmd="$1"
  shift

  case "$cmd" in
    preset)
      local preset_name="$1"
      shift
      if [[ "$preset_name" == "list" ]]; then
        print -P "%F{14}%BAvailable zline Presets:%b%f\n"
        local f
        for f in "${ZLINE_DIR}"/themes/*.zsh(N); do
          local name="${f:t:r}"
          local desc="Custom preset"
          case "$name" in
            classic) desc="Grey blocks with thin separators and a ╭─ ╰─ frame (p10k classic)" ;;
            lean) desc="Flat, space-separated layout (p10k lean)" ;;
            rainbow) desc="Per-segment colored blocks in a ╭─ ╰─ frame (p10k rainbow)" ;;
            pure) desc="Minimalist two-line layout without icons (p10k pure)" ;;
          esac
          local name_pad="${(r:12:)name}"
          print -P "  %F{10}%B${name_pad}%b%f : ${desc}"
        done
        return 0
      elif [[ "$preset_name" == "show" ]]; then
        local target="${1:-lean}"
        local tf="${ZLINE_DIR}/themes/${target}.zsh"
        if [[ -r "$tf" ]]; then
          cat "$tf"
        else
          print -u2 -r -- "zline: preset not found: $target"
          return 1
        fi
        return 0
      fi
      local theme_file="${ZLINE_DIR}/themes/${preset_name}.zsh"
      if [[ -r "$theme_file" ]]; then
        _zline_connect_char=""
        _zline_frame=""
        _zline_sep_soft_color=""
        _zline_add_newline=0
        _zline_icons=1
        _zline_one_line=0
        source "$theme_file"
      else
        print -u2 -r -- "zline: unknown preset: $preset_name"
        return 1
      fi
      _zline_parse_flags "$@"
      if (( _zline_initialized )); then _zline_install_prompt_features || return; fi
      if (( _zline_one_line )); then
        zline_left=( "${(@)zline_left:#newline}" )
        _zline_frame=""
        _zline_connect_char=""
      fi
      _zline_set_style_separators
      ;;
    style)
      local style_name="$1"
      shift
      _zline_style="$style_name"
      _zline_parse_flags "$@"
      if (( _zline_initialized )); then _zline_install_prompt_features || return; fi
      _zline_set_style_separators
      ;;
    init)
      (( _zline_user_ps )) && setopt prompt_subst
      _zline_install_prompt_features || return
      zline_compile
      _zline_hooks_install
      if (( ${_zline_compiled_left_names[(Ie)git]} || ${_zline_compiled_right_names[(Ie)git]} )); then
        _zline_load_lib worker || return
        _zline_worker_start
      elif (( ${_zline_worker_pid:-0} > 0 )); then
        _zline_worker_stop
      fi
      _zline_transient_install
      _zline_initialized=1
      # Zsh startup files have a file context without the interactive toplevel prefix.
      if (( _zline_precmd_count || ${+ZSH_EXECUTION_STRING} )) ||
         [[ ! -o interactive || ! -o zle || ! -t 0 || $ZSH_EVAL_CONTEXT != file:* ]]; then
        zline_render
      fi
      ;;
    bench)
      if [[ "$1" == "--startup" ]]; then
        shift
        zsh "${ZLINE_DIR}/benchmark/startup.zsh" "$@"
        return $?
      fi
      if [[ "$1" == "--profile" ]]; then
        shift
        local -i iters="${1:-500}"
        zmodload -F zsh/datetime p:EPOCHREALTIME 2>/dev/null
        print -P "%F{14}%B============================================================%b%f"
        print -P "%F{15}%B              zline Per-Segment Micro-Profile               %b%f"
        print -P "%F{14}%B============================================================%b%f\n"
        printf "%-20s %10s %12s %12s\n" "Segment" "Runs" "Total Time" "Per Op"
        printf "%-20s %10s %12s %12s\n" "--------------------" "----------" "------------" "------------"
        local -a segs=("${_zline_compiled_left_names[@]}" "${_zline_compiled_right_names[@]}")
        local s
        for s in "${(u)segs[@]}"; do
          [[ "$s" == "newline" ]] && continue
          local fn="zline_segment_${s}"
          if (( $+functions[$fn] )); then
            local -F t0=$EPOCHREALTIME
            local -i i
            for (( i = 1; i <= iters; i++ )); do
              "$fn"
            done
            local -F t1=$EPOCHREALTIME
            local -F total_ms=$(( (t1 - t0) * 1000.0 ))
            local -F per_us=$(( total_ms * 1000.0 / iters ))
            printf "%-20s %10d %10.2f ms %10.1f µs\n" "$s" "$iters" "$total_ms" "$per_us"
          fi
        done
        print -P "\n%F{14}%B============================================================%b%f"
        return 0
      fi
      local -i iters="${1:-1000}"
      zmodload zsh/datetime
      local t0=$EPOCHREALTIME
      local -i i
      for (( i = 1; i <= iters; i++ )); do
        zline_render
      done
      local t1=$EPOCHREALTIME
      local total_ms=$(( (t1 - t0) * 1000.0 ))
      local per_ms=$(( total_ms / iters ))
      printf "zline bench: %d iterations in %.2f ms (%.4f ms/render)\n" "$iters" "$total_ms" "$per_ms"
      ;;
    version)
      print -r -- "zline v${ZLINE_VERSION}"
      ;;
    doctor)
      zline_doctor "$@"
      ;;
    configure)
      zline_configure "$@"
      ;;
    compile)
      zline_compile_all
      ;;
    clean)
      zline_clean_compiled
      ;;
    migrate)
      zline_migrate "$@"
      ;;
    compare)
      zline_compare "$@"
      ;;
    update)
      zline_update "$@"
      ;;
    notify)
      _zline_load_lib notify || return
      _zline_notify_cmd "$@"
      ;;
    *)
      print -u2 -r -- "zline: unknown command: $cmd"
      return 1
      ;;
  esac
}
