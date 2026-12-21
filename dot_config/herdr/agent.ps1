# Win+A (4_terminal_hotkeys_wezterm.ahk): the Windows port of the omarchy-agent override
# (dot_local/lib/omarchy-overrides/executable_omarchy-agent). Starts Claude Code in a new,
# focused tab of the herdr "agent" workspace (created when missing), in the dotfiles repo.
# Without a herdr window, WezTerm with herdr is opened first (starting the server if needed).
# If herdr fails, Claude Code opens in its own WezTerm window instead.

$cwd = Join-Path $HOME '.dotfiles'
if (-not (Test-Path $cwd)) { $cwd = $HOME }

function Start-Fallback {
    Start-Process wezterm-gui.exe -ArgumentList 'start', '--cwd', "`"$cwd`"", '--', 'claude'
    exit
}

# A herdr window runs a bare `herdr` client; the server and CLI calls carry arguments.
# Returns the WezTerm process hosting the client, or $null.
function Get-ClientWezterm {
    $procs = Get-CimInstance Win32_Process
    $client = $procs | Where-Object { $_.Name -eq 'herdr.exe' -and $_.CommandLine -match 'herdr(\.exe)?"?\s*$' } | Select-Object -First 1
    for ($p = $client; $p; $p = $procs | Where-Object ProcessId -eq $p.ParentProcessId) {
        if ($p.Name -eq 'wezterm-gui.exe') { return $p }
    }
    return $null
}

function Wait-For([scriptblock]$Condition) {
    for ($i = 0; $i -lt 50; $i++) {
        if (& $Condition) { return $true }
        Start-Sleep -Milliseconds 200
    }
    return $false
}

$serverUp = { herdr workspace list 2>$null | Out-Null; $LASTEXITCODE -eq 0 }

$wezterm = Get-ClientWezterm
if (-not $wezterm) {
    Start-Process wezterm-gui.exe -ArgumentList 'start', '--', 'herdr'
    if (-not ((Wait-For $serverUp) -and (Wait-For { Get-ClientWezterm }))) { Start-Fallback }
    $wezterm = Get-ClientWezterm
}

# Reuse the agent workspace with a new tab when there is one; otherwise create it.
$workspaces = (herdr workspace list 2>$null | ConvertFrom-Json).result.workspaces
$workspaceId = ($workspaces | Where-Object label -eq 'agent' | Select-Object -First 1).workspace_id
if ($workspaceId) {
    $created = herdr tab create --workspace $workspaceId --cwd $cwd --focus 2>$null
    if ($LASTEXITCODE -ne 0) { Start-Fallback }
    herdr workspace focus $workspaceId 2>$null | Out-Null
}
else {
    $created = herdr workspace create --label agent --cwd $cwd --focus 2>$null
    if ($LASTEXITCODE -ne 0) { Start-Fallback }
}

$pane = ($created | ConvertFrom-Json).result.root_pane.pane_id
if (-not $pane) { Start-Fallback }
herdr pane run $pane claude 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { Start-Fallback }

if ($wezterm) {
    (New-Object -ComObject WScript.Shell).AppActivate([int]$wezterm.ProcessId) | Out-Null
}
