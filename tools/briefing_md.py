"""브리핑 JSON(앱이 읽는 모양)을 사람이 읽기 좋은 마크다운으로 바꾼다. 표준 라이브러리만 쓴다.

tools/tick.py 가 올라간 브리핑을 보관함에 사본으로 남길 때, tools/briefing_api.py 가 결과를 미리 볼 때 쓴다.
형식은 보관함 브리핑(tools/publish_briefing.py 가 읽던 형식)과 같게 둔다. 그래서 이 마크다운을
publish_briefing.parse 에 다시 넣어도 같은 항목이 나온다(메모 줄만 빠진다).
"""

MARKER_PREFIX = "<!-- briefing_api:"   # 이 줄이 있으면 우리가 쓴 사본(다시 써도 된다)
MARKER = MARKER_PREFIX + " Claude API로 만든 브리핑의 사본. 원본은 GitHub Pages briefing/{date}.json -->"


def _cell(s):
    return str(s or "").replace("|", "\\|").replace("\n", " ").strip()


def _one_line(s):
    return " ".join(str(s or "").split())


def _has_hangul(s):
    return any("가" <= ch <= "힣" for ch in s)


def render(b):
    """Briefing dict → 마크다운 문자열."""
    date = b.get("date") or ""
    out = [f"# {_one_line(b.get('title'))}", MARKER.format(date=date), ""]

    out += ["## 오늘의 세 줄"]
    for i, line in enumerate(b.get("headline") or [], 1):
        out.append(f"{i}. {_one_line(line)}")
    out.append("")

    out += ["## 바로 써 볼 만함", ""]
    for p in b.get("tryNow") or []:
        head = _one_line(p.get("name"))
        if _one_line(p.get("summary")):
            head += f" — {_one_line(p.get('summary'))}"
        out.append(f"### {head}")
        if _one_line(p.get("what")):
            out.append(f"- 무엇: {_one_line(p.get('what'))}")
        try_it = _one_line(p.get("tryIt"))
        if try_it:  # 앱과 같은 기준: 한글이 있으면 문장, 없으면 명령
            out.append(f"- 해 보기: {try_it if _has_hangul(try_it) else f'`{try_it}`'}")
        if _one_line(p.get("note")):
            out.append(f"- 메모: {_one_line(p.get('note'))}")
        for url in p.get("links") or []:
            out.append(f"- 링크: {url}")
        out.append("")

    for title, key in (("지켜볼 만함", "watch"), ("참고", "reference")):
        out += [f"## {title}"]
        for n in b.get(key) or []:
            links = " ".join(f"[{u}]" for u in n.get("links") or [])
            out.append(f"- **{_one_line(n.get('name'))}** — {_one_line(n.get('text'))} {links}".rstrip())
        out.append("")

    rows = b.get("trending") or []
    if rows:
        out += ["## GitHub Trending 눈여겨볼 저장소",
                "| 저장소 | 한 줄 설명 | 언어 | 오늘 늘어난 스타 |", "|---|---|---|---|"]
        for r in rows:
            out.append(f"| {_cell(r.get('repo'))} | {_cell(r.get('summary'))} | {_cell(r.get('language'))} "
                       f"| {_cell(r.get('starsToday'))} |")
        out.append("")

    out += ["## 확인 못 한 출처"]
    for u in b.get("unchecked") or ["없음"]:
        out.append(f"- {_one_line(u)}")
    out.append("")
    return "\n".join(out)
