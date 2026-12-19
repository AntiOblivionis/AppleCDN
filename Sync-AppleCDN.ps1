#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$HomeDir,
    [ValidateSet('Preview','Install','Sync','Remove')][string]$Mode = 'Preview',
    [ValidateRange(1,65535)][int]$ControllerPort = 9090,
    [switch]$Reload
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$dir = (Resolve-Path -LiteralPath $HomeDir).Path
$config = Join-Path $dir 'config.yaml'
$cache = Join-Path $dir 'rule_provider/apple-cdn.txt'
$exe = Join-Path $dir 'mihomo.exe'
$base = "http://127.0.0.1:$ControllerPort"
$encoding = [Text.UTF8Encoding]::new($false,$true)
$begin = '# BEGIN AppleCDN'
$end = '# END AppleCDN'

function Read-AppleMap([string]$Path) {
    if ((Get-Item -LiteralPath $Path).Length -gt 32768) { throw 'Oversized AppleCDN file' }
    $lines = [IO.File]::ReadAllLines($Path,$encoding)
    if ($lines[0] -cne '# AppleCDN v1') { throw 'Unsupported provider format' }
    $map = [ordered]@{}
    $nextAlias = $false
    $target = ''
    $count = 0
    $itunes = '^(aod|iosapps|osxapps|audio|audio-ssl|mvod|streamingaudio|hls|hls-amt)\.itunes\.apple\.com$'
    $other = '^(swcdn|appldnld|download\.developer|devimages-cdn|audiocontentdownload|sylvan)\.apple\.com$'
    $images = '^is[1-5]-ssl\.mzstatic\.com$'
    foreach ($line in $lines) {
        if ($line -ceq '# alias') {
            if ($nextAlias -or ($target -and !$count)) { throw 'Empty alias group' }
            $nextAlias = $true
            $count = 0
            continue
        }
        if ($line -eq '' -or $line.StartsWith('#')) { continue }
        if ($line -cnotmatch '^[a-z0-9.-]{1,150}$') { throw 'Invalid domain entry' }
        if ($nextAlias) {
            $target = $line
            $nextAlias = $false
            continue
        }
        $source = $line
        if (!$target -or $map.Contains($source)) { throw 'Missing alias or duplicate domain' }
        if ($source -cnotmatch $itunes -and $source -cnotmatch $other -and
            $source -cnotmatch $images -and $source -cnotmatch '^updates(-http)?\.cdn-apple\.com$') {
            throw 'Unapproved Apple hostname'
        }
        $stem = if ($source -cmatch $images) { 'is1-ssl.mzstatic.com' } else { $source }
        $allowed = @("$stem.w.alikunlun.com","$stem.m.alikunlun.net","$stem.w.kunlunca.com")
        if ($target -cnotin $allowed) { throw 'Unapproved CDN target' }
        $map[$source] = $target
        $count++
    }
    if (!$count -or $nextAlias -or !$map.Count) { throw 'Incomplete AppleCDN file' }
    return $map
}

function Edit-Section([string]$Text,[string]$Key,[string]$Indent,[string]$Payload) {
    $header = $Indent + $Key + ':'
    $headers = [regex]::Matches($Text,'(?m)^'+[regex]::Escape($header)+'[ \t]*(?:#[^\r\n]*)?\r?$')
    if ($headers.Count -ne 1) { throw "Expected one block header for $Key" }
    $pos = $headers[0].Index + $headers[0].Value.TrimEnd([char]13).Length
    $prefix = $Indent + '  '
    $opener = $prefix + $begin + ' ' + $Key
    $closer = $prefix + $end + ' ' + $Key
    $start = $Text.IndexOf($opener,[StringComparison]::Ordinal)
    $stop = $Text.IndexOf($closer,[StringComparison]::Ordinal)
    $found = $start -ge 0
    if ($found -or $stop -ge 0) {
        if (!$found -or $start -ne ($pos+$nl.Length) -or $stop -le $start -or
            $Text.LastIndexOf($opener,[StringComparison]::Ordinal) -ne $start -or
            $Text.LastIndexOf($closer,[StringComparison]::Ordinal) -ne $stop) {
            throw "Moved or damaged AppleCDN markers in $Key"
        }
        $finish = $stop+$closer.Length
        $inner = $Text.Substring($start,$finish-$start)
        if ($inner -match ('(?m)^(?!'+[regex]::Escape($prefix)+')') -or
            !([regex]::IsMatch($Text.Substring($finish),'^\r?\n'))) { throw "Unsafe managed block in $Key" }
        $Text = $Text.Remove($pos,$finish-$pos)
    } elseif ($Mode -notin @('Install','Preview')) {
        throw "Missing managed block in $Key"
    }
    if ($Mode -eq 'Remove') { return $Text }
    if ($Key -eq 'hosts') {
        foreach ($name in $map.Keys) {
            if ($Text -match ('(?m)^[ \t]*[''"]?'+[regex]::Escape($name)+'[''"]?\s*:')) {
                throw "Existing manual entry for $name"
            }
        }
    } elseif ($Text -match ('(?m)^'+[regex]::Escape($prefix)+'[''"]?(rule-set:)?apple_cdn_ali[''"]?\s*:')) {
        throw "Provider name conflict in $Key"
    }
    return $Text.Insert($pos,($nl+$opener+$nl+$Payload+$nl+$closer))
}

