# Install a Windows Scheduled Task that starts the local API/dashboard server at user logon.

$TaskName = 'TransportDashboardApi'
$ScriptPath = Join-Path $PSScriptRoot 'serve_transport_dashboard.ps1'
$PowerShellPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$TaskDescription = 'Starts the local transport dashboard API at user logon.'

if (-not (Test-Path -LiteralPath $ScriptPath)) {
  throw "Cannot find script: $ScriptPath"
}

if (Get-Command Register-ScheduledTask -ErrorAction SilentlyContinue) {
  $Action = New-ScheduledTaskAction `
    -Execute $PowerShellPath `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$ScriptPath`""

  $Trigger = New-ScheduledTaskTrigger -AtLogOn

  $Settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -MultipleInstances IgnoreNew

  $Principal = New-ScheduledTaskPrincipal `
    -UserId $env:USERNAME `
    -LogonType Interactive `
    -RunLevel LeastPrivilege

  Register-ScheduledTask `
    -TaskName $TaskName `
    -Action $Action `
    -Trigger $Trigger `
    -Settings $Settings `
    -Principal $Principal `
    -Description $TaskDescription `
    -Force | Out-Null
}
else {
  $Args = @(
    '/Create'
    '/F'
    '/TN', $TaskName
    '/SC', 'ONLOGON'
    '/RL', 'LIMITED'
    '/TR', "`"$PowerShellPath`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$ScriptPath`""
  )

  & schtasks.exe @Args | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "schtasks.exe failed with exit code $LASTEXITCODE"
  }
}

Write-Host "Auto-start task installed: $TaskName"
Write-Host "It will start the API server at user logon and run: $ScriptPath"
