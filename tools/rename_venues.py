#!/usr/bin/env python3
"""Zocari 술집 이름 변경 스크립트.

화면에 보이는 이름만 바꾸고 내부 ID(COTTON_CLUB 등)와 파일 이름은 건드리지 않습니다.
그래서 저장 파일과 골든 테스트는 그대로 유효합니다. 여러 번 실행해도 안전합니다.

    python3 rename_venues.py             # 미리보기 (파일을 바꾸지 않음)
    python3 rename_venues.py --apply     # 실제 적용 (원본은 venue_rename_backup.zip 에 보관)

project.godot 이 있는 폴더에 넣고 실행하세요. 다른 곳이라면 경로를 덧붙이면 됩니다.
"""
import os
import re
import sys
import zipfile

# id: (이전 표기, 새 표기, 카드용 이전 짧은 이름, 카드용 새 짧은 이름, 이전 한글, 새 한글, 이름의 뜻)
VENUES = {
    "COLIBRI": ("Colibri", "The Raincheck", "COLIBRI", "RAIN", "콜리브리", "레인체크",
                "'다음에 갚겠다'는 약속. 현금 대신 어음과 채권이 오가는 곳."),
    "COTTON_CLUB": ("Cotton Club", "Scarlet Alibi", "COTTON", "ALIBI", "코튼 클럽", "스칼렛 알리바이",
                    "밴드 소리가 총성을 덮어, 모두가 '나는 공연을 봤다'고 말하는 곳."),
    "HAVANA_BAR": ("Havana Bar", "Greased Palm", "HAVANA", "PALM", "하바나 바", "그리스드 팜",
                   "'뇌물을 먹인 손바닥'이자 야자수(palm). 항만 경찰은 이미 매수됐다."),
    "THE_JUNGLE": ("The Jungle", "Snitch Garden", "JUNGLE", "SNITCH", "더 정글", "스니치 가든",
                   "밀고자의 정원. 덩굴 뒤에서 누군가 늘 듣고 있다."),
    "LINCOLNS": ("Lincoln's", "Violet Bluff", "LINCOLN'S", "VIOLET", "링컨스", "바이올렛 블러프",
                 "허세(bluff)로 선거 자금과 이권을 거래하는 보랏빛 밀실."),
    "JAZZ_HOUSE": ("Jazz House", "Smoke & Brass", "JAZZ", "BRASS", "재즈 하우스", "스모크 앤 브라스",
                   "담배 연기와 금관악기. brass는 '돈'을 뜻하는 속어이기도 하다."),
}
SKIP_DIRS = {".git", ".godot", "archive", "golden", "fixtures", "node_modules", "build", "export", "addons"}
# 이름을 검토한 과정과 변경 이력은 기록이므로 고치지 않는다
SKIP_FILES = {"BRAND_NAMING_AND_IP_CLEARANCE.md", "CHANGELOG.md", "RULES_CHANGELOG.md", "DEV_LOG.md", "rename_venues.py"}
CODE = (".gd", ".py", ".tscn", ".tres", ".csv", ".po")
OLD_CODE = re.compile(r"Colibri|Cotton Club|COTTON CLUB|Havana Bar|HAVANA BAR|The Jungle|THE JUNGLE|Lincoln's|LINCOLN'S|Jazz House|JAZZ HOUSE|정글")