function Invoke-LocalReload {
    $headers = @{}
    if ($env:MIHOMO_SECRET) { $headers.Authorization = "Bearer $env:MIHOMO_SECRET" }
    $body = @{path=$config} | ConvertTo-Json -Compress
    $null = Invoke-WebRequest -Uri "$base/configs?force=false" -Method Put -Body $body -ContentType 'application/json' -Headers $headers -NoProxy -MaximumRedirection 0 -TimeoutSec 40
}

$raw = [IO.File]::ReadAllBytes($config)
$original = $encoding.GetString($raw)
$nl = [regex]::Match($original, '\r?\n').Value
$next = $original
if ($Mode -ne 'Remove') {
    $map = Read-AppleMap $cache
    $hostLines = ($map.Keys | ForEach-Object { "  $($_): $($map[$_])" }) -join $nl
    $policy = @('    "rule-set:apple_cdn_ali":','      - https://dns.alidns.com/dns-query') -join $nl
    $provider = @(
        '  apple_cdn_ali:'
        '    type: http'
        '    behavior: domain'
        '    format: text'
        '    interval: 43200'
        '    path: ./rule_provider/apple-cdn.txt'
        '    url: https://raw.githubusercontent.com/AntiOblivionis/AppleCDN/main/apple-cdn.txt'
    ) -join $nl
} else { $hostLines = $policy = $provider = '' }
$next = Edit-Section $next 'hosts' '' $hostLines
$next = Edit-Section $next 'nameserver-policy' '  ' $policy
$next = Edit-Section $next 'rule-providers' '' $provider
if ($next -ceq $original) { Write-Output 'AppleCDN unchanged'; return }
if ($Mode -eq 'Preview') { Write-Output "Would install $($map.Count) aliases and one rule provider"; return }
$nonce = [Guid]::NewGuid().ToString('N')
$temp = Join-Path $dir "applecdn-$nonce.tmp"
$backup = Join-Path $dir "config.pre-applecdn-$nonce.bak"
try {
    [IO.File]::WriteAllText($temp,$next,$encoding)
    & $exe -t -d $dir -f $temp *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Mihomo rejected the candidate config' }
    if ($encoding.GetString([IO.File]::ReadAllBytes($config)) -cne $original) {
        throw 'Config changed during validation'
    }
    [IO.File]::Replace($temp,$config,$backup)
    if (!$Reload) {
        Write-Output "AppleCDN $Mode staged for the next Mihomo start. Backup: $backup"
        return
    }
    try {
        Invoke-LocalReload
    } catch {
        if ($encoding.GetString([IO.File]::ReadAllBytes($config)) -ceq $next) {
            [IO.File]::Copy($backup,$temp,$false)
            [IO.File]::Replace($temp,$config,"$backup.rejected")
            try { Invoke-LocalReload } catch { Write-Warning 'Check the running controller manually' }
        }
        throw 'Reload failed. Check the running config and backup.'
    }
    Write-Output "AppleCDN $Mode succeeded. Backup: $backup"
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp }
}
