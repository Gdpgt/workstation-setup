<#
.SYNOPSIS
    Dictee /voice dans un Claude local, poussee dans une fenetre tmux de devbox.
.DESCRIPTION
    En VS Code Remote-SSH le terminal tourne sur devbox (pas de micro). Ce script
    liste les sessions puis les fenetres tmux distantes, et lance un Claude local
    dont l'"editeur" (Ctrl+G) est voice-to-tmux.cmd : le prompt dicte part dans la
    fenetre choisie, non valide.
    Fichier ASCII uniquement : Windows PowerShell 5.1 lit l'UTF-8 sans BOM en ANSI.
.EXAMPLE
    voice-relay
    voice-relay autre-hote
#>
param([string]$HostName = 'devbox')

$ErrorActionPreference = 'Stop'
# Sortie de ssh decodee en UTF-8 (sinon page OEM : noms de session accentues casses).
[Console]::OutputEncoding = New-Object Text.UTF8Encoding $false

function Invoke-Remote([string]$Command) {
    $out = & ssh -n -o BatchMode=yes -o ConnectTimeout=5 $HostName $Command
    if ($LASTEXITCODE -ne 0) { throw "ssh $HostName a echoue (code $LASTEXITCODE)" }
    @($out | Where-Object { $_ })
}

function ConvertTo-ShQuoted([string]$Value) {
    "'" + ($Value -replace "'", "'\''") + "'"
}

function Select-Item([string]$Prompt, [string[]]$Items) {
    for ($i = 0; $i -lt $Items.Count; $i++) {
        Write-Host ('{0}) {1}' -f ($i + 1), $Items[$i])
    }
    while ($true) {
        $n = 0
        $answer = Read-Host $Prompt
        if ([int]::TryParse($answer, [ref]$n) -and $n -ge 1 -and $n -le $Items.Count) {
            return $Items[$n - 1]
        }
    }
}

$sessions = Invoke-Remote "tmux list-sessions -F '#{session_name}'"
if (-not $sessions) { throw "Aucune session tmux sur $HostName" }
$session = Select-Item 'Session' $sessions

$windows = Invoke-Remote ("tmux list-windows -t $(ConvertTo-ShQuoted $session) " +
    "-F '#{window_index}  #{window_name}  (#{pane_current_command})'")
$window = Select-Item 'Fenetre' $windows

$env:VOICE_HOST   = $HostName
$env:VOICE_TARGET = '{0}:{1}' -f $session, ($window -split ' ')[0]
# Nom nu, resolu via le PATH : ni espace, ni argument, ni backslash a interpreter
# par le shell qui lance l'editeur.
$editor = 'voice-to-tmux.cmd'
$env:VISUAL = $editor
$env:EDITOR = $editor
Write-Host "Dictee -> $env:VOICE_HOST $env:VOICE_TARGET"

# Dossier de travail hors du profil visible : Claude n'y lit ni n'y ecrit rien d'utile.
$workDir = Join-Path $env:LOCALAPPDATA 'VoiceRelay\session'
New-Item -ItemType Directory -Path $workDir -Force | Out-Null
Set-Location $workDir

# Reglages propres a cette session (--settings) : mode tap, et hook qui envoie
# chaque prompt valide vers tmux au lieu du modele local. Ctrl+G reste dispo.
# Chemin en slashes : le hook peut etre lance par bash (Git Bash) ou cmd.
# Fichier plutot que JSON en argument : PS 5.1 casse les guillemets des args natifs.
$psExe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { 'pwsh' } else { 'powershell' }
$hookScript = (Join-Path $PSScriptRoot 'Send-VoiceToTmux.ps1') -replace '\\', '/'
$settings = @{
    voice = @{ enabled = $true; mode = 'tap' }
    hooks = @{ UserPromptSubmit = @(@{ hooks = @(@{
        type    = 'command'
        command = "$psExe -NoProfile -ExecutionPolicy Bypass -File `"$hookScript`" -Hook"
    }) }) }
}
$settingsFile = Join-Path $workDir 'settings.json'
[IO.File]::WriteAllText($settingsFile, ($settings | ConvertTo-Json -Depth 8),
    (New-Object Text.UTF8Encoding $false))
& claude --settings $settingsFile
