"""기술 트렌드를 모아 위젯이 읽을 JSON을 만든다.

    python collector/collect.py --out <GitHub Pages 브랜치를 꺼내 둔 폴더>

모델·유료 API를 부르지 않는다. 공개 페이지와 무료 공개 API만 읽는다.
한 출처가 실패해도 나머지로 만들고, 실패한 출처는 feed.json의 sources에 ok=false로 남긴다.
지어낸 숫자를 넣지 않는다: 원문에 없는 값은 비워 둔다.
"""

import argparse
import datetime as dt
import html
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from topics import TOPIC_NAMES, match_topics  # noqa: E402

KST = dt.timezone(dt.timedelta(hours=9))
UA = "trend-radar/1.0 (+https://github.com/didgmltmd/trend-radar)"
HISTORY_DAYS = 30
SERIES_DAYS = 14

GITHUB_TRENDING = [
    ("all", "https://github.com/trending?since=daily"),
    ("python", "https://github.com/trending/python?since=daily"),
    ("typescript", "https://github.com/trending/typescript?since=daily"),
    ("rust", "https://github.com/trending/rust?since=daily"),
]
RELEASE_REPOS = ["anthropics/claude-code", "openai/codex", "ollama/ollama", "tauri-apps/tauri"]
# 새 기술 발표를 놓치지 않으려고 더한 글 목록(RSS/Atom). 최근 FRESH_HOURS 안의 글만 쓴다.
FRESH_HOURS = 48
FEEDS = {
    "geeknews": [("GeekNews", "https://news.hada.io/rss/news")],
    # Lobsters 는 2026-12-10 뺐다: robots.txt 가 허용 목록 밖 봇을 전부 막고 ai-input=no 라서(주인 결정).
    "producthunt": [("Product Hunt", "https://www.producthunt.com/feed")],
    "announcements": [
        ("OpenAI", "https://openai.com/news/rss.xml"),
        ("Google DeepMind", "https://deepmind.google/blog/rss.xml"),
        ("Google 개발자 블로그", "https://developers.googleblog.com/feeds/posts/default"),
        ("GitHub 변경 기록", "https://github.blog/changelog/feed/"),
        ("Hugging Face 블로그", "https://huggingface.co/blog/feed.xml"),
        ("Simon Willison", "https://simonwillison.net/atom/everything/"),
    ],
}
SOURCE_LABELS = {
    "github": "GitHub Trending",
    "hackernews": "Hacker News",
    "hf-models": "Hugging Face 모델",
    "papers": "Hugging Face 논문",
    "releases": "주요 도구 릴리스",
    "geeknews": "GeekNews",
    "lobsters": "Lobsters",
    "producthunt": "Product Hunt",
    "announcements": "회사 공식 발표",
}
# 한 출처가 '지금 뜨는' 목록을 다 차지하지 않게 하는 출처별 무게와 최대 개수
HOT_WEIGHT = {"github": 1.0, "hackernews": 1.0, "hf-models": 0.85, "papers": 0.7}
HOT_PER_SOURCE = 4
HOT_TOTAL = 12


def fetch(url, accept="text/html", token=None, tries=3):
    headers = {"User-Agent": UA, "Accept": accept}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    last = None
    for i in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=30) as r:
                return r.read().decode("utf-8", "replace")
        except (urllib.error.URLError, TimeoutError) as e:
            last = e
            time.sleep(2 * (i + 1))
    raise RuntimeError(f"{url}: {last}")


def fetch_json(url, token=None):
    return json.loads(fetch(url, accept="application/json", token=token))


def to_int(s):
    s = re.sub(r"[^\d]", "", s or "")
    return int(s) if s else None


def clean(s):
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", s or ""))).strip()


def item(source, iid, title, url, subtitle="", value=None, metric="", tags=(), extra=None):
    d = {
        "id": f"{source}:{iid}",
        "source": source,
        "title": title,
        "subtitle": subtitle,
        "url": url,
        "value": value,
        "metric": metric,
        "topics": match_topics(title, subtitle, " ".join(tags)),
    }
    if extra:
        d.update(extra)
    return d


# ---------- 출처별 수집 ----------

