#requires -Version 7.2
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('AppleCDN-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path (Join-Path $scratch 'rule_provider')
$fixture = Join-Path $scratch 'config.yaml'
$inputFile = Join-Path $scratch 'rule_provider/apple-cdn.txt'
$originalProvider = [IO.File]::ReadAllText((Join-Path $root 'apple-cdn.txt'))
$sample = @'
hosts:
  keep.example: 192.0.2.1
dns:
  enable: true
  nameserver-policy:
    '+.example': 192.0.2.2
rule-providers:
  keep:
    type: inline
    behavior: domain
    payload: [example.org]
'@
function Assert-Rejected([scriptblock]$Action) {
    try { $null = & $Action } catch { return }
    throw 'Invalid input was accepted'
}
try {
    foreach ($eol in @([string][char]10, "$([char]13)$([char]10)")) {
        $initial = ($sample -replace '\r?\n',$eol) + $eol
        [IO.File]::WriteAllText($fixture,$initial)
        [IO.File]::WriteAllText($inputFile,$originalProvider)
        . (Join-Path $root 'Sync-AppleCDN.ps1') -HomeDir $scratch -Mode Preview
        if ($next -ceq $initial -or $next -notmatch 'keep.example' -or !$map.Contains('aod.itunes.apple.com')) {
            throw 'Missing entries'
        }
        if ([IO.File]::ReadAllText($fixture) -cne $initial) { throw 'Preview changed the file' }
        $once = $next
        [IO.File]::WriteAllText($fixture,$once)
        & (Join-Path $root 'Sync-AppleCDN.ps1') -HomeDir $scratch -Mode Sync
        $Mode = 'Remove'
        $clean = Edit-Section $once 'hosts' '' ''
        $clean = Edit-Section $clean 'nameserver-policy' '  ' ''
        $clean = Edit-Section $clean 'rule-providers' '' ''
        if ($clean -cne $initial) { throw 'Remove changed unrelated config' }
        Assert-Rejected { Edit-Section ($once.Replace('# END AppleCDN hosts','# broken')) 'hosts' '' '' }
        $Mode = 'Preview'
        Assert-Rejected { Edit-Section ($initial.Replace('keep.example','aod.itunes.apple.com')) 'hosts' '' $hostLines }
    }
    foreach ($bad in @(
        $originalProvider.Replace('aod.itunes.apple.com.w.alikunlun.com','other.example')
        $originalProvider.Replace('aod.itunes.apple.com','accounts.apple.com')
        $originalProvider.Replace('aod.itunes.apple.com.w.alikunlun.com','*.alikunlun.com')
        ($originalProvider + [char]10 + '# alias')
        ($originalProvider + [char]10 + 'aod.itunes.apple.com')
        ($originalProvider + [char]10 + 'rules: [MATCH,DIRECT]')
    )) {
        [IO.File]::WriteAllText($inputFile,$bad)
        Assert-Rejected { Read-AppleMap $inputFile }
    }
    Write-Output 'Provider, merge and rejection tests passed.'
} finally {
    Remove-Item -LiteralPath $fixture,$inputFile -ErrorAction SilentlyContinue
    [IO.Directory]::Delete((Join-Path $scratch 'rule_provider'))
    [IO.Directory]::Delete($scratch)
}
