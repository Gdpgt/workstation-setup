<#
.SYNOPSIS
    Pousse un prompt de voice-relay dans la fenetre tmux $env:VOICE_TARGET.
.DESCRIPTION
    Deux usages :
      -Path <fichier>  "editeur" Ctrl+G (via voice-to-tmux.cmd) : envoie puis vide
                       le fichier -> le prompt local est vide.
      -Hook            hook UserPromptSubmit (JSON sur stdin) : envoie puis bloque
                       le prompt (exit 2), il ne part pas au modele local.
    Le texte part par stdin (tmux load-buffer -), jamais en argument : pas de souci
    de quoting. Il est reecrit en UTF-8 sans BOM dans un fichier temp passe en
    octets bruts a ssh, car le pipe natif de PowerShell 5.1 re-encode en ASCII.
    Echec (pas de cible, ssh KO) -> texte copie dans le presse-papier.
#>
param(
    [Parameter(Mandatory, ParameterSetName = 'Editor')][string]$Path,
    [Parameter(Mandatory, ParameterSetName = 'Hook')][switch]$Hook
)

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

# Retourne $false si le texte n'a pu aller ni dans tmux ni dans le presse-papier.
function Send-OrCopy([string]$Text) {
    $Text = ($Text -replace "`r`n", "`n").TrimEnd("`r", "`n")
    $hostName = if ($env:VOICE_HOST) { $env:VOICE_HOST } else { 'devbox' }
    if (Send-ToTmux $Text $env:VOICE_TARGET $hostName) {
        [Console]::Error.WriteLine("Envoye -> $env:VOICE_TARGET")
        return $true
    }
    try {
        Set-Clipboard -Value $Text
        [Console]::Error.WriteLine('Envoi tmux impossible : texte copie dans le presse-papier.')
        return $true
    } catch {
        [Console]::Error.WriteLine("Envoi tmux et presse-papier impossibles : $_")
        return $false
    }
}

if ($Hook) {
    # stdin lu en UTF-8 explicite : l'encodage console (page OEM) casserait les accents.
    $reader = New-Object IO.StreamReader([Console]::OpenStandardInput(), (New-Object Text.UTF8Encoding $false))
    $prompt = ($reader.ReadToEnd() | ConvertFrom-Json).prompt
    # Prompt vide ou commande (/exit, /voice...) : laisse passer.
    if (-not $prompt -or -not $prompt.Trim() -or $prompt.StartsWith('/')) { exit 0 }
    # Echec total : on laisse passer plutot que de perdre la dictee.
    if (Send-OrCopy $prompt) { exit 2 } else { exit 0 }
}

$text = [IO.File]::ReadAllText($Path)
if (-not $text.Trim()) { exit 0 }
if (-not (Send-OrCopy $text)) { exit 1 }
[IO.File]::WriteAllText($Path, '')
