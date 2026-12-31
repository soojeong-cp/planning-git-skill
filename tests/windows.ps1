# 윈도우 시험. 빈 PC(GitHub Actions)에서만 돌린다: 홈 폴더에 가짜 planning 을 만든다.
if (-not $env:GITHUB_ACTIONS) { Write-Host '자동 시험용입니다. 내 PC에서는 돌리지 않습니다.'; exit 1 }
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$Root = Split-Path $PSScriptRoot
$Plan = Join-Path $HOME 'Project\planning'
$Log = Join-Path $HOME '.local\state\planning-git\daily-pull.log'
$Pull = Join-Path $HOME '.local\bin\planning-daily-pull.ps1'
$Skill = Join-Path $HOME '.claude\skills\planning-git'
$script:Failed = 0
function Check($name, $ok, $detail) {
  if ($ok) { Write-Host "PASS $name" } else { $script:Failed++; Write-Host "FAIL $name`n$detail" }
}
function Commit($dir, $msg) {
  git -C $dir add -A 2>$null
  git -C $dir -c user.name=test -c user.email=test@example.com commit -q -m $msg
}
function Last-Log { @(Get-Content -LiteralPath $Log -Encoding UTF8 | Where-Object { $_ -notmatch 'NOTICE' })[-1] }
function Run-Pull { powershell -NoProfile -ExecutionPolicy Bypass -File $Pull; Last-Log }

$Tmp = Join-Path $env:RUNNER_TEMP 'pg'
$Remote = Join-Path $Tmp 'remote.git'; $Writer = Join-Path $Tmp 'writer'
git init -q --bare -b main $Remote
git clone -q $Remote $Writer 2>$null
git -C $Writer switch -q -c main 2>$null
New-Item -ItemType Directory -Force "$Writer\handbook", "$Writer\services\alpha\docs\knowledge" | Out-Null
$Utf8 = New-Object System.Text.UTF8Encoding($false)
function Put($p, $t) { [IO.File]::WriteAllText($p, $t, $Utf8) }
Put "$Writer\handbook\README.md" "| 서비스 | 폴더 | 오너 |`n|---|---|---|`n| 알파 | services/alpha | 홍길동 |`n"
Put "$Writer\services\alpha\docs\DECISIONS.md" "| 날짜 | 결정 |`n|---|---|`n"
Put "$Writer\services\alpha\docs\knowledge\노션_자료.md" "# 제목`n- 수정: 2026-01-01 · 작성 가`n"
Commit $Writer '[공통] 첫 등록 — 시험 (홍길동)'
git -C $Writer push -q origin main 2>$null

$o = powershell -NoProfile -ExecutionPolicy Bypass -File "$Root\install.ps1" -AutoPull | Out-String
Check 'planning 이 없으면 자동 받기를 건너뜀' ($LASTEXITCODE -eq 1 -and (Test-Path "$Skill\SKILL.md")) $o
New-Item -ItemType Directory -Force (Split-Path $Plan) | Out-Null
git clone -q $Remote $Plan
$o = powershell -NoProfile -ExecutionPolicy Bypass -File "$Root\install.ps1" -AutoPull | Out-String
Check '설치와 자동 받기 등록' ($LASTEXITCODE -eq 0 -and $o -match '등록 완료') $o
Check '다시 설치하면 백업' ((Get-ChildItem "$HOME\.local\state\planning-git\backup").Count -ge 1) ''
$md = [IO.File]::ReadAllText("$Skill\SKILL.md", $Utf8)
Check '스킬 글이 깨지지 않음, python 명령 교체' ($md.StartsWith('---') -and $md -match '최신본 받기' -and $md -notmatch 'python3 "\$HOME') $md.Substring(0, 200)

$o = Run-Pull
Check '새것이 없을 때' ($o -match 'already up to date') $o

