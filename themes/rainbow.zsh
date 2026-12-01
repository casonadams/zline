_zline_style="rainbow"
_zline_frame="full"
_zline_add_newline=1

zline_left=(
  'dir --anchor git --bg 4 --fg 15'
  'git --clean 2 --dirty 3 --ahead 2 --fg 0'
  newline
)

zline_right=(
  'status --show-zero --ok 2 --ok-bg 0 --fg 3 --bg 1'
  'exec_time --min 3 --precision 0 --bg 3 --fg 0'
  'jobs --bg 0 --fg 6'
  'direnv --bg 0 --fg 3'
  'venv --bg 4 --fg 0'
  'user_host --bg 0 --fg 3'
  'nix_shell --bg 4 --fg 0'
)