def collect_github():
    seen = {}
    for lang, url in GITHUB_TRENDING:
        page = fetch(url)
        for row in page.split('<article class="Box-row">')[1:]:
            m = re.search(r'<h2 class="h3 lh-condensed">.*?href="/([^"/]+/[^"/]+)"', row, re.S)
            if not m:
                continue
            repo = m.group(1)
            desc = re.search(r'<p class="col-9[^"]*">(.*?)</p>', row, re.S)
            language = re.search(r'itemprop="programmingLanguage">([^<]+)<', row)
            stars = re.search(r'href="/' + re.escape(repo) + r'/stargazers"[^>]*>(.*?)</a>', row, re.S)
            today = re.search(r"([\d,]+) stars today", row)
            today_n = to_int(today.group(1)) if today else None
            prev = seen.get(repo)
            if prev and (prev["value"] or 0) >= (today_n or 0):
                prev["lists"].append(lang)
                continue
            lang_name = clean(language.group(1)) if language else ""
            seen[repo] = item(
                "github", repo, repo, f"https://github.com/{repo}",
                subtitle=clean(desc.group(1)) if desc else "",
                value=today_n,
                metric=f"오늘 +{today_n:,}★" if today_n is not None else "",
                tags=[lang_name],
                extra={
                    "language": lang_name,
                    "stars": to_int(clean(stars.group(1))) if stars else None,
                    "lists": (prev["lists"] if prev else []) + [lang],
                },
            )
    items = sorted(seen.values(), key=lambda x: -(x["value"] or 0))
    if not items:
        raise RuntimeError("트렌딩 페이지에서 저장소를 하나도 읽지 못함(페이지 구조가 바뀌었을 수 있음)")
    return items


def collect_hackernews():
    now = int(time.time())
    front = fetch_json("https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage=60")["hits"]
    show = fetch_json(
        "https://hn.algolia.com/api/v1/search_by_date?tags=show_hn"
        f"&numericFilters=created_at_i>{now - 36 * 3600},points>15&hitsPerPage=40"
    )["hits"]
    out = {}
    for h, kind in [(x, "front") for x in front] + [(x, "show") for x in show]:
        oid = h.get("objectID")
        if not oid or oid in out or not h.get("title"):
            continue
        pts = h.get("points") or 0
        hn_url = f"https://news.ycombinator.com/item?id={oid}"
        out[oid] = item(
            "hackernews", oid, h["title"], h.get("url") or hn_url,
            subtitle=re.sub(r"^https?://(www\.)?", "", (h.get("url") or "news.ycombinator.com")).split("/")[0],
            value=pts,
            metric=f"{pts:,}점 · 댓글 {h.get('num_comments') or 0:,}",
            extra={"discussUrl": hn_url, "comments": h.get("num_comments") or 0, "kind": kind,
                   "createdAt": h.get("created_at")},
        )
    return sorted(out.values(), key=lambda x: -(x["value"] or 0))


def collect_hf_models():
    rows = fetch_json("https://huggingface.co/api/models?sort=trendingScore&limit=40")
    out = []
    for r in rows:
        mid = r.get("id") or r.get("modelId")
        if not mid:
            continue
        task = r.get("pipeline_tag") or ""
        out.append(item(
            "hf-models", mid, mid, f"https://huggingface.co/{mid}",
            subtitle=task, value=r.get("trendingScore"),
            metric=f"좋아요 {r.get('likes', 0):,}",
            tags=[task] + list(r.get("tags") or []),
            extra={"likes": r.get("likes"), "downloads": r.get("downloads"), "createdAt": r.get("createdAt")},
        ))
    return out


def collect_papers():
    rows = fetch_json("https://huggingface.co/api/daily_papers?limit=40")
    out = []
    for r in rows:
        p = r.get("paper") or {}
        pid = p.get("id")
        if not pid:
            continue
        ups = p.get("upvotes") or 0
        summary = (p.get("summary") or r.get("summary") or "").strip()
        out.append(item(
            "papers", pid, r.get("title") or p.get("title") or pid, f"https://huggingface.co/papers/{pid}",
            subtitle=(summary[:180] + "…") if len(summary) > 180 else summary,
            value=ups, metric=f"추천 {ups:,}",
            extra={"githubRepo": p.get("githubRepo"), "publishedAt": p.get("publishedAt")},
        ))
    return sorted(out, key=lambda x: -(x["value"] or 0))


def collect_releases(token):
    out = []
    for repo in RELEASE_REPOS:
        r = fetch_json(f"https://api.github.com/repos/{repo}/releases/latest", token=token)
        out.append({
            "id": f"releases:{repo}",
            "source": "releases",
            "title": repo.split("/")[1],
            "subtitle": r.get("name") or r.get("tag_name") or "",
            "url": r.get("html_url") or f"https://github.com/{repo}/releases",
            "version": r.get("tag_name") or "",
            "publishedAt": r.get("published_at"),
            "value": None, "metric": "", "topics": [],
        })
    return sorted(out, key=lambda x: x.get("publishedAt") or "", reverse=True)


