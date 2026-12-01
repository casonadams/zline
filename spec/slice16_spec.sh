Describe 'zline advanced directory and precision'
  Include ./zline.zsh
  Before '_zline_load_segment exec_time; _zline_load_segment dir'

  Describe 'duration precision'
    It 'formats duration with 2 decimal places'
      When call _zline_format_duration 5.678 2
      The variable REPLY should eq "5.67s"
    End
  End
End