Put "$Writer\services\alpha\docs\DECISIONS.md" "| 날짜 | 결정 |`n|---|---|`n| 2026-01-02 | 출석 보상 2배 🎁 |`n"
Put "$Writer\services\alpha\docs\knowledge\노션_자료.md" "# 제목`n- 수정: 2026-01-02 · 작성 가`n"
Commit $Writer '[알파] 출석 보상 결정 — 재방문 (홍길동)'
git -C $Writer push -q origin main 2>$null
Start-ScheduledTask -TaskName 'planning-daily-pull'
foreach ($i in 1..40) { Start-Sleep 1; if ((Last-Log) -match '1 commits') { break } }
$info = Get-ScheduledTaskInfo -TaskName 'planning-daily-pull'
Check '작업 스케줄러가 새것을 받음' ((Last-Log) -match 'OK: .+1 commits') ("$(Last-Log) result=$($info.LastTaskResult)")
Check '다음 실행은 8시' ($info.NextRunTime.Hour -eq 8) $info.NextRunTime

$lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) 'planning-daily-pull.lnk'))
Add-Content -LiteralPath $Log -Value 'marker'
Start-Process -FilePath $lnk.FullName
foreach ($i in 1..40) { Start-Sleep 1; if ((Last-Log) -match 'up to date') { break } }
Check '시작프로그램 바로가기 실행' ((Last-Log) -match 'up to date') (Last-Log)

$head = git -C $Plan rev-parse HEAD
Put "$Plan\메모.md" '고치던 것'
$o = Run-Pull
Check '고치던 파일이 있으면 건너뜀' ($o -match 'SKIP: uncommitted' -and (Test-Path "$Plan\메모.md") -and $head -eq (git -C $Plan rev-parse HEAD)) $o
Remove-Item "$Plan\메모.md"
git -C $Plan switch -q -c other 2>$null
$o = Run-Pull
Check 'main 이 아니면 건너뜀' ($o -match 'SKIP: not on main') $o
git -C $Plan switch -q main 2>$null

# Claude 가 쓰는 Git Bash 로, 스킬에 적힌 명령 그대로 실행한다
$bash = 'C:\Program Files\Git\bin\bash.exe'
$py = ([regex]::Match($md, '(?m)^(.+?) "\$HOME/\.claude/skills/planning-git/scripts/whats_new\.py"')).Groups[1].Value
Put "$Tmp\a.sh" "$py `"`$HOME/.claude/skills/planning-git/scripts/whats_new.py`" --since 2026-01-01 --mark`n"
$o = & $bash "$Tmp\a.sh" | Out-String
Check '바뀐 내용 정리(Git Bash)' ($LASTEXITCODE -eq 0 -and $o -match '\[알파\]' -and $o -match '출석 보상 2배 🎁' -and $o -match '여기까지 확인함') $o

git -C $Plan worktree add -q -b '길동/시험' "$Tmp\작업" origin/main 2>$null
$check = "$py `"`$HOME/.claude/skills/planning-git/scripts/check_upload.py`" `"`$(cygpath -u '$Tmp\작업')`"`n"
Put "$Tmp\b.sh" $check
Put "$Tmp\작업\services\alpha\docs\2026-01-02_출석_개편_v1.md" "# 출석`n내용`n"
$o = & $bash "$Tmp\b.sh" | Out-String
Check '문제없는 문서는 통과' ($LASTEXITCODE -eq 0 -and $o -match '통과' -and $o -match '출석_개편') $o
Put "$Tmp\작업\services\alpha\docs\2026-01-02_출석_개편_v1.md" "# 출석`n비밀번호: abcd1234!`n"
$o = & $bash "$Tmp\b.sh" | Out-String
Check '비밀번호는 막음' ($LASTEXITCODE -eq 1 -and $o -match '막음 1건') $o

Write-Host "---- 기록"; Get-Content -LiteralPath $Log -Encoding UTF8
if ($script:Failed) { Write-Host "실패 $script:Failed 개"; exit 1 }
Write-Host '모두 통과'
exit 0
