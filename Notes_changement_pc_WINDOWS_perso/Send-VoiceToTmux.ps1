<#
.SYNOPSIS
    "Editeur" Ctrl+G de voice-relay (via voice-to-tmux.cmd) : pousse le prompt dans la fenetre tmux cible.
.DESCRIPTION
    Recoit le chemin du fichier temporaire du prompt. Le texte part par stdin
    (tmux load-buffer -), jamais en argument : pas de souci de quoting. Le fichier
    temp est reecrit en UTF-8 sans BOM et passe en octets bruts a ssh, car le pipe
    natif de PowerShell 5.1 re-encode en ASCII (accents perdus).
    Echec (pas de cible, ssh KO) -> texte copie dans le presse-papier.
    Le fichier est vide a la fin -> le prompt local est vide.
#>
param([Parameter(Mandatory)][string]$Path)

$text = [IO.File]::ReadAllText($Path)
if (-not $text.Trim()) { exit 0 }
$text = ($text -replace "`r`n", "`n").TrimEnd("`r", "`n")

function Send-ToTmux([string]$Text, [string]$Target, [string]$HostName) {
    if (-not $Target -or $Target.Contains('"')) { return $false }
    $tmp = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($tmp, $Text, (New-Object Text.UTF8Encoding $false))
        $quoted = "'" + ($Target -replace "'", "'\''") + "'"
        $remote = "tmux load-buffer -b voice - && tmux paste-buffer -p -d -b voice -t $quoted"
        $p = Start-Process ssh -NoNewWindow -Wait -PassThru -RedirectStandardInput $tmp `
            -ArgumentList "-o BatchMode=yes -o ConnectTimeout=5 $HostName `"$remote`""
        $p.WaitForExit()
        return ($p.ExitCode -eq 0)
    } catch {
        return $false
    } finally {
        Remove-Item $tmp -ErrorAction SilentlyContinue
    }
}

$hostName = if ($env:VOICE_HOST) { $env:VOICE_HOST } else { 'devbox' }
if (-not (Send-ToTmux $text $env:VOICE_TARGET $hostName)) {
    try {
        Set-Clipboard -Value $text
    } catch {
        Write-Warning "Envoi tmux et presse-papier impossibles : prompt conserve. $_"
        exit 1
    }
    Write-Warning 'Envoi tmux impossible : texte copie dans le presse-papier.'
}
[IO.File]::WriteAllText($Path, '')
