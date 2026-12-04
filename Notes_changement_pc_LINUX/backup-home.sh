#!/usr/bin/env bash
#
# backup-home.sh — Sauvegarde ponctuelle des fichiers du home que setup.sh ne
# recree pas (cles SSH/GPG, dotfiles, donnees flatpak, config Claude Code).
# A lancer avant chaque montee de version majeure de l'OS.
#
#   backup-home              sauvegarde (restic) puis copie chiffree sur le cloud
#   backup-home --restore    restaure le dernier snapshot dans un dossier a part
#
# Le depot restic vit sur un serveur joignable en SSH (HDD externe chiffre,
# monte/demonte par un hook cote serveur), puis est synchronise vers un remote
# rclone par le serveur. Les parametres propres a la machine sont dans
# ~/.config/backup-home.conf (hors depot : cf. backup-home.conf.example).

set -euo pipefail

CONF_FILE="$HOME/.config/backup-home.conf"
PASSWORD_FILE="$HOME/.config/restic/password"
KEEP_LAST=10
BACKUP_DIRS=(.ssh .gnupg .var .claude)
EXCLUDES=('.var/app/*/cache')
SKIP_FILES=(.bash_history)

if [[ -t 1 ]]; then
    C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_RED=$'\033[31m'; C_CYAN=$'\033[36m'; C_RESET=$'\033[0m'
else
    C_GREEN='' C_YELLOW='' C_RED='' C_CYAN='' C_RESET=''
fi
info() { echo "${C_CYAN}--> $*${C_RESET}"; }
ok()   { echo "${C_GREEN}[OK] $*${C_RESET}"; }
warn() { echo "${C_YELLOW}[!]  $*${C_RESET}"; }
die()  { echo "${C_RED}[ERREUR] $*${C_RESET}" >&2; exit 1; }

WE_MOUNTED=false

load_config() {
    [[ -f $CONF_FILE ]] || die "$CONF_FILE absent : copier backup-home.conf.example et le remplir (valeurs dans Bitwarden)"
    # shellcheck source=/dev/null
    source "$CONF_FILE"
    local var
    for var in PVE_HOST PVE_MOUNT PVE_HOOK REPO_PATH CLOUD_REMOTE PVE_RCLONE_CONFIG; do
        [[ -n ${!var:-} ]] || die "$var manquant dans $CONF_FILE"
    done
    [[ -s $PASSWORD_FILE ]] || die "$PASSWORD_FILE absent : y deposer le mot de passe restic (Bitwarden), chmod 600"
    command -v restic >/dev/null || die "restic absent : sudo dnf install restic"
    export RESTIC_REPOSITORY="sftp:$PVE_HOST:$REPO_PATH"
    export RESTIC_PASSWORD_FILE="$PASSWORD_FILE"
}

remote() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$PVE_HOST" "$@"; }

vzdump_running() { ! remote 'flock -n /var/run/vzdump.lock true'; }

mount_hdd() {
    remote true || die "$PVE_HOST injoignable en SSH"
    vzdump_running && die "une sauvegarde vzdump tourne sur $PVE_HOST : relancer plus tard"
    if remote "mountpoint -q '$PVE_MOUNT'"; then
        warn "HDD deja monte sur $PVE_HOST : il sera laisse monte"
        return
    fi
    info "Deverrouillage et montage du HDD sur $PVE_HOST..."
    remote "'$PVE_HOOK' job-init" || die "montage du HDD impossible (branche ?)"
    WE_MOUNTED=true
    ok "HDD monte"
}

unmount_hdd() {
    [[ $WE_MOUNTED == true ]] || return 0
    WE_MOUNTED=false
    if vzdump_running; then
        warn "vzdump a demarre entre-temps : HDD laisse monte, son hook le demontera"
        return 0
    fi
    remote "'$PVE_HOOK' job-abort" >/dev/null && ok "HDD demonte et verrouille" \
        || warn "demontage du HDD impossible : verifier sur $PVE_HOST avant de le debrancher"
}

ensure_repo() {
    restic cat config >/dev/null 2>&1 && return
    info "Premier lancement : creation du depot restic"
    remote "mkdir -p '$(dirname "$REPO_PATH")'"
    restic init
}

backup_paths() {
    local d f
    for d in "${BACKUP_DIRS[@]}"; do
        [[ -e $HOME/$d ]] && echo "$HOME/$d"
    done
    for f in "$HOME"/.[!.]*; do
        [[ -f $f && ! -L $f ]] || continue
        [[ " ${SKIP_FILES[*]} " == *" ${f##*/} "* ]] || echo "$f"
    done
}

run_backup() {
    local -a paths excludes=()
    local e
    mapfile -t paths < <(backup_paths)
    for e in "${EXCLUDES[@]}"; do excludes+=(--exclude "$HOME/$e"); done
    info "Sauvegarde de ${#paths[@]} elements vers $RESTIC_REPOSITORY"
    restic backup --tag backup-home "${excludes[@]}" "${paths[@]}"
    info "Rotation : on garde les $KEEP_LAST derniers snapshots"
    restic forget --tag backup-home --group-by host,tags --keep-last "$KEEP_LAST" --prune
    info "Verification de l'integrite du depot"
    restic check
}

sync_cloud() {
    info "Copie du depot vers $CLOUD_REMOTE (depuis $PVE_HOST)..."
    remote "RCLONE_CONFIG='$PVE_RCLONE_CONFIG' rclone sync --drive-use-trash=false --retries 3 '$REPO_PATH' '$CLOUD_REMOTE'" \
        && ok "Copie cloud terminee" \
        || warn "copie cloud echouee : la sauvegarde locale reste valide"
}

run_restore() {
    local target
    target="$HOME/backup-home-restore-$(date +%Y%m%d-%H%M)"
    info "Restauration du dernier snapshot dans $target"
    restic restore latest --tag backup-home --target "$target"
    ok "Restaure. Contenu :"
    ls -A "$target$HOME"
    echo
    echo "Les fichiers sont a leur chemin d'origine sous $target$HOME/."
    echo "Apercu de la recopie (ne modifie rien) :"
    echo "  rsync -aHAX --dry-run --itemize-changes '$target$HOME/' ~/"
    echo "Recopie reelle :"
    echo "  rsync -aHAX '$target$HOME/' ~/"
}

main() {
    local start=$SECONDS
    case "${1:-}" in
        '')         MODE=backup ;;
        --restore)  MODE=restore ;;
        -h|--help)  sed -n '3,13p' "$0"; exit 0 ;;
        *)          die "option inconnue : $1 (voir --help)" ;;
    esac
    load_config
    trap unmount_hdd EXIT
    mount_hdd
    ensure_repo
    if [[ $MODE == backup ]]; then
        run_backup
        sync_cloud
        restic snapshots --tag backup-home --group-by host,tags --latest 1 --compact
    else
        run_restore
    fi
    unmount_hdd
    ok "Termine en $(( (SECONDS - start) / 60 )) min $(( (SECONDS - start) % 60 )) s"
}

main "$@"
