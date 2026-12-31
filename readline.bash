# Delete one whitespace-delimited word from the current Bash input.
_delete_previous_shell_word() {
  local before=${READLINE_LINE:0:READLINE_POINT}
  local after=${READLINE_LINE:READLINE_POINT}
  if [[ $before =~ [^[:space:]]+[[:space:]]*$ ]]; then
    before=${before:0:${#before}-${#BASH_REMATCH[0]}}
  else
    before=
  fi
  READLINE_LINE=$before$after
  READLINE_POINT=${#before}
}
if ! grep -Fxqs editing "$HOME/.config/omarchy-setup/disabled"; then
  bind "set bind-tty-special-chars off"
  bind -x '"\C-w":_delete_previous_shell_word'
fi
if grep -Fxqs bash-history "$HOME/.config/omarchy-setup/disabled"; then return 0; fi

# Move inside the editable buffer; cross its first/last line into history.
_shell_vertical_move() {
  local direction=$1 before=${READLINE_LINE:0:READLINE_POINT} after=${READLINE_LINE:READLINE_POINT}
  local prefix=${before##*$'\n'} adjacent start rest
  if [[ $direction == previous && $before == *$'\n'* ]]; then
    rest=${before%$'\n'*}
    adjacent=${rest##*$'\n'}
    start=$(( ${#rest} - ${#adjacent} ))
  elif [[ $direction == next && $after == *$'\n'* ]]; then
    rest=${after#*$'\n'}
    adjacent=${rest%%$'\n'*}
    start=$(( ${#READLINE_LINE} - ${#rest} ))
  else
    bind "\"\\e[990~\": $direction-history"
    return
  fi
  READLINE_POINT=$(( start + (${#prefix} < ${#adjacent} ? ${#prefix} : ${#adjacent}) ))
  bind '"\e[990~": ""'
}
bind -x '"\e[991~":_shell_vertical_move previous'
bind -x '"\e[992~":_shell_vertical_move next'
bind '"\e[A":"\e[991~\e[990~"'
bind '"\eOA":"\e[991~\e[990~"'
bind '"\e[B":"\e[992~\e[990~"'
bind '"\eOB":"\e[992~\e[990~"'
