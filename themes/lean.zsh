_zline_style="lean"
_zline_add_newline=1

zline_left=(
  'dir --anchor git --color 4'
  'git --clean 2 --dirty 3 --ahead 2'
  newline
  'prompt_char --color 2 --error 1 --vi-color 2'
)

zline_right=(
  'exec_time --min 3 --precision 0 --color 3'
  'jobs --color 2'
  'direnv --color 3'
  'venv --color 6'
  'user_host --color 7 --ssh-color 7 --root-color 1'
  'nix_shell --color 4'
)
