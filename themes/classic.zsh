_zline_style="powerline"
_zline_frame="full"
_zline_sep_soft_color="7"
_zline_add_newline=1

zline_left=(
  'dir --anchor git --bg 8 --fg 4'
  'git --clean 2 --dirty 3 --ahead 2 --bg 8'
  newline
)

zline_right=(
  'status --show-zero --bg 8 --fg 9 --ok 2'
  'exec_time --min 3 --precision 0 --bg 8 --fg 7'
  'jobs --bg 8 --fg 6'
  'direnv --bg 8 --fg 3'
  'venv --bg 8 --fg 6'
  'user_host --bg 8 --fg 3'
  'nix_shell --bg 8 --fg 4'
)
