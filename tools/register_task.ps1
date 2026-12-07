# 이 PC에 'trend-radar 매시간' 작업(tools/tick.py)을 등록한다(이미 있으면 덮어쓴다).
# 08:30 실행에서 X 수집(private/x_collect.py, 있을 때) 뒤 아침 브리핑(tools/briefing_api.py, Claude API)을 이 PC 에서 만들어
# 올리고(실패하면 보관함 Orca 브리핑, 그것도 없으면 Actions '아침 브리핑'으로 받침), 올라왔으면 보관함에 사본을 남긴다.
# 묵은 수집을 받치고 기술 설명을 만든다. 바뀐 게 없으면 아무것도 올리지 않는다.
# 지우기: Unregister-ScheduledTask -TaskName 'trend-radar 매시간' -Confirm:$false

$python = (Get-Command python -ErrorAction Stop).Source
if ($python -like '*WindowsApps*') {
    $python = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python313\python.exe'
}
$script = Join-Path $PSScriptRoot 'tick.py'
$log = Join-Path $env:LOCALAPPDATA 'trend-radar\publish.log'
New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null

# cmd로 돌려 파이썬의 UTF-8 출력을 그대로 기록한다(PowerShell 5로 넘기면 한글이 깨진다)
$action = New-ScheduledTaskAction -Execute 'cmd.exe' `
    -Argument "/c `"`"$python`" -X utf8 `"$script`" >> `"$log`" 2>&1`""
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).Date.AddHours(9).AddMinutes(30) `
    -RepetitionInterval (New-TimeSpan -Hours 1)
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 55) `
    -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName 'trend-radar 매시간' -Action $action -Trigger $trigger `
    -Settings $settings -Description '브리핑 받치기·보관함 사본, 묵은 수집 받치기, 기술 설명 만들기(tools/tick.py)' -Force | Out-Null
Write-Output "등록함: 매시간(09:30 시작), 기록 $log"