def convert(text: str, rel: str) -> str:
    code = rel.endswith(CODE)
    # 1) ID -> 표시 이름 표 (tokens.gd 의 BAR_NAMES / BAR_SHORT, relic_manager.gd 의 BAR_DISPLAY_NAMES)
    if code:
        def table(m):
            body = m.group(2)
            short = m.group(1) == "BAR_SHORT"
            for vid, v in VENUES.items():
                new = v[3] if short else v[1].upper()
                body = re.sub(r'("%s"\s*:\s*)"[^"]*"' % vid, lambda k: '%s"%s"' % (k.group(1), new), body)
            return "const %s%s" % (m.group(1), body)
        text = re.sub(r"const (BAR_NAMES|BAR_SHORT|BAR_DISPLAY_NAMES)(\s*:?=\s*\{.*?\n\})", table, text, flags=re.S)
        # 저장 파일에 옛 이름이 남아 있어도 정보원 화면에는 새 이름이 나오게 한다
        if "func _bar_display_name" in text:
            text = text.replace('bar_name = str(b.get("name", bar_id))', "bar_name = _bar_display_name(bar_id)")
    # 2) 문서의 정렬된 목록은 칸 너비를 유지한다
    if rel.endswith(".md"):
        for vid, v in VENUES.items():
            pat = re.compile(r"(│ )(%s)( {2,})(?=\$)" % re.escape(v[0].upper()))
            text = pat.sub(lambda m: m.group(1) + v[1].upper().ljust(len(m.group(2) + m.group(3))), text)
    # 3) COLIBRI 는 ID 와 표시 이름이 같은 글자라서 표시용으로 쓰인 자리만 골라 바꾼다
    text = re.sub(r"COLIBRI(?= · COTTON CLUB)", "THE RAINCHECK", text)
    text = re.sub(r'(?<=[·] )COLIBRI(?= ·)', "THE RAINCHECK", text)
    text = text.replace("COLIBRI (콜리브리)", "THE RAINCHECK (콜리브리)")
    if "tests" in rel.split("/"):
        text = re.sub(r'"COLIBRI"(?= in [A-Za-z_])', '"THE RAINCHECK"', text)
        text = text.replace('"bar": "COLIBRI", "pot"', '"bar": "THE RAINCHECK", "pot"')    # 장면 제목용 표시 문구
    # 4) 나머지는 공백이나 아포스트로피가 있어 ID 와 겹치지 않는다
    for vid, v in VENUES.items():
        text = re.sub(r"\b%s(?!\w)" % re.escape(v[0]), lambda _: v[1], text)
        if vid != "COLIBRI":
            text = re.sub(r"\b%s(?!\w)" % re.escape(v[0].upper()), lambda _: v[1].upper(), text)
        text = re.sub(r"(?<!라이브 )%s" % v[4], v[5], text)
    if code:
        # 이름이 길어져 대사 상자의 폭 기준(528px)을 넘는 영어 대사 한 줄
        text = text.replace("You called the cops? At {bar}?", "Cops? At {bar}?")
        # 작은 카드 아래쪽 이름: 긴 새 이름(THE RAINCHECK, SNITCH GARDEN)이 잘리면 짧은 이름으로 대신한다
        if rel == "ui/card_view.gd":
            text = text.replace("int(round(5.0 * k)), w - 4 * k)\n", "int(round(5.0 * k)), w - 4 * k, true)\n")
        text = text.replace("정글에 $", "스니치 가든에 $").replace("정글은 $", "스니치 가든은 $")
    text = text.replace("The The Raincheck", "The Raincheck").replace("the The Raincheck", "The Raincheck")
    # 5) 세계관 문서에 이름의 뜻을 한 줄 보탠다
    if rel.endswith("WORLD_BUILDING.md"):
        for v in VENUES.values():
            head = "%s (%s)\n" % (v[1].upper(), v[5])
            line = "- **이름의 뜻:** %s\n" % v[6]
            if head in text and line not in text:
                text = text.replace(head, head + line, 1)
    return text


def main() -> int:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    apply = "--apply" in sys.argv
    root = os.path.abspath(args[0] if args else os.path.dirname(os.path.abspath(__file__)))
    if not os.path.exists(os.path.join(root, "project.godot")):
        print("project.godot 을 찾지 못했습니다:", root)
        return 1
    changed, leftovers = [], []
    for base, dirs, files in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
        for f in sorted(files):
            if f in SKIP_FILES or not f.endswith(CODE + (".md",)):
                continue
            path = os.path.join(base, f)
            rel = os.path.relpath(path, root).replace(os.sep, "/")
            try:
                with open(path, encoding="utf-8", newline="") as fh:
                    old = fh.read()
            except UnicodeDecodeError:
                continue
            new = convert(old.replace("\r\n", "\n"), rel)
            if "\r\n" in old:
                new = new.replace("\n", "\r\n")
            # 안전장치: 밑줄이 있는 내부 ID 의 개수는 절대 달라지면 안 된다
            for vid in VENUES:
                if vid != "COLIBRI" and old.count(vid) != new.count(vid):
                    print("중단: %s 에서 내부 ID %s 가 바뀌려고 합니다." % (rel, vid))
                    return 1
            if new != old:
                changed.append((path, rel, old, new))
            if f.endswith(CODE):
                for i, ln in enumerate(new.splitlines(), 1):
                    if OLD_CODE.search(ln):
                        leftovers.append("%s:%d  %s" % (rel, i, ln.strip()[:110]))
    for _, rel, old, new in changed:
        n = sum(a != b for a, b in zip(old.splitlines(), new.splitlines()))
        print("  %-48s %d줄" % (rel, max(n, 1)))
    if leftovers:
        print("\n직접 확인이 필요한 옛 이름:")
        print("\n".join("  " + x for x in leftovers))
    if not changed:
        print("바꿀 것이 없습니다. 이미 적용된 상태입니다.")
    elif apply:
        backup = os.path.join(root, "venue_rename_backup.zip")
        if not os.path.exists(backup):
            with zipfile.ZipFile(backup, "w", zipfile.ZIP_DEFLATED) as z:
                for path, rel, _, _ in changed:
                    z.write(path, rel)
        for path, _, _, new in changed:
            with open(path, "w", encoding="utf-8", newline="") as fh:
                fh.write(new)
        print("\n%d개 파일을 바꿨습니다. 원본: venue_rename_backup.zip" % len(changed))
    else:
        print("\n미리보기입니다. 적용하려면 --apply 를 붙여 실행하세요.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
