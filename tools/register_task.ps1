# 이 PC에 '매시간 브리핑 올리기' 작업을 등록한다(이미 있으면 덮어쓴다).
# 아침 9시 브리핑이 늦게 끝나도 다음 정각에 올라가고, 바뀐 게 없으면 아무것도 올리지 않는다.
# 지우기: Unregister-ScheduledTask -TaskName 'trend-radar 브리핑 올리기' -Confirm:$false

$python = (Get-Command python -ErrorAction Stop).Source
if ($python -like '*WindowsApps*') {
    $python = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python313\python.exe'
}
$script = Join-Path $PSScriptRoot 'publish_briefing.py'
$log = Join-Path $env:LOCALAPPDATA 'trend-radar\publish.log'
New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null

# cmd로 돌려 파이썬의 UTF-8 출력을 그대로 기록한다(PowerShell 5로 넘기면 한글이 깨진다)
$action = New-ScheduledTaskAction -Execute 'cmd.exe' `
    -Argument "/c `"`"$python`" -X utf8 `"$script`" >> `"$log`" 2>&1`""
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).Date.AddHours(9).AddMinutes(30) `
    -RepetitionInterval (New-TimeSpan -Hours 1)
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 5) `
    -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName 'trend-radar 브리핑 올리기' -Action $action -Trigger $trigger `
    -Settings $settings -Description 'D:\orca\vault\_work\briefing 최신 브리핑을 GitHub Pages에 올린다' -Force | Out-Null
Write-Output "등록함: 매시간(09:30 시작), 기록 $log"
