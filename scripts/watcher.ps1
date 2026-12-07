# watcher.ps1
# Intercepts the process that Windows starts to handle the claude:// login link
# and delivers that link to the account 2 instance. Runs for 10 minutes.
# REQUIREMENT: Claude for account 1 must be CLOSED (this script kills account 1 processes).
#
# Unofficial community script. Not affiliated with or endorsed by Anthropic.

# --- Configuration (must match Launch-Claude.ps1) ---
$ProfileName = "Claude-Account2"
# ----------------------------------------------------

$log = Join-Path $PSScriptRoot "watcher.log"
"start $(Get-Date -Format o)" | Out-File $log -Encoding utf8
$app = (Get-AppxPackage -Name Claude).InstallLocation
$prof = Join-Path $env:APPDATA $ProfileName
$pattern = [regex]::Escape($ProfileName)

# "Snapshot" of the processes that already exist: they are ignored.
$seen = @{}
Get-CimInstance Win32_Process -Filter "Name='claude.exe'" | ForEach-Object { $seen[$_.ProcessId] = 1 }

$end = (Get-Date).AddMinutes(10)      # watch window: 10 minutes
while ((Get-Date) -lt $end) {
  $procs = Get-CimInstance Win32_Process -Filter "Name='claude.exe'"
  foreach ($p in $procs) {
    if ($seen.ContainsKey($p.ProcessId)) { continue }
    $seen[$p.ProcessId] = 1
    $cl = [string]$p.CommandLine
    # Ignore account 2, Electron child processes (--type=) and the claude.exe of Claude Code.
    if ($cl -match $pattern -or $cl -match '--type=' -or $p.ExecutablePath -like '*\.local\bin\*') { continue }

    # This is an account 1 process that Windows started to receive the link: kill it.
    Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue

    # Log a SHORTENED link (hides everything after the path: codes, parameters).
    $red = ($cl -replace '(claude://[^\s"?#]*)[^\s"]*', '$1<hidden>')
    "new account1 process $(Get-Date -Format o): $red" | Out-File $log -Append -Encoding utf8

    $url = ([regex]::Match($cl, 'claude://[^\s"]+')).Value
    if ($url) {
      # Make sure no main account 1 process is left.
      Get-CimInstance Win32_Process -Filter "Name='claude.exe'" | Where-Object { $_.CommandLine -notmatch $pattern -and $_.ExecutablePath -notlike '*\.local\bin\*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
      # Deliver the link to account 2. The "--" is REQUIRED: it separates the link from the Electron flags.
      Start-Process (Join-Path $app "app\Claude.exe") -ArgumentList "--user-data-dir=`"$prof`"", "--", "`"$url`""
      "link delivered to account 2 $(Get-Date -Format o)" | Out-File $log -Append -Encoding utf8
      # DO NOT stop here: Windows may start another process right after.
    }
  }
  Start-Sleep -Milliseconds 100
}
"end $(Get-Date -Format o)" | Out-File $log -Append -Encoding utf8
