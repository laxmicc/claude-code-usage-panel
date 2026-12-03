# Claude Code Usage Panel - Windows installer
#
#   irm https://raw.githubusercontent.com/laxmicc/claude-code-usage-panel/main/install.ps1 | iex
#
# 1. Installs Git for Windows (provides bash) and jq via winget, if missing.
# 2. Downloads usage-panel.sh to %USERPROFILE%\.claude\statusline.sh.
# 3. Backs up settings.json to settings.json.bak, then sets "statusLine"
#    (every other setting is kept as-is).
#
# Works in Windows PowerShell 5.1 and PowerShell 7+. Safe to re-run.
# Wrapped in a script block so nothing leaks into your session when piped to iex.

& {
    $ErrorActionPreference = 'Stop'
    # Windows PowerShell 5.1 may default to TLS 1.0, which GitHub rejects.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $scriptUrl = 'https://raw.githubusercontent.com/laxmicc/claude-code-usage-panel/main/usage-panel.sh'
    $claudeDir = Join-Path $env:USERPROFILE '.claude'
    $settings  = Join-Path $claudeDir 'settings.json'
    $target    = Join-Path $claudeDir 'statusline.sh'

    New-Item -ItemType Directory -Force $claudeDir | Out-Null

    # Dependencies. A fresh install only lands on PATH in new terminals.
    $installed = $false
    foreach ($dep in @(@{ Cmd = 'git'; Id = 'Git.Git' }, @{ Cmd = 'jq'; Id = 'jqlang.jq' })) {
        if (Get-Command $dep.Cmd -ErrorAction SilentlyContinue) { continue }
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
            throw "'$($dep.Cmd)' is missing and winget is unavailable. Install $($dep.Id) manually, then re-run."
        }
        Write-Host "Installing $($dep.Id)..."
        winget install -e --id $dep.Id --accept-source-agreements --accept-package-agreements
        $installed = $true
    }

    Write-Host "Downloading usage-panel.sh -> $target"
    Invoke-WebRequest -UseBasicParsing $scriptUrl -OutFile $target

    if (Test-Path $settings) {
        Copy-Item $settings "$settings.bak" -Force
        Write-Host "Backed up settings.json -> settings.json.bak"
        $raw = Get-Content $settings -Raw -Encoding UTF8
        $cfg = if ([string]::IsNullOrWhiteSpace($raw)) { [pscustomobject]@{} } else { $raw | ConvertFrom-Json }
    } else {
        $cfg = [pscustomobject]@{}
    }

    # Forward slashes: the command runs under bash.
    $command = 'bash ' + ($target -replace '\\', '/')
    $cfg | Add-Member -Force -NotePropertyName statusLine -NotePropertyValue ([pscustomobject]@{ type = 'command'; command = $command })

    # Windows PowerShell 5.1 can serialize arrays as {"value":[...],"Count":n}
    # unless the System.Array type data is removed first.
    if ($PSVersionTable.PSVersion.Major -lt 6) { try { Remove-TypeData System.Array } catch {} }

    # Write UTF-8 without BOM.
    [IO.File]::WriteAllText($settings, ($cfg | ConvertTo-Json -Depth 32))

    Write-Host ''
    Write-Host "Status line installed: $command" -ForegroundColor Green
    if ($installed) { Write-Host 'Open a NEW terminal so git/jq are on PATH, then start Claude Code.' -ForegroundColor Yellow }
    else { Write-Host 'Restart Claude Code to see it.' -ForegroundColor Green }
}
