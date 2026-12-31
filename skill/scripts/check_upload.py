#!/usr/bin/env python3
"""planning 에 올릴 변경을 검사한다. 파일은 고치지 않는다.
끝낼 때 값: 0 통과, 1 막음 있음, 2 확인할 것만 있음, 3 검사 실패."""
import os
import re
import subprocess
import sys
import unicodedata

# 윈도우 기본 글자 방식(cp949)에서는 한글·기호 출력이 깨지거나 멈춘다
for _out in (sys.stdout, sys.stderr):
    _out.reconfigure(encoding="utf-8", errors="replace")

MB = 1024 * 1024
SECRETS = [
    ("비밀키", r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    ("GitHub 토큰", r"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})"),
    ("AI 서비스 키", r"\bsk-[A-Za-z0-9_-]{20,}"),
    ("AWS 키", r"\bAKIA[0-9A-Z]{16}\b"),
    ("Google 키", r"\bAIza[0-9A-Za-z_-]{35}"),
    ("Slack 토큰", r"\bxox[abprs]-[A-Za-z0-9-]{10,}"),
    ("Figma 토큰", r"\bfigd_[A-Za-z0-9_-]{20,}"),
    ("Notion 토큰", r"\b(?:ntn_|secret_)[A-Za-z0-9]{30,}"),
    ("비밀번호·토큰 값", r"(?i)(?:비밀번호|패스워드|password|passwd|api[_ -]?key|secret|access[_ -]?token)"
                  r"[`*\"']*\s*[:=]\s*[`*\"']*(?=[^\s`*\"'|]*[0-9!@#$%^&])[A-Za-z0-9!@#$%^&_.+/=-]{6,}"),
    ("주민등록번호", r"(?<!\d)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])-[1-8]\d{6}(?!\d)"),
]
PHONE = re.compile(r"(?<!\d)01[016789][-. ]?\d{3,4}[-. ]?\d{4}(?!\d)")
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}")
SENSITIVE = [
    ("매출·실적 숫자", re.compile(r"(?:매출|실적|거래액|영업이익|ARPU|ARPPU)[^\n]{0,30}?\d[\d,.]*\s*(?:원|만|억|천만|%|달러|USD|KRW)")),
    ("계약 내용", re.compile(r"계약서|계약 ?금액|수수료율|정산 ?비율|단가표")),
    ("인사·평가", re.compile(r"인사 ?평가|연봉|급여|근무 ?평가|징계")),
]
OFFICE = {".xlsx", ".xls", ".xlsm", ".csv", ".tsv", ".pptx", ".ppt", ".docx", ".doc",
          ".hwp", ".hwpx", ".pdf", ".key", ".numbers", ".pages"}
HEAVY = {".zip", ".7z", ".rar", ".mp4", ".mov", ".avi", ".psd", ".ai", ".sketch", ".fig"}
KEYFILE = re.compile(r"(^|/)(\.env(\..*)?|id_rsa|id_ed25519|credentials\.json|.*\.(pem|p12|p8|jks|keystore))$")
DOCNAME = re.compile(r"^\d{4}-\d{2}-\d{2}_[^ ]+_v\d+(\.\d+)*\.md$")
FIXED = {"DECISIONS.md", "SERVICE_BRIEF.md", "FIGMA.md", "STORYBOARD.md", "README.md"}


