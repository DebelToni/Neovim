#!/bin/sh

# Pick a marked window across all tmux sessions. Keep its active pane ID as
# the target so duplicate window names and session renames are unambiguous.
group=0
query=
nl='
'
while :; do
  windows=$(tmux list-windows -a -F '#{pane_id}	#{session_name}:#{window_index} #{window_name}	#{window_name}	#{@pi_title_state}')
  windows=$(printf '%s\n' "$windows" | awk -F '\t' 'BEGIN { OFS="\t" }
    $4 == "excluded" { next }
    {
      if ($4 == "error" || $4 == "unknown") marker="!"
      else if ($4 == "running") marker="●"
      else if ($4 == "question") marker="?"
      else if ($4 == "done") marker="✓"
      else if ($4 == "idle") marker="○"
      else if ($4 != "" && $4 != "none") marker="!"
      else if (index($3, "!") == 1) marker="!"
      else if (index($3, "●") == 1) marker="●"
      else if (index($3, "?") == 1) marker="?"
      else if (index($3, "✓") == 1) marker="✓"
      else if (index($3, "○") == 1) marker="○"
      else next
      if (marker == "!") {
        title=$3
        sub(/^[!?✓●○] ?/, "", title)
        $2=substr($2, 1, length($2)-length($3)) "! " title
      }
      $4=marker
      print
    }
  ')
  counts=$(printf '%s\n' "$windows" | awk -F '\t' '
    $4 == "!" { e++ }
    $4 == "●" { a++ }
    $4 == "?" { b++ }
    $4 == "✓" { c++ }
    $4 == "○" { d++ }
    END { print e+0, a+0, b+0, c+0, d+0 }
  ')
  set -- $counts
  case $group in
    0) marker=!; first='[!]'; second=' ● '; third=' ? '; fourth=' ✓ '; fifth=' ○ ' ;;
    1) marker=●; first=' ! '; second='[●]'; third=' ? '; fourth=' ✓ '; fifth=' ○ ' ;;
    2) marker=?; first=' ! '; second=' ● '; third='[?]'; fourth=' ✓ '; fifth=' ○ ' ;;
    3) marker=✓; first=' ! '; second=' ● '; third=' ? '; fourth='[✓]'; fifth=' ○ ' ;;
    4) marker=○; first=' ! '; second=' ● '; third=' ? '; fourth=' ✓ '; fifth='[○]' ;;
  esac
  red=$(printf '\033[31m'); reset=$(printf '\033[0m')
  header=$(printf ' %-3s %-3s %-3s %-3s %s\n%s%s%s %s %s %s %s' "$1" "$2" "$3" "$4" "$5" "$red" "$first" "$reset" "$second" "$third" "$fourth" "$fifth")

  result=$(
    printf '%s\n' "$windows" |
      awk -F '\t' -v marker="$marker" -v red="$red" -v reset="$reset" '$4 == marker { print $1 "\t" (marker == "!" ? red $2 reset : $2) }' |
      fzf --ansi --delimiter "$(printf '\t')" --with-nth 2 --nth 2 \
        --layout reverse --header-first --header "$header" \
        --prompt '←→ tab > ' --query "$query" \
        --expect=left,right --print-query \
        --bind 'alt-up:preview-up,alt-down:preview-down' \
        --preview 'tmux capture-pane -p -e -t {1} -S -500' \
        --preview-window 'right:75%:wrap:follow:border-top' \
        --preview-label '⌥↑↓ scroll'
  )
  status=$?
  query=${result%%"$nl"*}
  rest=${result#*"$nl"}
  key=${rest%%"$nl"*}
  case $key in
    left)  group=$(((group + 4) % 5)); continue ;;
    right) group=$(((group + 1) % 5)); continue ;;
  esac
  [ "$status" -eq 0 ] || exit 0
  selected=${rest#*"$nl"}
  [ "$selected" != "$rest" ] && [ -n "$selected" ] || exit 0
  tmux switch-client -t "$(printf '%s\n' "$selected" | cut -f1)"
  exit
done
