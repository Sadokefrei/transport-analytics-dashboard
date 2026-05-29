# Install a Windows Scheduled Task that runs the report every hour.

$TaskName = "TransportReportHourly"
$ScriptPath = Join-Path $PSScriptRoot "run_report_once.ps1"
$PowerShellPath = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
$TaskDescription = "Generates the transport dashboard report every hour."

if (-not (Test-Path -LiteralPath $ScriptPath)) {
  throw "Cannot find script: $ScriptPath"
}

if (Get-Command Register-ScheduledTask -ErrorAction SilentlyContinue) {
  $Action = New-ScheduledTaskAction `
    -Execute $PowerShellPath `
    -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`""

  # Start at the next full hour, then repeat forever every hour.
  $NextHour = (Get-Date).AddHours(1)
  $NextHour = Get-Date -Year $NextHour.Year -Month $NextHour.Month -Day $NextHour.Day -Hour $NextHour.Hour -Minute 0 -Second 0

  $Trigger = New-ScheduledTaskTrigger `
    -Once `
    -At $NextHour `
    -RepetitionInterval (New-TimeSpan -Hours 1) `
    -RepetitionDuration ([TimeSpan]::MaxValue)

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
    '/SC', 'HOURLY'
    '/MO', '1'
    '/TR', "`"$PowerShellPath`" -NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`""
    '/ST', ((Get-Date).AddMinutes(1).ToString('HH:mm'))
  )

  & schtasks.exe @Args | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "schtasks.exe failed with exit code $LASTEXITCODE"
  }
}

Write-Host "Scheduled task installed: $TaskName"
Write-Host "It will run every 1 hour and execute: $ScriptPath"
