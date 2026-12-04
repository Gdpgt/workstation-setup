#!/usr/bin/env bash
set -euo pipefail
file=$1
[[ -s "$file" ]] || exit 0
text=$(<"$file")
if [[ -n "${VOICE_TARGET:-}" ]] && printf '%s' "$text" \
    | ssh -o BatchMode=yes -o ConnectTimeout=5 "${VOICE_HOST:-devbox}" \
      "tmux load-buffer -b voice - && tmux paste-buffer -p -d -b voice -t $(printf '%q' "$VOICE_TARGET")"; then
  :
else
  printf '%s' "$text" | wl-copy
  echo "Envoi tmux impossible : texte copié dans le presse-papier." >&2
fi
: > "$file"