def parse_feed(xml_text):
    """RSS 2.0과 Atom을 모두 읽어 (제목, 링크, 요약, 날짜) 목록으로."""
    import xml.etree.ElementTree as ET
    from email.utils import parsedate_to_datetime

    root = ET.fromstring(xml_text.encode("utf-8"))
    out = []

    def local(tag):
        return tag.rsplit("}", 1)[-1]

    for el in root.iter():
        if local(el.tag) not in ("item", "entry"):
            continue
        d = {"title": "", "link": "", "summary": "", "date": None}
        for c in el:
            name = local(c.tag)
            if name == "title":
                d["title"] = clean(c.text or "")
            elif name == "link":
                href = c.get("href")
                if href and c.get("rel", "alternate") == "alternate":
                    d["link"] = href
                elif not href and c.text:
                    d["link"] = c.text.strip()
            elif name in ("description", "summary", "content") and not d["summary"]:
                d["summary"] = clean(c.text or "")
            elif name in ("pubDate", "published", "updated", "date") and d["date"] is None and c.text:
                t = c.text.strip()
                try:
                    d["date"] = dt.datetime.fromisoformat(t.replace("Z", "+00:00"))
                except ValueError:
                    try:
                        d["date"] = parsedate_to_datetime(t)
                    except (TypeError, ValueError):
                        pass
        if d["title"] and d["link"]:
            out.append(d)
    return out


def collect_feed_group(sid):
    now = dt.datetime.now(dt.timezone.utc)
    out, errors = [], []
    for name, url in FEEDS[sid]:
        try:
            rows = parse_feed(fetch(url, accept="application/rss+xml, application/atom+xml, text/xml"))
        except Exception as e:  # 묶음 안 한 곳이 실패해도 나머지는 쓴다
            errors.append(f"{name}: {e}")
            continue
        for r in rows:
            when = r["date"]
            if when is None or when.tzinfo is None or (now - when).total_seconds() > FRESH_HOURS * 3600:
                continue
            link = re.sub(r"[?&]utm_[^&]+", "", r["link"]).rstrip("?&")
            summary = r["summary"]
            out.append(item(
                sid, link, r["title"], link,
                subtitle=(summary[:400] + "…") if len(summary) > 400 else summary,
                value=None, metric=name,
                extra={"publisher": name, "publishedAt": when.astimezone(KST).isoformat(timespec="minutes")},
            ))
    if not out and errors:
        raise RuntimeError("; ".join(errors)[:300])
    out.sort(key=lambda x: x["publishedAt"], reverse=True)
    return out


# ---------- 기록과 추세 ----------

def load_history(out_dir, today):
    hist = {}
    d = out_dir / "history"
    if not d.exists():
        return hist
    cutoff = today - dt.timedelta(days=HISTORY_DAYS)
    for f in d.glob("*.json"):
        try:
            day = dt.date.fromisoformat(f.stem)
        except ValueError:
            continue
        if day < cutoff:
            f.unlink()  # 오래된 기록은 지운다(브랜치가 끝없이 커지지 않게)
            continue
        try:
            hist[day] = json.loads(f.read_text(encoding="utf-8"))
        except json.JSONDecodeError:
            continue
    return hist


def topic_counts(items):
    counts = {tid: 0 for tid in TOPIC_NAMES}
    for it in items:
        for t in it["topics"]:
            counts[t] += 1
    return counts


def build_topics(hist, today, today_counts, today_items):
    days = [today - dt.timedelta(days=i) for i in range(SERIES_DAYS - 1, -1, -1)]
    known = [d for d in days if d in hist or d == today]
    out = []
    for tid, name in TOPIC_NAMES.items():
        series = []
        for d in known:
            c = today_counts if d == today else hist[d].get("topicCounts", {})
            series.append({"date": d.isoformat(), "value": c.get(tid, 0)})
        prev = [p["value"] for p in series[:-1]]
        avg = (sum(prev) / len(prev)) if prev else None
        examples = [it["title"] for it in today_items if tid in it["topics"]][:3]
        out.append({
            "id": tid, "name": name, "today": today_counts.get(tid, 0),
            "average": round(avg, 1) if avg is not None else None,
            "change": round(today_counts.get(tid, 0) - avg, 1) if avg is not None else None,
            "series": series, "examples": examples,
        })
    out.sort(key=lambda t: (-(t["change"] or 0), -t["today"]))
    return out


def first_seen(hist, iid, today):
    days = sorted(d for d, h in hist.items() if iid in h.get("itemIds", []))
    return (days[0] if days else today).isoformat()


