# planning-git

팀 기획 저장소(planning)를 Claude에게 말로 관리하는 스킬입니다.

| 이렇게 말하면 | 하는 일 |
|---|---|
| "최신본 받아줘" | 고치던 파일이 없을 때만 최신본 받기 |
| "뭐 바뀌었어?" | 바뀐 내용을 서비스별로 정리 |
| "이 자료 올려줘" | 이름·위치 맞추기, 민감정보 검사, 확인받기, 올리기, PR |
| "내가 올린 거 어떻게 됐어?" | 확인 대기, 수정 요청, 반영 여부 |

머지는 하지 않습니다. 올리기 전에는 목록을 보여 주고 묻습니다.

## 설치

팀 전용입니다. planning 저장소를 홈 폴더의 `Project/planning`에 이미 받아 둔 사람만 쓸 수 있습니다. Claude에게 이렇게 말합니다. Mac과 윈도우 모두 같습니다.

> https://github.com/soojeong-cp/planning-git-skill 저장소를 홈 폴더의 Project/planning-git-skill 에 받고, README 의 설치 방법대로 스킬을 설치해 줘. 매일 자동 받기도 같이 설정해 줘.

설치한 뒤 Claude를 새로 엽니다.

### Mac

```bash
git clone https://github.com/soojeong-cp/planning-git-skill.git ~/Project/planning-git-skill
~/Project/planning-git-skill/install.sh --auto-pull
```

### 윈도우

PowerShell에서 한 줄씩 실행합니다. Python이 필요합니다. 없으면 설치 파일이 설치 명령을 알려 줍니다.

```powershell
git clone https://github.com/soojeong-cp/planning-git-skill.git "$HOME\Project\planning-git-skill"
powershell -ExecutionPolicy Bypass -File "$HOME\Project\planning-git-skill\install.ps1" -AutoPull
```

자동 받기가 필요 없으면 `--auto-pull`(윈도우는 `-AutoPull`)을 뺍니다.

자동 받기는 매일 8시와 로그인할 때 최신본을 받습니다. main이 아니거나 고치던 파일이 있으면 받지 않고 알림을 띄웁니다. 커밋, push, 머지는 하지 않습니다.

## 새 버전 받기

`planning-git-skill` 폴더에서 `git pull`을 한 뒤 위의 설치 파일을 다시 실행합니다.

## 지우기

Mac

```bash
rm -r ~/.claude/skills/planning-git
launchctl bootout gui/$(id -u)/planning-daily-pull
rm ~/Library/LaunchAgents/planning-daily-pull.plist
```

윈도우

```powershell
Remove-Item -Recurse "$HOME\.claude\skills\planning-git"
Unregister-ScheduledTask -TaskName planning-daily-pull -Confirm:$false
Remove-Item "$([Environment]::GetFolderPath('Startup'))\planning-daily-pull.lnk"
```
