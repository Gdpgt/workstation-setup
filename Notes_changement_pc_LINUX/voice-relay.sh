#!/usr/bin/env bash
set -euo pipefail
host=${1:-devbox}
remote() { ssh -n -o BatchMode=yes -o ConnectTimeout=5 "$host" "$@"; }

mapfile -t sessions < <(remote tmux list-sessions -F "'#{session_name}'")
(( ${#sessions[@]} )) || { echo "Aucune session tmux sur $host" >&2; exit 1; }
PS3="Session : "
select session in "${sessions[@]}"; do [[ -n "$session" ]] && break; done

mapfile -t windows < <(remote tmux list-windows -t "$(printf '%q' "$session")" \
  -F "'#{window_index}  #{window_name}  (#{pane_current_command})'")
PS3="Fenêtre : "
select window in "${windows[@]}"; do [[ -n "$window" ]] && break; done

export VOICE_HOST=$host VOICE_TARGET="$session:${window%% *}"
echo "Dictée → $VOICE_HOST $VOICE_TARGET"
# Dossier de travail hors du home visible : Claude n'y lit ni n'y ecrit rien d'utile.
workdir="${XDG_STATE_HOME:-$HOME/.local/state}/voice-relay"
mkdir -p "$workdir" && cd "$workdir"

# Reglages propres a cette session (--settings) : mode tap, et hook qui envoie
# chaque prompt valide vers tmux au lieu du modele local. Ctrl+G reste dispo.
relay="$HOME/.local/bin/voice-to-tmux"
settings=$(jq -n --arg cmd "$relay --hook" '{
  voice: {enabled: true, mode: "tap"},
  hooks: {UserPromptSubmit: [{hooks: [{type: "command", command: $cmd}]}]}
}')
VISUAL="$relay" EDITOR="$relay" exec claude --settings "$settings"
