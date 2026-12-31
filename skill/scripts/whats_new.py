#!/usr/bin/env python3
"""planning 저장소에서 바뀐 내용을 서비스별로 보여 준다. 저장소는 읽기만 한다."""
import argparse
import datetime
import os
import re
import subprocess
import sys
from collections import OrderedDict

# 윈도우 기본 글자 방식(cp949)에서는 한글·기호 출력이 깨지거나 멈춘다
for _out in (sys.stdout, sys.stderr):
    _out.reconfigure(encoding="utf-8", errors="replace")

NAMES = OrderedDict()  # 폴더 -> 서비스 이름. handbook/README.md 의 서비스 표에서 읽는다
STATE = os.path.expanduser("~/.local/state/planning-git/last_seen")
STATUS = {"A": "새 파일", "M": "수정", "D": "삭제", "R": "이동", "T": "형식 변경"}
# 노션 자동 갱신 때 내용과 상관없이 바뀌는 머리말 줄
META = re.compile(r"^- (수정|경로|위치|상위)\s*:")
LIMIT = 15


def git(repo, *args, check=True):
    p = subprocess.run(["git", "-C", repo, "-c", "core.quotepath=false"] + list(args),
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if check and p.returncode:
        sys.exit("git 오류: " + p.stderr.decode("utf-8", "replace").strip())
    return p.stdout.decode("utf-8", "replace") if p.returncode == 0 else ""


def load_names(repo):
    text = git(repo, "show", "HEAD:handbook/README.md", check=False)
    for name, folder in re.findall(r"^\|\s*([^|]+?)\s*\|\s*`?services/([\w-]+)/?`?\s*\|", text, re.M):
        NAMES[folder] = name


def service_of(path):
    parts = path.split("/")
    if parts[0] == "services" and len(parts) > 2:
        return NAMES.get(parts[1], parts[1])
    return "공통"


def find_base(repo, args):
    if args.since:
        try:
            datetime.date.fromisoformat(args.since)
        except ValueError:
            sys.exit("--since 는 2026-12-30 처럼 적는다")
        since = args.since
    else:
        if os.path.exists(STATE):
            with open(STATE) as f:
                seen = f.read().strip()
            if seen and git(repo, "merge-base", seen, "HEAD", check=False).strip() == seen:
                return seen, "지난번 확인한 뒤"
        since = (datetime.date.today() - datetime.timedelta(days=1)).isoformat()
    base = git(repo, "rev-list", "-1", "--first-parent",
               "--before=%s 00:00:00" % since, "HEAD").strip()
    if not base:
        base = git(repo, "rev-list", "--max-parents=0", "HEAD").split()[-1]
    return base, "%s 0시부터" % since


def changed_files(repo, base):
    raw = git(repo, "diff", "--name-status", "-z", "-M", base, "HEAD").split("\0")
    out, i = [], 0
    while i < len(raw) and raw[i]:
        st = raw[i][0]
        if st in "RC":
            out.append((st, raw[i + 2], raw[i + 1], raw[i]))
            i += 3
        else:
            out.append((st, raw[i + 1], None, raw[i]))
            i += 2
    return out


def meta_only(repo, base, path):
    lines = git(repo, "diff", "-U0", base, "HEAD", "--", ":(literal)" + path).splitlines()
    body = [l[1:] for l in lines if l[:1] in "+-" and not l.startswith(("+++", "---"))]
    return bool(body) and all(META.match(l) for l in body)


def show(title, items, limit=LIMIT):
    if not items:
        return
    print("  %s %d개" % (title, len(items)))
    for x in items[:limit]:
        print("    - " + x)
    if len(items) > limit:
        print("    - … 그 밖에 %d개" % (len(items) - limit))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default="~/Project/planning")
    ap.add_argument("--since", help="YYYY-MM-DD 0시부터")
    ap.add_argument("--mark", action="store_true", help="여기까지 확인했다고 저장")
    args = ap.parse_args()
    repo = os.path.expanduser(args.repo)

    load_names(repo)
    base, label = find_base(repo, args)
    head = git(repo, "rev-parse", "HEAD").strip()
    behind = git(repo, "rev-list", "--count", "HEAD..origin/main", check=False).strip()
    print("기간: %s (%s..%s)" % (label, base[:7], head[:7]))
    if behind not in ("", "0"):
        print("주의: 아직 받지 않은 커밋이 %s개 있음" % behind)

    commits = git(repo, "log", "--no-merges", "--reverse", "--date=format:%m-%d %H:%M",
                  "--format=%h%x1f%ad%x1f%an%x1f%s", "%s..HEAD" % base).splitlines()
    if not commits:
        print("새로 바뀐 내용 없음")
    else:
        auto = [c for c in commits if c.endswith("(자동)")]
        print("\n## 올라온 기록 %d개 (사람 %d, 노션 자동 %d)" %
              (len(commits), len(commits) - len(auto), len(auto)))
        for c in commits:
            if c not in auto:
                h, d, who, subject = c.split("\x1f", 3)
                print("- %s %s %s [git 이름: %s]" % (h, d, subject, who))

        groups = {}
        for st, path, old, _ in changed_files(repo, base):
            g = groups.setdefault(service_of(path), {"docs": [], "note": [], "date": 0, "dec": []})
            if "/docs/knowledge/" in path:
                name = path.split("/docs/knowledge/", 1)[1]
                if name == "INDEX.md":
                    continue
                if st == "M" and meta_only(repo, base, path):
                    g["date"] += 1
                elif st == "R" and name.startswith("_old/"):
                    g["note"].append("지난 문서로 이동: " + name[5:])
                else:
                    g["note"].append("%s: %s" % (STATUS.get(st, st), name))
            else:
                g["docs"].append("%s: %s%s" % (STATUS.get(st, st), path,
                                                " (전: %s)" % old if old else ""))
                if path.endswith("/DECISIONS.md") and st in "AM":
                    diff = git(repo, "diff", "-U0", base, "HEAD", "--", path)
                    g["dec"] += [l[1:].strip() for l in diff.splitlines()
                                 if re.match(r"^\+\|\s*\d{4}-", l)]
        print("\n## 서비스별")
        for name in ["공통"] + list(NAMES.values()) + sorted(set(groups) - set(NAMES.values()) - {"공통"}):
            g = groups.get(name)
            if not g or not (g["docs"] or g["note"] or g["date"]):
                continue
            print("\n[%s]" % name)
            show("기획 문서", g["docs"])
            show("새로 적히거나 고친 결정", g["dec"], 100)
            show("노션 자료(내용 바뀜)", g["note"])
            if g["date"]:
                print("  노션 자료(날짜 같은 머리말만 바뀜) %d개" % g["date"])

    if args.mark:
        os.makedirs(os.path.dirname(STATE), exist_ok=True)
        with open(STATE, "w") as f:
            f.write(head + "\n")
        print("\n여기까지 확인함으로 저장: " + head[:7])


if __name__ == "__main__":
    main()
