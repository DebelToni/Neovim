#!/bin/sh

# Pick a marked window across all tmux sessions. Keep its active pane ID as
# the target so duplicate window names and session renames are unambiguous.
group=0
direction=1
query=
nl='
'
while :; do
  windows=$(tmux list-windows -a -F '#{pane_id}	#{session_name}:#{window_index} #{window_name}	#{window_name}	#{@pi_title_state}')
  windows=$(printf '%s\n' "$windows" | awk -F '\t' 'BEGIN { OFS="\t" }
    {
      if ($4 == "excluded") marker="◇"
      else if ($4 == "error" || $4 == "unknown") marker="!"
      else if ($4 == "running") marker="●"
      else if ($4 == "question") marker="?"
      else if ($4 == "done") marker="✓"
      else if ($4 == "later") marker="◷"
      else if ($4 == "idle") marker="○"
      else if ($4 != "" && $4 != "none") marker="!"
      else if (index($3, "!") == 1) marker="!"
      else if (index($3, "●") == 1) marker="●"
      else if (index($3, "?") == 1) marker="?"
      else if (index($3, "✓") == 1) marker="✓"
      else if (index($3, "◷") == 1) marker="◷"
      else if (index($3, "○") == 1) marker="○"
      else next
      if (marker == "!" || marker == "◇") {
        title=$3
        sub(/^[!?✓●◷○◇] ?/, "", title)
        $2=substr($2, 1, length($2)-length($3)) marker " " title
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
    $4 == "◷" { l++ }
    $4 == "○" { d++ }
    $4 == "◇" { u++ }
    END { print e+0, b+0, c+0, a+0, l+0, d+0, u+0 }
  ')
  set -- $counts
  [ "$(($1 + $2 + $3 + $4 + $5 + $6 + $7))" -gt 0 ] || exit 0
  while :; do
    case $group in
      0) marker=!; count=$1 ;;
      1) marker=?; count=$2 ;;
      2) marker=✓; count=$3 ;;
      3) marker=●; count=$4 ;;
      4) marker=◷; count=$5 ;;
      5) marker=○; count=$6 ;;
      6) marker=◇; count=$7 ;;
    esac
    [ "$count" -gt 0 ] && break
    group=$(((group + direction + 7) % 7))
  done
  red=$(printf '\033[31m'); later=$(printf '\033[38;2;156;175;192m'); reset=$(printf '\033[0m')
  header=$(printf '%s\n' "$counts" | awk -v group="$group" -v red="$red" -v later="$later" -v reset="$reset" '
    BEGIN { split("! ? ✓ ● ◷ ○ ◇", markers, " ") }
    {
      for (i=1; i<=NF; i++) {
        if ($i == 0) continue
        counts=counts sprintf(" %-3s", $i)
        label=(i == group+1 ? "[" markers[i] (i == 7 ? " Unlisted" : "") "]" : " " markers[i] (i == 7 ? " Unlisted" : "") " ")
        labels=labels (labels == "" ? "" : " ") (i == 1 ? red label reset : i == 5 ? later label reset : label)
      }
      print counts "\n" labels
    }
  ')

  result=$(
    printf '%s\n' "$windows" |
      awk -F '\t' -v marker="$marker" -v red="$red" -v later="$later" -v reset="$reset" '$4 == marker { print $1 "\t" (marker == "!" ? red $2 reset : marker == "◷" ? later $2 reset : $2) }' |
      fzf --ansi --delimiter "$(printf '\t')" --with-nth 2 \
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
    left)  direction=-1; group=$(((group + 6) % 7)); continue ;;
    right) direction=1; group=$(((group + 1) % 7)); continue ;;
  esac
  [ "$status" -eq 0 ] || exit 0
  selected=${rest#*"$nl"}
  [ "$selected" != "$rest" ] && [ -n "$selected" ] || exit 0
  tmux switch-client -t "$(printf '%s\n' "$selected" | cut -f1)"
  exit
done
