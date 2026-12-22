# Provisionnement nouveau PC Windows 11

## Workflow (rapide)

Tout est automatisé via le script `setup.ps1` dans le repo `workstation-setup`.
Le script provisionne **n'importe quel nouveau PC Windows 11** (rien codé en dur).

### Étape 1 — Pré-requis manuel (PowerShell ADMIN)

```powershell
# WSL2 (requis par Docker Desktop ET Antigravity IDE)
wsl --install
```

Redémarrer le PC.

### Étape 2 — Bootstrap (amorçage en une commande, PowerShell USER)

Installe git, clone le repo dans `~\code`, et installe **Claude Code en natif** :

```powershell
irm https://raw.githubusercontent.com/Gdpgt/workstation-setup/main/Notes_changement_pc_WINDOWS_perso/bootstrap.ps1 | iex
```

> ⚠️ **Repo privé** : ce fetch anonyme échoue (404) tant que le repo n'est pas
> public ou sans token GitHub. Le `git clone` interne du bootstrap, lui, passe par
> tes creds git.

> ⚠️ **Le bootstrap saute l'install si `claude` est déjà dans le PATH**
> (`bootstrap.ps1:79`), quel que soit son canal d'origine. Le message vert
> « Claude Code deja installe » ne garantit donc **pas** que tu es en natif : une
> install npm antérieure suffit à déclencher le skip, sans erreur ni avertissement.
> Le PC Fedora est tombé exactement dans ce piège (constaté le 2026-09-08).
>
> Pour connaître le canal réel — seul moyen fiable :
> ```powershell
> claude doctor      # diagnostic en lecture seule, n'ouvre pas de session
> ```
> La ligne `Running:` affiche `native`, `npm-global` ou `winget`. Vérifie aussi
> `Auto-updates:` et `Last update attempt:`.
>
> **Pour basculer npm → natif** (facultatif, cf. l'encadré « Via npm global ») :
> `npm uninstall -g @anthropic-ai/claude-code`, puis
> `irm https://claude.ai/install.ps1 | iex`. À lancer depuis un terminal normal,
> pas depuis une session Claude Code (elle se couperait l'herbe sous le pied).

> La voie `irm | iex` s'exécute en mémoire → pas besoin de toucher l'ExecutionPolicy.
> (Si tu télécharges le fichier `.ps1` pour le lancer, là il faudrait
> `Set-ExecutionPolicy -Scope Process Bypass`.)
> Voir aussi « Provisionner avec Claude Code » plus bas.

### Étape 3 — Lancer le script (PowerShell USER, pas admin)

```powershell
cd ~\code\workstation-setup\Notes_changement_pc_WINDOWS_perso
.\setup.ps1
```

Le script logue le run (fil narratif + exit code) dans
`%LOCALAPPDATA%\workstation-setup\last-run.log` (via `Start-Transcript`). Il fait,
dans l'ordre :
1. Check pré-requis (mode user, WSL2 OK, winget dispo)
2. Installe tous les paquets winget
3. Installe Scoop + buckets + paquets dev
4. Configure le `.gitconfig` (options + alias via `git config --global`) —
   n'écrit pas l'identité (`user.name`/`user.email`), qui reste manuelle. Puis
   crée `~/.gitignore_global` (pointé par `core.excludesfile`) **si absent** :
   exclusions OS / IDE / build / `.env` (UTF-8 sans BOM). Enfin pose l'identité
   perso (email de contact public `contact@guillaumedepuget.fr`) pour les repos
   sous `~/code` via `includeIf` (repo public → ni le gmail perso ni l'email pro
   exposés ; repos pro sous `~/workspace` = email pro). Pas de `color.*` : `auto`
   est le défaut de git depuis 1.8.4
5. Installe les CLI IA via npm (`codex`) + Angular CLI (`@angular/cli` → `ng`).
   **Claude Code = natif** (bootstrap), plus via npm ; le script retire l'ancien
   npm orphelin s'il traîne
6. Installe **Antigravity CLI** via l'installer officiel Google (`irm | iex`) —
   remplace Gemini CLI, deadline 18 juin 2026 pour les comptes consumer
7. Installe les modules PowerShell (posh-git…)
8. Pose le **profil PowerShell** partagé (posh-git, wrapper `mvnw`, alias `dc`,
   encodage UTF-8 console) — copie `profile.workstation.ps1` et l'ajoute en
   dot-source dans `$PROFILE` (sans écraser les persos locales)
9. Pose le **lancement des applis à l'ouverture de session** (IntelliJ, Chrome,
   Outlook, Teams, Marvin) — copie `launch-apps.ps1` dans
   `%LOCALAPPDATA%\StartupApps\` + raccourci « Lancer mes applis » dans
   `shell:startup`
10. Configure `CLAUDE_CODE_GIT_BASH_PATH`
11. Affiche la checklist des étapes manuelles restantes

Idempotent : on peut le relancer sans casser quoi que ce soit.

> **Opt-in (PowerShell ADMIN, non lancé par le run normal)** : `.\setup.ps1
> -EnrollTpm` active BitLocker TPM+PIN (boot par PIN). Cf. section dédiée plus bas.
>
> **Opt-in à lancer après le run (PowerShell ADMIN)** : `.\setup.ps1 -HardenDb` passe MySQL,
> PostgreSQL et MongoDB en démarrage **Manuel** + écoute **localhost**. Le run normal te le
> rappelle en fin de script tant que des bases démarrent encore automatiquement.

> ⚠️ **UAC** : malgré `--silent`, des prompts UAC vont apparaître pour les apps
> qui requièrent admin (Docker Desktop, PostgreSQL, MySQL, MongoDB Server).
> Le flag `--silent` passe au installer, pas à UAC.

### Comment savoir si tout s'est bien passé ?

À la fin du run, le script :

- **Succès complet** → section `Termine` en vert + `[OK] Toutes les
  installations ont reussi.` + exit code `0`.
- **Au moins un échec** → encart rouge `ECHEC(S) D'INSTALLATION : N`
  avec récap groupé par type (winget / scoop / npm / pwsh / curl), incluant pour
  chaque paquet KO :
  - le code de retour
  - le chemin du log conservé dans `%TEMP%` (`setup_<type>_<pkg>_<timestamp>.log`)
  - exit code `2`

Pour voir un log : `notepad <chemin>` (le chemin est affiché dans le récap).

Le script est idempotent : après avoir corrigé la cause, on peut le relancer
et il ne touche pas à ce qui est déjà installé.

> 💡 Les logs des installations **réussies** sont supprimés à la volée (pas
> de pollution dans `%TEMP%`). Seuls les logs d'échec sont conservés.

### Étape 4 — Étapes manuelles

Le script imprime la checklist détaillée à la fin. En résumé :

- [ ] **Bases de données (ACTION REQUISE)** : `.\setup.ps1 -HardenDb` en PowerShell ADMIN,
      puis démarrage à la demande avec `dbstart` / `dbstop` (cf. section dédiée)
- [ ] Docker Desktop : activer le backend WSL2
- [ ] PostgreSQL : changer le mot de passe `postgres` par défaut (voir ci-dessous)
- [ ] MySQL : noter le mot de passe root généré pendant l'install (UAC interactif)
- [ ] **Antigravity IDE** : install manuelle (voir note ci-dessous)
- [ ] Marvin, Freedom, Mem.ai (installeurs propriétaires)
- [ ] Authent dans les CLI IA (`claude`, `codex auth`, `agy auth`)
- [ ] Angular (VSCode) : installer l'extension **Angular Language Service**
      (`Angular.ng-template`). Optionnel : extension Chrome **Angular DevTools**.
      `ng` est posé par le script (npm global).
- [ ] Git identité (`user.name` + `user.email`) — options et alias déjà posés par le script
- [ ] **JDK dans IntelliJ** (Project Structure > SDKs) et LibreOffice : déclarer
      les JDK via l'alias stable de Scoop, **jamais** via un chemin de version :
      ```
      %USERPROFILE%\scoop\apps\temurin17-jdk\current
      %USERPROFILE%\scoop\apps\temurin21-jdk\current
      %USERPROFILE%\scoop\apps\temurin25-jdk\current
      ```
      `current` est une **jonction de répertoire** que Scoop repointe tout seul à
      chaque `scoop update` — c'est fait pour ça. Un chemin de version
      (`...\25.0.4-7\`) devient invalide au premier `scoop cleanup`.
- [ ] Basculer Windows Terminal sur le profil PowerShell 7 (pwsh)

> ℹ️ Le profil PowerShell (posh-git, `mvnw`, `dc`, UTF-8) est désormais **posé
> par le script** (étape 8). Il est dot-sourcé depuis `$PROFILE` ; les ajouts
> locaux non versionnés (ex. fonction `deploy` boulot) sont préservés. Lance
> `setup.ps1` **sous pwsh 7** pour cibler le bon `$PROFILE`.

## ⚠️ Cas particulier : Antigravity (post Google I/O 2026)

**Mise à jour majeure le 19 mai 2026.** À l'origine (novembre 2025),
Antigravity était un IDE AI standalone basé sur VS Code. Depuis Google I/O
2026, la marque **Antigravity** désigne une plateforme à 4 surfaces sur un
seul agent harness partagé :

| Surface | Type | Statut script |
|---|---|---|
| **Antigravity 2.0** | App desktop (orchestrateur d'agents, plus un IDE) | Manuel |
| **Antigravity CLI** | Terminal (binaire `agy`, écrit en Go) | ✅ Automatisé (`irm \| iex`) |
| **Antigravity SDK** | Programmation d'agents custom | Pas concerné |
| **Antigravity IDE** | L'IDE historique de novembre 2025 | Manuel |

**Conséquences pratiques** pour ce script :

- **Antigravity CLI** est installé automatiquement via le script PowerShell
  officiel (`irm https://antigravity.google/cli/install.ps1 | iex`). Il
  **remplace Gemini CLI**, qui s'arrête le 18 juin 2026 pour les comptes
  consumer (Google AI Pro/Ultra + tier gratuit).
- **Antigravity IDE** reste en install manuelle. Le winget package
  `Google.Antigravity` pointe désormais vers l'app desktop v2.0 (orchestrateur
  d'agents, plus un IDE). Un nouveau package pour l'IDE historique est en
  cours de création sur winget-pkgs (issue
  [#376908](https://github.com/microsoft/winget-pkgs/issues/376908)).
- **Tant que le nouveau package ID n'est pas publié** :
  - Le script n'installe PAS l'IDE (ligne commentée dans `$WingetPackages`)
  - DL manuel : <https://antigravity.google/download>
  - Quand le package sera dispo (probablement `Google.AntigravityIDE`),
    décommenter la ligne dans `$WingetPackages`

## Dictée vocale vers devbox (`voice-relay`)

En VS Code Remote-SSH, le terminal tourne sur devbox, qui n'a pas de micro : `/voice`
y est inutilisable. `voice-relay` fait la dictée dans un Claude **local** (Windows) et
pousse le texte dans le prompt du Claude distant, dans la fenêtre tmux choisie.
Même outil que côté Fedora (cf. Note Fedora pour le principe et le piège ssh).

**Pré-requis** : Claude Code installé, `ssh devbox` sans mot de passe (clé, via
Tailscale) **déjà fait une fois à la main** (clé d'hôte acceptée ; service
`ssh-agent` démarré si la clé a une passphrase), accès micro autorisé
(Paramètres › Confidentialité et sécurité › Microphone › « Autoriser les
applications de bureau »).

### Installation

Faite par `setup.ps1` (section « Dictee vocale ») : copie de `voice-relay.cmd`,
`voice-to-tmux.cmd`, `Invoke-VoiceRelay.ps1` et `Send-VoiceToTmux.ps1` dans
`%LOCALAPPDATA%\VoiceRelay\`, dossier ajouté au **PATH utilisateur**. La commande
marche depuis cmd, Windows PowerShell et pwsh, sans profil à modifier. Relancer
`setup.ps1` après un `git pull` pour mettre à jour. **Redémarrer VS Code** ensuite
(ses terminaux héritent de l'ancien PATH).

### Utilisation

1. Ouvrir un terminal **local** : dans la fenêtre Remote-SSH, `Ctrl+Shift+P` →
   « Terminal: Create New Integrated Terminal (Local) ».
2. `voice-relay` (ou `voice-relay <hôte>`), choisir la session puis la fenêtre.
3. Dans le Claude local (dictée déjà active, **mode tap**) : **Espace** une fois,
   parler, **Espace** à nouveau → le texte arrive dans le prompt distant, **non
   validé**. Moins de 3 mots : valider avec Entrée. **Ctrl+G** marche aussi. Si ssh
   échoue, le texte est copié dans le presse-papier.
4. Changer de cible : `/exit` et relancer.

Spécificités Windows :

- Les `.cmd` lancent **pwsh 7** s'il est présent, sinon Windows PowerShell 5.1.
  Les `.ps1` ont des noms distincts des `.cmd` : `voice-relay` ne résout que le
  `.cmd` (sinon PowerShell pourrait prendre le `.ps1` et buter sur l'execution policy).
- Même principe que Fedora : `claude --settings <fichier>` (écrit dans
  `%LOCALAPPDATA%\VoiceRelay\session\settings.json`, fichier plutôt que JSON en
  argument car PS 5.1 casse les guillemets des arguments natifs) active le mode tap
  et le hook `UserPromptSubmit` = `Send-VoiceToTmux.ps1 -Hook`, qui envoie le prompt
  vers tmux puis le bloque (exit 2). Chemin du hook en `/` : il peut être lancé par
  Git Bash comme par cmd.
- `$EDITOR` = `voice-to-tmux.cmd`, nom nu résolu via le PATH : ni espace, ni
  argument, ni backslash à interpréter par le shell qui lance l'éditeur.
- Scripts `.ps1` en **ASCII** : Windows PowerShell 5.1 lit l'UTF-8 sans BOM en ANSI.
- `Send-VoiceToTmux.ps1` envoie le texte à ssh depuis un fichier temp UTF-8
  (`Start-Process -RedirectStandardInput`) : le pipe natif de PS 5.1 ré-encode en
  ASCII et perdrait les accents. Sortie de ssh décodée en UTF-8 dans
  `Invoke-VoiceRelay.ps1` (noms de session accentués).
- PATH modifié en brut dans `HKCU\Environment` (REG_EXPAND_SZ préservé).

---

## Provisionner avec Claude Code (boucle de réparation)

Le bootstrap installe Claude Code pour qu'il **corrige les erreurs du provisioning
à ma place**. Modèle d'exécution (le seul fiable) : **moi je lance le script** (je
gère les UAC / le PIN BitLocker, je vois la sortie en direct), **Claude lit le
résultat sur disque et corrige**. Son outil shell est non-interactif → il ne peut
pas répondre aux prompts UAC.

1. PC vierge → WSL2 (Étape 1) → bootstrap (Étape 2).
2. Nouveau terminal → `cd ~\code\workstation-setup` → `claude` → login (compte
   Pro/Max/Team/Enterprise/Console **requis**, le gratuit ne marche pas).
3. **Moi** : `.\setup.ps1`.
4. Si exit 2, dire à Claude : « lis `%LOCALAPPDATA%\workstation-setup\last-run.log`
   (+ les logs `%TEMP%\setup_*`) et corrige les erreurs, je relance ». Il édite
   `setup.ps1` + cette note.
5. Relancer (idempotent) jusqu'à exit 0.
6. Étape opt-in à lancer **moi-même** en PowerShell ADMIN : `.\setup.ps1 -EnrollTpm`.

> Le transcript `last-run.log` capture le fil narratif (sections, OK/échecs, recap).
> Le **détail** winget/scoop/npm reste dans `%TEMP%\setup_*.log` (il ne passe pas par
> la console). Claude lit les deux.

## ⚠️ Cas particulier : BitLocker TPM + PIN (opt-in)

But : booter **sans** que Windows déverrouille le disque silencieusement — un
**PIN** court est demandé au démarrage. Lance (opt-in, exige l'ADMIN) :

```powershell
# Depuis un PowerShell ADMINISTRATEUR :
.\setup.ps1 -EnrollTpm
```

Ce que ça fait (`Invoke-BitLockerEnroll`, idempotent) :
1. vérifie le TPM (`Get-Tpm`) ;
2. autorise le PIN par policy registre `HKLM\…\FVE` : `UseAdvancedStartup=1`,
   **`UseTPMPIN=2`** (2 = *Allow*, pas 1 = *Require*) ;
3. selon l'état du disque :
   - **clair** : `Enable-BitLocker -EncryptionMethod XtsAes256 -TpmAndPinProtector
     -Pin … -UsedSpaceOnly`, puis ajoute une clé de récupération ;
   - **déjà chiffré (Device Encryption)** : ajoute le protecteur **TpmPin** PUIS
     **retire le protecteur Tpm-seul** (sinon le boot ne demande jamais le PIN) ;
4. **affiche la clé de récupération** à l'écran.

> ⚠️ **NOTE LA CLÉ DE RÉCUPÉRATION** hors machine (gestionnaire de mots de passe /
> papier). Sans elle, une panne TPM ou une **MAJ firmware** = données perdues. Une
> MAJ firmware peut d'ailleurs déclencher l'écran de récupération BitLocker au boot.
> Bonne pratique avant une MAJ firmware connue : `Suspend-BitLocker -RebootCount 1`.
> La clé est **affichée**, jamais écrite en clair sur le disque qu'on chiffre.

## ⚠️ Cas particulier : Bases à la demande (`-HardenDb`, `dbstart` / `dbstop`)

winget installe MySQL, PostgreSQL et MongoDB comme services Windows en démarrage
**Automatic** : ils tournent en permanence. `.\setup.ps1 -HardenDb` (PowerShell **ADMIN**,
opt-in comme `-EnrollTpm`) :

- détecte les services par le **chemin de l'exécutable** (`mysqld.exe`, `pg_ctl.exe`,
  `mongod.exe`), pas par le nom (`postgresql-x64-NN`, `MySQL80`/`MySQL96`, MySQL Router…) ;
- ne modifie la config que si l'écoute n'est pas déjà locale : `bind-address` dans `my.ini`
  (MySQL écoute sur toutes les interfaces par défaut), `listen_addresses` dans
  `postgresql.conf`, `net.bindIp` dans `mongod.cfg` (PostgreSQL et MongoDB sont normalement
  déjà locaux). Sauvegarde `.bak` créée **une seule fois**, écriture UTF-8 sans BOM ;
- passe le service en **Manual** et l'arrête (la config s'applique donc au prochain démarrage).

Ensuite, dans un **nouveau** PowerShell USER (profil rechargé) :

```powershell
dbstart            # les 3 bases      | dbstart pg    | dbstart mysql | dbstart mongo
dbstop             # idem pour l'arrêt
```

Démarrer/arrêter un service exige l'admin : hors shell admin, la fonction s'élève
elle-même → **un prompt UAC par appel**.

> ⚠️ **Non testé sur machine réelle** (écrit depuis Linux). Après le premier usage :
> `Get-Service` (StartType Manual) et `netstat -ano | findstr "3306 5432 27017"` (→ `127.0.0.1`).
> Les étapes PostgreSQL / MySQL de cette Note supposent la base démarrée : `dbstart` d'abord.

## ⚠️ Cas particulier : PostgreSQL

L'install winget unattended utilise les valeurs par défaut, dont le mot de passe
SUPERUSER `postgres`. À changer immédiatement après l'install :

```powershell
# PowerShell USER
# Ouvrir psql en tant que postgres (mot de passe : postgres)
psql -U postgres

# Dans psql :
ALTER USER postgres WITH PASSWORD '<nouveau_mdp>';
\q
```

## Logiciels installés (pour référence)

### Via Winget (script)

| Catégorie | Logiciel | ID Winget |
|---|---|---|
| Shell | PowerShell 7 | `Microsoft.PowerShell` |
| Navigateur | Chrome | `Google.Chrome` |
| Bureautique | Foxit Reader | `Foxit.FoxitReader` |
| Bureautique | LibreOffice | `TheDocumentFoundation.LibreOffice` |
| ~~IDE~~ | ~~Google Antigravity~~ | ~~`Google.Antigravity`~~ (cf. note ci-dessus) |
| BDD | PostgreSQL | `PostgreSQL.PostgreSQL` |
| BDD | MySQL | `Oracle.MySQL` |
| BDD | MongoDB Server | `MongoDB.Server` |
| BDD | MongoDB Shell (mongosh) | `MongoDB.Shell` |
| BDD | MongoDB Compass | `MongoDB.Compass.Full` |
| Conteneurs | Docker Desktop | `Docker.DockerDesktop` |
| Mail | Thunderbird | `Mozilla.Thunderbird` |
| Éditeur | Notepad++ | `Notepad++.Notepad++` |
| Loisirs | Stremio | `Stremio.Stremio` |
| Loisirs | Steam | `Valve.Steam` |
| Cloud | Dropbox | `Dropbox.Dropbox` |
| Image/PDF | ImageMagick | `ImageMagick.ImageMagick` |

### Via Scoop (script, buckets `main` + `extras` + `java`)

| Catégorie | Logiciel | Paquet Scoop |
|---|---|---|
| IDE | VSCode | `vscode` |
| IDE | IntelliJ IDEA Community | `idea` |
| Build | Maven | `maven` |
| JDK | Temurin 17/21/25 | `temurin{17,21,25}-jdk` |
| Runtime | Node.js LTS | `nodejs-lts` |
| Runtime | Python LTS | `python` |
| API | Bruno | `bruno` |
| BDD | DBeaver | `dbeaver` |
| Média | ffmpeg | `ffmpeg` (requis par yt-dlp) |
| Média | yt-dlp | `yt-dlp` |
| VCS | Git | `git` |
| Image/PDF | Ghostscript | `ghostscript` |

> 💡 **ImageMagick via Winget, Ghostscript via Scoop** — répartition volontaire :
> - **ImageMagick** est routé par Winget (`ImageMagick.ImageMagick`), **pas** par Scoop :
>   le paquet Scoop `imagemagick` dépend de `innounp`, dont le manifeste amont (bucket
>   `main`) pointe encore vers un fichier renommé côté GitHub → **404** à l'install sur
>   un PC neuf. Winget n'a pas cette dépendance.
> - **Ghostscript** reste sur Scoop (`ghostscript`, bucket `main`) car Artifex a
>   **dépublié** son paquet Winget (`ArtifexSoftware.GhostScript` → 404). Le manifeste
>   Scoop tire l'exe officiel via 7z, **sans** `innounp`.

### Via npm global (script)

- `@openai/codex`
- `@angular/cli` (fournit `ng`) — tooling de dev front Angular, pas une CLI IA.
  Installé en latest (non pinné). `ng` est sur le PATH une fois Node/npm en place
  (Scoop `nodejs-lts`), après ouverture d'un nouveau terminal.

> **Claude Code n'est plus installé via npm** (2026-06-19). Il est posé en **natif**
> par `bootstrap.ps1` (`irm https://claude.ai/install.ps1 | iex`), avec auto-update.
> Garder aussi le npm créerait deux binaires `claude` dans le PATH → source unique
> = le natif. Le script retire l'ancien `@anthropic-ai/claude-code` npm s'il traîne.
>
> ⚠️ **Le motif n'est PAS d'éviter Node** (corrigé le 2026-09-08). Le paquet npm
> installe le **même binaire natif**, tiré via une dépendance optionnelle par
> plateforme : *« the installed `claude` binary does not itself invoke Node »*
> ([doc officielle](https://code.claude.com/docs/en/setup)). Node ne sert qu'à
> l'install et aux MAJ, jamais à l'exécution. Les vraies raisons de préférer le
> natif : c'est le canal marqué *« Native Install (Recommended) »* par la doc, et
> ses MAJ ne dépendent pas d'un Node ≥ 22 (exigé par le paquet npm depuis la
> v2.1.198). Les commentaires « sans Node » de `bootstrap.sh` et `bootstrap.ps1`
> ont été corrigés le 2026-09-08.
>
> 💡 Sur Windows il existe aussi `winget install Anthropic.ClaudeCode`, **non
> retenu** : les installs WinGet ne s'auto-updatent pas (il faudrait
> `winget upgrade Anthropic.ClaudeCode` à la main), alors que le natif le fait seul.

### Via bootstrap (natif)

- **Claude Code** — `irm https://claude.ai/install.ps1 | iex` (binaire dans
  `%USERPROFILE%\.local\bin`, auto-update). Installé par `bootstrap.ps1`.

> ⚠️ **`@google/gemini-cli` a été retiré** suite à Google I/O 2026 (19 mai 2026).
> Gemini CLI est déprécié pour les comptes consumer (Google AI Pro/Ultra +
> tier gratuit) avec arrêt de service le **18 juin 2026**. Il est remplacé par
> Antigravity CLI, installé via `irm | iex` (voir section suivante). Les comptes
> Enterprise Code Assist + utilisateurs API key gardent Gemini CLI indéfiniment.

### Via installer Google officiel (script, `irm | iex`)

- **Antigravity CLI** — `irm https://antigravity.google/cli/install.ps1 | iex`
  - Binaire installé : `agy`
  - Successeur de Gemini CLI (cf. note ci-dessus), écrit en Go
  - Partage le même agent harness que l'app desktop Antigravity 2.0
  - Le script vérifie post-install que `agy` est sur le PATH (parade contre
    le risque "200 OK avec body vide" de `irm | iex`)

### Via PowerShellGet (script)

- `posh-git` (autocomplétion Git dans PowerShell)

### Profil PowerShell (script)

- `Microsoft.PowerShell_profile.ps1` (versionné dans le repo) copié vers
  `<Documents>\PowerShell\profile.workstation.ps1`, dot-sourcé depuis `$PROFILE`.
  Contenu : `Import-Module posh-git`, wrapper `mvnw` (`Invoke-MvnwWrapper`,
  lançable depuis n'importe quel sous-dossier du projet), alias `dc`
  (`docker compose`), encodage UTF-8 console (psql).
  - Une fonction de déploiement propre à un projet pro est **volontairement
    hors repo** (contenu privé) : elle reste dans le `$PROFILE` local, préservée
    par le dot-source.

### Applis au démarrage de session (script)

- `launch-apps.ps1` (versionné) copié vers `%LOCALAPPDATA%\StartupApps\`, lancé par
  le raccourci `shell:startup\Lancer mes applis.lnk` (`powershell.exe` caché,
  `-ExecutionPolicy Bypass`).
- Lance IntelliJ, Chrome, Outlook (le **nouveau**, pas le classique), Teams et
  Marvin en les cherchant **par nom** dans le menu Démarrer : d'abord le raccourci
  `.lnk` (applis Win32), sinon l'AUMID via `Get-StartApps` + `shell:AppsFolder` (applis
  Store : Teams, nouvel Outlook). Aucun chemin codé en dur, donc insensible aux montées
  de version et à l'installeur (MSI, Store, winget, scoop, choco). Plusieurs versions
  d'IntelliJ → la plus récente (tri par numéro de version).
  - ⚠️ Pas de `shell:AppsFolder` pour les Win32 : leur AppID est un chemin
    (`{GUID}\…\idea64.exe`) et Explorer ouvre alors le dossier « Applications » au lieu
    de l'appli (constaté sur IntelliJ).
- Appli absente (ex. Marvin pas encore installé) → ligne dans
  `%LOCALAPPDATA%\StartupApps\launch-apps.log`, les autres se lancent quand même.
- Modifier la liste : éditer `$apps` dans `launch-apps.ps1` puis relancer `setup.ps1`.
- Chrome et Teams ne sont lancés **que s'ils ne tournent pas déjà** (`SkipIfRunning`) :
  normalement Windows les a déjà démarrés (Chrome rouvert avec ses fenêtres et onglets
  via les applis redémarrables + « Continuer là où je me suis arrêté » ; Teams coché
  dans Paramètres → Applications → Démarrage), et les relancer ouvrirait une fenêtre
  en plus. Le script ne sert que de filet de sécurité si ces mécanismes n'ont pas joué.
- Limites : ne restaure ni les onglets (c'est Chrome qui s'en charge), ni le placement
  des fenêtres sur les bureaux virtuels (pas d'API publique).

### Manuel (non scriptable)

- **Antigravity 2.0** (app desktop d'orchestration d'agents — DL sur https://antigravity.google/download)
- **Antigravity IDE** (l'IDE historique, en attendant la stabilisation du nouveau package winget)
- Marvin, Freedom, Mem.ai (auth ou installeurs propriétaires)

## Pourquoi cette répartition ?

- **Winget** par défaut : officiel Microsoft, natif Windows 11, supporte
  export/import, IDs publiés par les éditeurs eux-mêmes.
- **Scoop** réservé au dev CLI multi-versions (JDK, Node, Python) et aux outils
  portables sans besoin admin. Pas d'UAC, install user-space dans `~/scoop/`.
- **Chocolatey** abandonné : tout ce qui était dessus est désormais sur Winget.
  Plus besoin d'un 3ᵉ gestionnaire.
- **npm** pour les CLI IA car c'est leur canal de distribution principal
  (avec une alternative native pour Claude Code, voir plus haut).
- **PowerShellGet** pour les modules PowerShell purs (posh-git).

## Maintenance (1× par trimestre)

> ⚠️ **Contrairement à Fedora, cette passe manuelle est réellement nécessaire ici.**
> Sur Fedora, GNOME Software prend en charge dnf + Flatpak + metadata firmware
> tout seul (cf. la section Maintenance de la note Fedora). Sous Windows il n'y a
> aucun équivalent : **Windows Update ne met à jour ni les paquets Winget de la
> source community, ni quoi que ce soit installé par Scoop.** Il ne couvre que
> l'OS, les drivers et Defender.

**Toutes les commandes du bloc ci-dessous se lancent en PowerShell USER (pas
admin).** Aucune n'est à lancer en PowerShell ADMIN :

- `winget upgrade --all` : accepter les prompts UAC des applis installées pour
  toute la machine.
- `scoop` : les installs sont en user-space (`~/scoop/`).
- `npm update -g` : Node vient de Scoop, donc user-space aussi.
- `Update-Module` : les modules sont installés par `setup.ps1` en
  `-Scope CurrentUser`.

```powershell
# PowerShell USER
winget upgrade --all
scoop update *
scoop cleanup *   # supprime les anciennes versions : 'scoop update' les CONSERVE
npm update -g     # codex, @angular/cli ; Claude Code n'est plus ici (natif auto-updaté)
                  # /!\ respecte la plage semver d'origine : voir l'avertissement plus bas
Update-Module     # pour posh-git et autres modules PowerShell

# Antigravity CLI : pas de mise à jour native via npm/winget.
# Relancer simplement l'installer officiel pour avoir la dernière version :
#   irm https://antigravity.google/cli/install.ps1 | iex
# (ou : agy --version, si auto-update intégré, dépend des releases Google)
```

> 💡 **Pourquoi `scoop cleanup *`** : `scoop update` **ne supprime pas** l'ancienne
> version, elle est conservée jusqu'au `cleanup`. Sans lui, chaque JDK (~300 Mo)
> × 3 majeures × 4 trimestres = ~3,6 Go/an d'anciennes versions, avant même de
> compter VSCode, IntelliJ et Node. Ajouter `-k` (`scoop cleanup * -k`) vide en
> plus le cache de téléchargement.

> ⚠️ **`scoop cleanup` est justement le moment où un chemin figé casse.** Tant
> qu'on ne nettoie pas, une config pointant sur
> `...\temurin25-jdk\25.0.4-7\` survit aux mises à jour. Au premier `cleanup`,
> elle devient invalide. D'où l'étape « JDK dans l'IDE » de la checklist : il faut
> déclarer `...\temurin25-jdk\current`, jamais un chemin de version.

> 💡 **Basculer de majeure Java** (équivalent Windows de `sdk default`) :
> ```powershell
> scoop reset temurin21-jdk    # met les shims java/javac sur Temurin 21
> ```
> Les trois majeures restent installées côte à côte ; `reset` choisit seulement
> celle que le PATH expose.

### Qui dépend vraiment de ces commandes ?

| Source | Ne dépend PAS de la commande (updater intégré) | **Dépend de la commande** |
|---|---|---|
| **Winget** | Chrome (Google Update), Thunderbird (updater Mozilla), Docker Desktop (notif in-app), Steam, Dropbox, Stremio | Foxit Reader, LibreOffice, PostgreSQL, MySQL, MongoDB Server / Shell / Compass, Notepad++, ImageMagick |
| **Scoop** | — (Scoop n'a **aucun** mécanisme d'auto-update) | VSCode, IntelliJ IDEA, Maven, Temurin 17/21/25, Node.js, Python, Bruno, DBeaver, Git, ffmpeg, yt-dlp, Ghostscript |
| **npm / PowerShellGet** | — | `@openai/codex`, `@angular/cli`, `posh-git` |

> ⚠️ **VSCode et IntelliJ via Scoop** : ce sont des installs *portables*. Leur
> auto-updater intégré est neutralisé — ils ne bougent que via `scoop update *`.
> C'est la différence majeure avec Fedora, où VSCode vient d'un repo dnf tiers et
> monte donc tout seul avec le reste du système.

> 💡 **`yt-dlp` mérite mieux que du trimestriel** : il casse dès que YouTube change
> son extracteur. En cas d'erreur de DL, réflexe : `scoop update yt-dlp`.

> 💡 **PowerShell 7** (`Microsoft.PowerShell`) est le cas limite : il peut
> remonter via Windows Update, mais seulement si l'option « Recevoir des mises à
> jour pour d'autres produits Microsoft » est activée. Sinon c'est `winget`.

> ⚠️ **`npm update -g` respecte la plage semver de l'install d'origine** et peut
> donc ne pas atteindre la dernière version. Sans conséquence pour `codex` et
> `@angular/cli`. Mais **si Claude Code s'avère installé via npm** malgré ce que
> dit cette note (à vérifier avec `claude doctor`, cf. Étape 2), la doc officielle
> déconseille explicitement cette commande pour lui : forcer avec
> `npm install -g @anthropic-ai/claude-code@latest`, jamais `npm update -g`.

Pour Antigravity 2.0 / Antigravity IDE, Marvin, Freedom, Mem.ai : attendre la
notif d'auto-MAJ de chaque app. **Claude Code** (natif) s'auto-update aussi.

### Firmware / BIOS

Pas d'équivalent `fwupdmgr` : la MAJ passe soit par **Windows Update** (beaucoup
d'OEM y publient leur firmware), soit par l'outil constructeur (MyASUS, Dell
Update…). Rien à scripter, mais voir l'avertissement BitLocker juste en dessous.

> ⚠️ Avant une MAJ firmware connue, si BitLocker TPM+PIN est actif :
> `Suspend-BitLocker -RebootCount 1` en PowerShell ADMIN (évite l'écran de récupération au reboot).

## Avant de quitter ce PC (migration future)

À lancer sur l'ancien PC pour identifier des softwares qu'on a oublié d'ajouter
au script :

```powershell
# PowerShell USER
winget export -o winget-current.json
scoop export > scoop-current.json
Get-InstalledModule | Select-Object Name, Version | Export-Csv pwsh-modules.csv

# Antigravity CLI (binaire 'agy', installé hors winget/scoop/npm)
if (Get-Command agy -ErrorAction SilentlyContinue) {
    agy --version > antigravity-cli-current.txt
}
```

Si des paquets sont présents sur la machine mais pas dans `setup.ps1` → décider :
à ajouter au script ou à abandonner. Commit la mise à jour de `setup.ps1` avant
de wipe.

---

## Changelog du script

- **2026-12-04** — Dictée vocale vers devbox (`voice-relay`) :
  - **Nouveaux `voice-relay.cmd` / `voice-to-tmux.cmd` / `Invoke-VoiceRelay.ps1` /
    `Send-VoiceToTmux.ps1`** + section « Dictee vocale » dans `setup.ps1`
    (copie dans `%LOCALAPPDATA%\VoiceRelay\`, ajout au PATH utilisateur).
  - **Non testé sur Windows** au moment de l'écriture (écrit depuis Fedora) : premier
    essai sur le PC pro. Point à confirmer : Claude Code lance bien
    `voice-to-tmux.cmd` comme `$EDITOR` et attend sa fin.
  - **Mode tap + hook `UserPromptSubmit`** (`Send-VoiceToTmux.ps1 -Hook`) : Espace pour
    démarrer/arrêter, le prompt validé part vers tmux au lieu du modèle local.
    Version Linux testée ; version Windows non testée (shell qui lance le hook).

- **2026-11-24** — Applis au démarrage de session :
  - **Nouveau `launch-apps.ps1`** + section « Applis au demarrage » dans `setup.ps1` :
    copie dans `%LOCALAPPDATA%\StartupApps\` et raccourci dans `shell:startup`.
  - Résolution par nom (`.lnk` du menu Démarrer, sinon AUMID `Get-StartApps`) plutôt
    que par chemin.
  - `launch-apps.ps1` testé sur machine réelle (6 applis lancées) ; section de
    `setup.ps1` exécutée isolément, pas via un run complet.

- **2026-10-19** — Config Git nettoyée + `mvnw` depuis un sous-dossier :
  - **Retrait** de `color.status/diff/branch = auto` : défaut de git depuis 1.8.4
    (`color.ui = auto`), sans effet.
  - **Correction** : l'identité perso était décrite comme « noreply GitHub » alors que
    la valeur posée est `contact@guillaumedepuget.fr`. Commentaires, logs et note
    alignés ; comportement inchangé.
  - **Profil PowerShell** : `Invoke-MvnwWrapper` remonte les dossiers jusqu'à
    `mvnw.cmd` et le lance depuis son dossier (`Push-Location` / `Pop-Location` dans un
    `finally`) : Maven cherche le `pom.xml` dans le dossier courant. Le profil étant
    réécrit à chaque run, une machine déjà provisionnée le reçoit au prochain run.
  - Non testé sur machine réelle.

- **2026-10-02** — Bases de données à la demande (`-HardenDb`, `dbstart` / `dbstop`) :
  - **Nouveau switch opt-in `-HardenDb`** (PowerShell ADMIN, court-circuité **avant** le refus
    « pas d'admin », comme `-EnrollTpm`) : services MySQL / PostgreSQL / MongoDB en
    démarrage Manuel + bind localhost. Détection par chemin d'exécutable.
  - **Rappel en fin de run** (+ ligne en tête de la checklist) tant que des bases démarrent
    encore en Automatic.
  - **Profil PowerShell** : `dbstart` / `dbstop` (auto-élévation UAC hors shell admin).
  - Non testé sur machine réelle.

- **2026-09-08** — Maintenance : `scoop cleanup`, alias JDK, et corrections Claude Code.
  - **`scoop cleanup *` ajouté au bloc trimestriel.** `scoop update` **conserve**
    les anciennes versions jusqu'au `cleanup` — ~3,6 Go/an rien qu'en JDK
    (300 Mo × 3 majeures × 4 trimestres). Aucun script à modifier : c'est une
    commande de maintenance, pas de provisioning.
  - **Étape « JDK dans l'IDE » ajoutée à la checklist.** Déclarer les JDK via
    `%USERPROFILE%\scoop\apps\temurin<major>-jdk\current`, jamais via un chemin
    de version. `current` est une **jonction de répertoire** que Scoop repointe
    automatiquement à chaque update (c'est sa raison d'être documentée). Un chemin
    figé survit aux `scoop update` mais casse au premier `scoop cleanup` — d'où
    l'ordre : documenter l'alias **en même temps** qu'on introduit le cleanup.
    C'est le pendant Windows du problème rencontré sur Fedora le même jour, où
    IntelliJ pointait sur un `.sdkman/candidates/java/25.0.3-tem` supprimé.
  - **`setup.ps1` inchangé** : contrairement à `setup.sh` (qui a dû recevoir
    `configure_jdk_aliases()`), Scoop fournit déjà l'alias stable nativement.
    De même, les paquets `temurin{17,21,25}-jdk` étant distincts et verrouillés
    sur leur majeure, `scoop update *` ne peut pas sauter de 25 à 26 — la garantie
    codée à la main dans `update-java.sh` côté Fedora est ici gratuite.
  - **`scoop reset temurin<major>-jdk`** documenté comme équivalent Windows de
    `sdk default` pour choisir la majeure exposée par le PATH.
  - **Claude Code** : le motif « natif = pas de dépendance Node » était faux — le
    paquet npm installe le **même binaire natif**, Node ne sert qu'à l'install et
    aux MAJ. Corrigé dans la note et dans les commentaires de `bootstrap.ps1`.
    Documenté aussi le **skip silencieux de `bootstrap.ps1:79`** : si un `claude`
    est déjà dans le PATH, le bootstrap affiche un succès et saute l'install
    native, quel que soit le canal d'origine → vérifier avec `claude doctor`.
    `winget install Anthropic.ClaudeCode` existe mais reste écarté : les installs
    WinGet ne s'auto-updatent pas.
  - **Section Maintenance enrichie** : tableau distinguant, par source, ce qui a un
    updater intégré (Chrome, Thunderbird, Docker, Steam, Dropbox, Stremio) de ce
    qui dépend réellement de la commande. Rappel que VSCode et IntelliJ installés
    via Scoop sont des installs *portables* dont l'updater intégré ne prend pas le
    relais. Le rythme mensuel reste justifié ici, contrairement à Fedora.

- **2026-06-20** — Création de `~/.gitignore_global` :
  - **Nouveau** : section ajoutée juste après la config Git (hors du `if (Get-Command
    git)`, c'est un simple fichier texte). Crée le fichier pointé par
    `core.excludesfile`, jusqu'ici jamais posé → l'option pointait dans le vide.
    Contenu : OS, IDE (`.idea/`, `*.iml`, `.vscode/`…), Java/Maven, Node/Angular,
    `.env`/secrets (exceptions `!*.env.example/.exemple/.template`), logs.
  - **Stratégie « créer si absent »** (pas d'écrasement) → préserve d'éventuels ajouts
    manuels ; conséquence : une évolution du contenu de base ne se propage pas sur une
    machine déjà provisionnée. Chemin via `Join-Path $HOME`.
  - **UTF-8 SANS BOM impératif** : écriture via `[System.IO.File]::WriteAllText` +
    `UTF8Encoding($false)` (pas `Out-File -Encoding utf8`, qui pose un BOM sous PS5 →
    BOM collé à la 1re règle, ignorée par git). Le contenu a des accents.
  - **Volontairement EXCLU** : `*.properties` (Spring) et `env*` (`environment.ts` /
    Angular) — trop larges en global. Contenu **dupliqué à l'identique** dans
    `setup.sh` (Linux ; dossiers OS autonomes).

- **2026-06-19** — Généralisation « tout nouveau PC » + BitLocker + bootstrap :
  - **Généralisation (rien en dur)** : retrait d'entrées `safe.directory` et d'un
    alias git spécifiques à des projets pro. La config Git est désormais 100 % portable.
  - **BitLocker TPM+PIN (opt-in)** : `.\setup.ps1 -EnrollTpm` (switch `$EnrollTpm`,
    court-circuit ADMIN placé avant le check « pas d'admin »). Policy FVE
    (`UseAdvancedStartup=1`, `UseTPMPIN=2`), gestion disque clair vs Device
    Encryption (ajout TpmPin + retrait Tpm-seul), clé de récupération affichée.
  - **Bootstrap + Claude Code** : nouveau `bootstrap.ps1` (winget git + clone HTTPS
    dans `~\code` + Claude Code **natif** + `Update-PathFromRegistry`).
    `@anthropic-ai/claude-code` retiré de `$NpmGlobals` (source unique = natif) +
    cleanup du npm orphelin.
  - **Self-logging** : `Start-Transcript -Force` vers
    `%LOCALAPPDATA%\workstation-setup\last-run.log` ; tous les `exit` passent par
    `Exit-Setup` (ferme le transcript + ligne `EXIT=`). C'est ce que Claude Code lit.