def git(*args):
    p = subprocess.run(["git", "-c", "core.quotepath=false"] + list(args),
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode:
        print("검사 실패: " + p.stderr.decode("utf-8", "replace").strip())
        sys.exit(3)
    return p.stdout


def split(b):
    return [x for x in b.decode("utf-8", "surrogateescape").split("\0") if x]


def added_lines(path, new):
    """이번에 더해지는 줄만 본다. 이미 있던 글로 막지 않기 위해서다."""
    if new:
        with open(path, "rb") as f:
            data = f.read()
        if b"\0" in data[:8000]:
            return None
        return list(enumerate(data.decode("utf-8", "replace").splitlines(), 1))
    out, n = [], 0
    diff = git("diff", "-U0", BASE, "--", ":(literal)" + path).decode("utf-8", "replace")
    if "\nBinary files " in diff:
        return None
    body = False
    for l in diff.split("\n"):
        m = re.match(r"^@@ -\S+ \+(\d+)", l)
        if m:
            n, body = int(m.group(1)), True
        elif body and l.startswith("+"):
            out.append((n, l[1:]))
            n += 1
    return out


def where(nums):
    s = ", ".join(str(n) for n in nums[:5])
    return "%s줄%s" % (s, " 등 %d곳" % len(nums) if len(nums) > 5 else "")


if len(sys.argv) > 2:
    sys.exit("사용법: check_upload.py [작업 공간 경로]")
if len(sys.argv) == 2:
    try:
        os.chdir(os.path.expanduser(sys.argv[1]))
    except OSError as e:
        print("검사 실패: %s" % e)
        sys.exit(3)
os.chdir(git("rev-parse", "--show-toplevel").decode().strip())
BASE = git("merge-base", "origin/main", "HEAD").decode().strip()

raw = split(git("diff", "--name-status", "--no-renames", "-z", BASE))
files = {raw[i + 1]: raw[i][0] for i in range(0, len(raw), 2)}
for p in split(git("ls-files", "--others", "--exclude-standard", "-z")):
    files[p] = "A"

stop, ask, unread = [], [], []
branch = git("branch", "--show-current").decode().strip()
if branch == "main":
    ask.append(("(브랜치)", "main 에서 작업 중. 올리려면 작업 공간을 따로 만든다"))

# 한번 커밋한 뒤 지운 비밀값도 push 하면 기록에 남으므로 커밋마다 더해진 줄도 본다
history = git("log", "-p", "-U0", "--no-merges", "--format=%x00%h", "%s..HEAD" % BASE).decode("utf-8", "replace")
for chunk in history.split("\0")[1:]:
    h, _, body = chunk.partition("\n")
    plus = "\n".join(l[1:] for l in body.split("\n") if l.startswith("+") and not l.startswith("+++"))
    for name, rx in SECRETS:
        if re.search(rx, plus):
            stop.append(("(커밋 %s)" % h, "%s 모양이 커밋 기록에 있음. 파일에서 지워도 남으니 push 하지 않는다" % name))

services = set()
for path, st in sorted(files.items()):
    parts = path.split("/")
    if parts[0] == "services" and len(parts) > 2:
        services.add(parts[1])
    if "/docs/knowledge/" in "/" + path:
        stop.append((path, "노션 원자료는 자동으로 덮어쓴다. 노션에서 고친다"))
        continue
    if st == "D":
        if not os.path.basename(path) in {os.path.basename(p) for p, s in files.items() if s == "A"}:
            ask.append((path, "삭제됨. 지우려던 것이 맞는지"))
        continue
    if os.path.islink(path):
        ask.append((path, "바로가기 파일. 다른 PC에서는 열리지 않을 수 있음"))
        continue
    if KEYFILE.search(path):
        stop.append((path, "접속정보 파일로 보임"))
        continue
    size, ext, base = os.path.getsize(path), os.path.splitext(path)[1].lower(), parts[-1]
    if size >= 100 * MB:
        stop.append((path, "%.0fMB. GitHub 는 100MB 부터 받지 않음. 링크로 올린다" % (size / MB)))
    elif size >= 10 * MB:
        ask.append((path, "%.0fMB. 큰 파일은 링크로 올리는 편이 좋음" % (size / MB)))
    if ext in OFFICE:
        ask.append((path, "문서 원본 파일. 필요한 내용만 md 로 옮기고 원본은 링크로. 안의 글자는 검사하지 못함"))
    elif ext in HEAVY:
        ask.append((path, "압축·영상·디자인 원본. 링크로 올리는 편이 좋음"))
    if parts[0] in ("handbook", "tools") and base != "DECISIONS.md" or base in ("CLAUDE.md", ".gitignore"):
        ask.append((path, "팀 공통 규칙·도구 파일. 바꾸려던 것이 맞는지"))
    if parts[0] not in ("services", "handbook", "tools") and path not in ("CLAUDE.md", ".gitignore"):
        ask.append((path, "위치 확인. 서비스 자료는 services/<서비스>/docs/ 아래"))
    if st == "A":
        if path != unicodedata.normalize("NFC", path):
            ask.append((path, "한글 이름이 풀어 쓴 형태. 윈도우에서 깨져 보일 수 있어 다시 저장"))
        if " " in base:
            ask.append((path, "이름에 띄어쓰기. _ 로 바꾼다"))
        if (len(parts) == 4 and parts[0] == "services" and parts[2] == "docs"
                and ext == ".md" and base not in FIXED and not DOCNAME.match(unicodedata.normalize("NFC", base))):
            ask.append((path, "이름 규칙은 YYYY-MM-DD_주제_v1.md"))
    lines = added_lines(path, st == "A")
    if lines is None:
        if ext not in OFFICE:
            unread.append(path)
        continue
    for name, rx in SECRETS:
        hit = [n for n, l in lines if re.search(rx, l)]
        if hit:
            stop.append((path, "%s 모양: %s" % (name, where(hit))))
    people = [n for n, l in lines for _ in PHONE.findall(l)]
    people += [n for n, l in lines for m in EMAIL.findall(l) if not re.search(r"@(example|test)\.|\.(png|jpg|webp)$", m)]
    if people:
        (stop if len(people) >= 5 else ask).append(
            (path, "전화번호·이메일 %d개: %s" % (len(people), where(sorted(set(people))))))
    for name, rx in SENSITIVE:
        hit = [n for n, l in lines if rx.search(l)]
        if hit:
            ask.append((path, "%s 같은 글이 있음: %s" % (name, where(hit))))

if len(services) > 1:
    ask.append(("(전체)", "서비스 %d개가 섞임(%s). 한 번에 올릴 것이 맞는지" % (len(services), ", ".join(sorted(services)))))

print("브랜치: %s · 바뀐 파일 %d개" % (branch or "(없음)", len(files)))
for p, s in sorted(files.items()):
    print("  %s %s" % ({"A": "새 파일", "M": "수정", "D": "삭제"}.get(s, s), p))
for title, items in (("막음", stop), ("확인", ask)):
    if items:
        print("\n%s %d건" % (title, len(items)))
        for p, why in items:
            print("  - %s: %s" % (p, why))
if unread:
    print("\n글자를 검사하지 못한 파일(직접 열어 볼 것)")
    for p in unread:
        print("  - " + p)
if not files:
    print("올릴 변경 없음")
elif not (stop or ask):
    print("\n통과")
sys.exit(1 if stop else 2 if ask else 0)
