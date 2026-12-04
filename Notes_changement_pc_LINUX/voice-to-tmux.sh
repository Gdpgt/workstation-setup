#!/usr/bin/env bash
# Pousse un prompt dans la fenetre tmux $VOICE_TARGET de $VOICE_HOST (defaut devbox).
#   voice-to-tmux <fichier>   "editeur" Ctrl+G : envoie puis vide le fichier
#   voice-to-tmux --hook      hook UserPromptSubmit (JSON sur stdin) : envoie puis
#                             bloque le prompt (exit 2), il ne part pas au modele local
set -euo pipefail

send_or_copy() {
    local text=$1
    if [[ -n "${VOICE_TARGET:-}" ]] && printf '%s' "$text" \
        | ssh -o BatchMode=yes -o ConnectTimeout=5 "${VOICE_HOST:-devbox}" \
          "tmux load-buffer -b voice - && tmux paste-buffer -p -d -b voice -t $(printf '%q' "$VOICE_TARGET")"; then
        echo "Envoyé → $VOICE_TARGET"
    else
        printf '%s' "$text" | wl-copy
        echo "Envoi tmux impossible : texte copié dans le presse-papier."
    fi
}

if [[ ${1:-} == --hook ]]; then
    text=$(jq -r '.prompt // empty')
    # Prompt vide ou commande (/exit, /voice...) : laisse passer.
    [[ -n ${text//[[:space:]]/} && $text != /* ]] || exit 0
    send_or_copy "$text" >&2
    exit 2
fi

file=$1
[[ -s "$file" ]] || exit 0
send_or_copy "$(<"$file")" >&2
: > "$file"