def streak(hist, iid, today):
    n, d = 1, today - dt.timedelta(days=1)
    while d in hist and iid in hist[d].get("itemIds", []):
        n += 1
        d -= dt.timedelta(days=1)
    return n


def build_hot(lists, hist, today):
    have_history = any(d < today for d in hist)
    pool = []
    for src, items in lists.items():
        if src not in HOT_WEIGHT or not items:
            continue
        top = max((x["value"] or 0) for x in items) or 1
        for x in items[:HOT_PER_SOURCE * 3]:
            score = HOT_WEIGHT[src] * (x["value"] or 0) / top
            pool.append((score, x))
    pool.sort(key=lambda p: -p[0])
    out, per = [], {}
    for score, x in pool:
        if per.get(x["source"], 0) >= HOT_PER_SOURCE:
            continue
        per[x["source"]] = per.get(x["source"], 0) + 1
        fs = first_seen(hist, x["id"], today)
        out.append({**x, "score": round(score, 3), "firstSeen": fs, "streakDays": streak(hist, x["id"], today),
                    "isNew": have_history and fs == today.isoformat()})
        if len(out) >= HOT_TOTAL:
            break
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    token = os.environ.get("GITHUB_TOKEN")

    now = dt.datetime.now(KST)
    today = now.date()
    lists, sources = {}, []
    jobs = [
        ("github", collect_github), ("hackernews", collect_hackernews), ("hf-models", collect_hf_models),
        ("papers", collect_papers), ("releases", lambda: collect_releases(token)),
    ] + [(sid, (lambda sid=sid: collect_feed_group(sid))) for sid in FEEDS]
    for sid, fn in jobs:
        try:
            lists[sid] = fn()
            sources.append({"id": sid, "name": SOURCE_LABELS[sid], "ok": True, "count": len(lists[sid])})
        except Exception as e:  # 한 출처의 실패가 전체를 멈추지 않게
            lists[sid] = []
            sources.append({"id": sid, "name": SOURCE_LABELS[sid], "ok": False, "count": 0, "error": str(e)[:300]})
            print(f"[실패] {sid}: {e}", file=sys.stderr)

    if not any(s["ok"] for s in sources if s["id"] != "releases"):
        print("모든 출처가 실패해서 이전 feed.json을 그대로 둔다", file=sys.stderr)
        return 1

    hist = load_history(out_dir, today)
    trend_items = [x for sid in ("github", "hackernews", "hf-models", "papers", *FEEDS) for x in lists[sid]]
    counts = topic_counts(trend_items)

    # 오늘 기록은 하루에 여러 번 덮어쓴다. 출처가 실패한 회차는 그 출처를 이전 값으로 둔다.
    prev_today = hist.get(today, {})
    snapshot = {
        "date": today.isoformat(),
        "updatedAt": now.isoformat(timespec="seconds"),
        "topicCounts": counts,
        "itemIds": sorted({x["id"] for x in trend_items} | set(prev_today.get("itemIds", []))),
    }
    if not all(s["ok"] for s in sources if s["id"] != "releases") and prev_today:
        snapshot["topicCounts"] = {k: max(v, prev_today.get("topicCounts", {}).get(k, 0)) for k, v in counts.items()}
    (out_dir / "history").mkdir(exist_ok=True)
    (out_dir / "history" / f"{today.isoformat()}.json").write_text(
        json.dumps(snapshot, ensure_ascii=False, indent=1), encoding="utf-8")
    hist[today] = snapshot

    feed = {
        "version": 1,
        "generatedAt": now.isoformat(timespec="seconds"),
        "date": today.isoformat(),
        "historyDays": len([d for d in hist if d <= today]),
        "sources": sources,
        "hot": build_hot(lists, hist, today),
        "topics": build_topics(hist, today, snapshot["topicCounts"], trend_items),
        "github": lists["github"][:25],
        "hackernews": lists["hackernews"][:25],
        "hfModels": lists["hf-models"][:20],
        "papers": lists["papers"][:15],
        "releases": lists["releases"],
        # 새로 나온 것: 기사·발표 글을 최신순으로(점수가 없는 출처라 '지금 뜨는' 순위와 따로 둔다)
        "fresh": sorted((x for sid in FEEDS for x in lists[sid]), key=lambda x: x["publishedAt"], reverse=True)[:40],
    }
    (out_dir / "feed.json").write_text(json.dumps(feed, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"feed.json: 지금 뜨는 {len(feed['hot'])}개, 출처 "
          + ", ".join(f"{s['id']}={'ok' if s['ok'] else '실패'}({s['count']})" for s in sources))
    return 0


if __name__ == "__main__":
    sys.exit(main())
