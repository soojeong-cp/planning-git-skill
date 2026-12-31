# planning-git 스킬 설치(윈도우). 다시 실행하면 새 버전으로 바뀐다.
#   powershell -ExecutionPolicy Bypass -File install.ps1             스킬만
#   powershell -ExecutionPolicy Bypass -File install.ps1 -AutoPull   스킬 + 매일 8시·로그인할 때 planning 자동 받기
param([switch]$AutoPull)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$Here = $PSScriptRoot
$Planning = Join-Path $HOME 'Project\planning'

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
  Write-Host 'git 이 없습니다. 먼저 실행: winget install --id Git.Git -e'
  exit 1
}

# 이름만 있고 실행하면 스토어가 열리는 가짜 python 이 있어 실제로 돌려 본다
function Test-Python($cmd, $pre) {
  if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { return $false }
  $old = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $out = & $cmd @pre '-c' 'import sys; print(sys.version_info >= (3, 8))' 2>$null
    return ($LASTEXITCODE -eq 0 -and "$out".Trim() -eq 'True')
  } catch { return $false } finally { $ErrorActionPreference = $old }
}
$Python = $null
if (Test-Python 'py' @('-3')) { $Python = 'py -3' }
elseif (Test-Python 'python' @()) { $Python = 'python' }
elseif (Test-Python 'python3' @()) { $Python = 'python3' }
if (-not $Python) {
  Write-Host 'Python 이 없습니다. 아래를 실행한 뒤 PowerShell 을 새로 열고 다시 설치해 주세요.'
  Write-Host '  winget install --id Python.Python.3.13 -e'
  exit 1
}

$Backup = Join-Path $HOME ('.local\state\planning-git\backup\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
$Dest = Join-Path $HOME '.claude\skills\planning-git'
if (Test-Path -LiteralPath $Dest) {
  New-Item -ItemType Directory -Force -Path $Backup | Out-Null
  Copy-Item -LiteralPath $Dest -Destination $Backup -Recurse
  Remove-Item -LiteralPath $Dest -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $Dest | Out-Null
Copy-Item -Path (Join-Path $Here 'skill\*') -Destination $Dest -Recurse

# 이 PC 에서 되는 python 명령으로 바꿔 둔다 (UTF-8, BOM 없이)
$Skill = Join-Path $Dest 'SKILL.md'
$Utf8 = New-Object System.Text.UTF8Encoding($false)
$text = [IO.File]::ReadAllText($Skill, $Utf8).Replace('python3 "$HOME', $Python + ' "$HOME')
[IO.File]::WriteAllText($Skill, $text, $Utf8)
Write-Host "스킬 설치 완료: $Dest"

if ($AutoPull) {
  if (-not (Test-Path (Join-Path $Planning '.git'))) {
    Write-Host "$Planning 이 없어 자동 받기는 건너뜁니다."
    exit 1
  }
  $Name = 'planning-daily-pull'
  $BinDir = Join-Path $HOME '.local\bin'
  $Script = Join-Path $BinDir "$Name.ps1"
  New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
  Copy-Item -LiteralPath (Join-Path $Here "auto-pull\$Name.ps1") -Destination $Script -Force

  $Exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $ArgLine = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Script`""

  # 매일 8시. 그때 꺼져 있었으면 켜진 뒤에 실행한다
  $action = New-ScheduledTaskAction -Execute $Exe -Argument $ArgLine
  $trigger = New-ScheduledTaskTrigger -Daily -At '08:00'
  $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
  Register-ScheduledTask -TaskName $Name -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null

  # 로그인할 때. 작업 스케줄러의 로그인 조건은 관리자 권한이 필요해 시작프로그램 바로가기를 쓴다
  $link = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) "$Name.lnk"))
  $link.TargetPath = $Exe
  $link.Arguments = $ArgLine
  $link.WindowStyle = 7
  $link.Save()
  Write-Host '자동 받기 등록 완료: 매일 8시, 로그인할 때'
}
Write-Host 'Claude 를 새로 열고 "뭐 바뀌었어?" 라고 말해 보세요.'
