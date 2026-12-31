# planning 최신본을 하루 한 번 받는다. main 이고 깨끗할 때만 받고, 아니면 아무것도 바꾸지 않는다.
$ErrorActionPreference = 'Continue'
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'never'
$Repo = Join-Path $HOME 'Project\planning'
$LogDir = Join-Path $HOME '.local\state\planning-git'
$Log = Join-Path $LogDir 'daily-pull.log'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function Write-Log($m) {
  Add-Content -LiteralPath $Log -Encoding UTF8 -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $m)
}
function Show-Notice($m) {
  try {
    [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
    $t = $xml.GetElementsByTagName('text')
    [void]$t.Item(0).AppendChild($xml.CreateTextNode('planning 자동 업데이트'))
    [void]$t.Item(1).AppendChild($xml.CreateTextNode($m))
    $app = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($app).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
  } catch { Write-Log "NOTICE FAILED: $($_.Exception.Message)" }
}
function Stop-With($m, $notice, $code) {
  Write-Log $m
  Show-Notice $notice
  exit $code
}

# 로그인할 때와 8시 실행이 겹치면 뒤의 것은 그만둔다
$mutex = New-Object System.Threading.Mutex($false, 'planning-daily-pull')
$mine = $false
try { $mine = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $mine = $true }
if (-not $mine) { exit 0 }

if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Stop-With 'FAIL: git not found' 'git 을 찾을 수 없습니다' 1 }
if (-not (Test-Path (Join-Path $Repo '.git'))) { Stop-With 'FAIL: repo not found' '저장소 폴더를 찾을 수 없습니다' 1 }
Set-Location -LiteralPath $Repo

if ("$(git branch --show-current)" -ne 'main') { Stop-With 'SKIP: not on main' 'main 브랜치가 아니라서 건너뛰었습니다' 0 }
$changes = git status --porcelain --untracked-files=all
if ($LASTEXITCODE -ne 0) { Stop-With 'FAIL: git status' 'git 상태 확인에 실패했습니다' 1 }
if ($changes) { Stop-With 'SKIP: uncommitted changes' '커밋 안 된 변경이 있어 건너뛰었습니다' 0 }
$unpushed = git rev-list origin/main..HEAD
if ($LASTEXITCODE -ne 0) { Stop-With 'FAIL: git rev-list' 'git 상태 확인에 실패했습니다' 1 }
if ($unpushed) { Stop-With 'SKIP: unpushed commits' 'push 안 된 커밋이 있어 건너뛰었습니다' 0 }

# 로그인 직후에는 인터넷이 아직 안 될 수 있어 약 2분 동안 다시 해 본다
$fetched = $false
foreach ($i in 1..8) {
  git fetch -q origin main
  if ($LASTEXITCODE -eq 0) { $fetched = $true; break }
  Start-Sleep -Seconds 15
}
if (-not $fetched) { Stop-With 'FAIL: git fetch' '업데이트에 실패했습니다. 인터넷이나 GitHub 로그인을 확인하세요' 1 }

$before = "$(git rev-parse --short HEAD)"
$count = "$(git rev-list --count --no-merges HEAD..origin/main)"
git merge -q --ff-only origin/main
if ($LASTEXITCODE -ne 0) { Stop-With 'FAIL: fast-forward' '업데이트에 실패했습니다. 기록 파일을 확인하세요' 1 }
$after = "$(git rev-parse --short HEAD)"
if ($before -eq $after) { Write-Log "OK: already up to date ($after)"; exit 0 }
Stop-With "OK: $before -> $after ($count commits)" "새로 올라온 기록 ${count}건을 받았습니다. Claude에게 '뭐 바뀌었어?'라고 물어보세요" 0
