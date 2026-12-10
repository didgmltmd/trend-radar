"""links v0 — 모델 없이 '같은 소식'을 잇는다. 파이썬 표준 라이브러리만 쓴다.

하는 일(차례대로)
  1. 대표 열쇠: 주소를 견줄 수 있는 꼴로 고치고(canon_url), 주소 꼴에서 저장소·릴리스·논문 번호·모델 같은
     대표 열쇠를 뽑는다(KEY_RULES 표). 출처마다 항목 id 가 곧 열쇠인 경우는 SOURCE_POLICY 표가 정한다.
  2. 글자 겹침: 제목을 정규화해 글자 n-그램 TF-IDF 코사인을 잰다. 문자 체계가 다른 제목끼리(한국어 ↔ 영어)는
     두 제목의 로마자·숫자 부분만 견주고, 한쪽이 다른 쪽에 충분히 들어 있는지(포함 몫)를 함께 본다.
  3. 시간 창: 글자 겹침은 첫 수집 시각 차가 창(기본 72시간) 안일 때만 쓴다. 열쇠가 같은 것은 창과 무관하다.
  4. 묶기: 열쇠가 같은 것부터 잇고(union-find), 글자 겹침은 두 덩어리가 서로에게 1등이고 2등과 격차가 있을 때만
     잇는다. 한 묶음에 같은 출처의 서로 다른 글 둘이 생기는 연결은 버린다(사슬 오류 막기).
  4-1. 번역 다리(선택): 한국어 제목을 영어로 옮긴 글(translations, 번역은 이 모듈 밖에서 한다)을 받으면, 옮긴 항목과
     다른 출처 항목 사이를 낱말 BM25(두 방향 평균)로 재서 문턱 이상이면 잇는다. 옮긴 글은 영어라 같은 문자 체계끼리
     견준다. 문턱은 조정 구간에서 정밀도 0.95 로 고른 값이다(Config.bridge_thr).
     Config.text_kinds 로 제목 글자만으로 잇는 종류('title', 'title-x')를 끌 수 있다(그림자 운행은 둘 다 끈다).
  5. 내보내기: links.json(schema 1). 크기 상한을 넘으면 토막 → 오래된 묶음 순으로 덜어 낸다.
  6. 수집기 입구: collector_step() 이 기억 파일(links-memory.json)을 읽고 고쳐 쓰고 links.json 을 쓴다.

고정 규칙: 특정 사이트·특정 사례를 가르는 if 문을 두지 않는다. 사이트에 딸린 것은 아래 세 표(HOST_ALIASES,
KEY_RULES, SOURCE_POLICY)의 줄로만 적는다. 문턱은 Config 한 곳에 있다.
"""
import collections
import dataclasses
import datetime as dt
import json
import math
import os
import re
import unicodedata
from urllib.parse import parse_qsl, quote, unquote, urlsplit

SCHEMA = 1                 # links.json 모양 판 번호. 칸을 지우거나 뜻을 바꿀 때만 올린다(칸을 더하는 것은 그대로).
METHOD = "links-v0"        # 잇는 방법 이름. 모델이 들어오면 이 값과 rev 만 바뀌고 모양은 그대로다.
METHOD_REV = 2             # 2: 번역 다리 단계와 text_kinds 스위치를 더함(모양은 그대로, method 에 칸만 더함)
MAX_BYTES = 512_000        # links.json 크기 상한. GitHub Contents API 는 1MB 를 넘는 파일의 내용을 비워 돌려준다.
MEMORY_MAX_BYTES = 900_000  # 기억 파일 상한(같은 이유).


# ════════════════════════════════════════════════════════════════ 1. 주소와 대표 열쇠

# 호스트 앞에 붙어도 같은 문서인 머리말
HOST_PREFIXES = ("www.", "m.", "mobile.")
# 같은 곳의 다른 이름(왼쪽을 오른쪽으로 읽는다)
HOST_ALIASES = {"twitter.com": "x.com"}
# 문서 내용과 무관한 추적 매개변수: 이름이 이 머리말로 시작하거나 이 이름과 같으면 지운다
TRACKING_PREFIXES = ("utm_",)
TRACKING_NAMES = frozenset((
    "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "yclid", "igshid", "mc_cid", "mc_eid",
    "_hsenc", "_hsmi", "mkt_tok", "ref", "ref_src", "ref_url", "si",
))
DEFAULT_DOC = re.compile(r"/(?:index|default)\.(?:html?|php|aspx?)$", re.I)


def _split(url):
    try:
        p = urlsplit((url or "").strip())
        host = (p.hostname or "").lower().rstrip(".")
    except ValueError:
        return None
    if not host or p.scheme not in ("http", "https"):
        return None
    changed = True
    while changed:
        changed = False
        for pre in HOST_PREFIXES:
            if host.startswith(pre) and host.count(".") >= 2:
                host, changed = host[len(pre):], True
    host = HOST_ALIASES.get(host, host)
    path = quote(unquote(p.path), safe="/:@!$&'()*+,;=~-._")   # %xx 표기를 한 가지로
    path = re.sub(r"/{2,}", "/", path)
    path = DEFAULT_DOC.sub("", path)
    path = path.rstrip("/")
    query = sorted((k, v) for k, v in parse_qsl(p.query.rstrip("/"), keep_blank_values=True)
                   if not (k.lower() in TRACKING_NAMES or k.lower().startswith(TRACKING_PREFIXES)))
    # 조각(#…)은 지우지 않는다: 한 쪽에 글 여러 개가 조각으로 나뉜 곳이 실제로 있다(개발 일지 등).
    # 글자 강조용 조각(:~:text=…)만 뗀다.
    frag = p.fragment.split(":~:", 1)[0]
    return host, path, query, frag


def canon_url(url):
    """주소 → 견줄 수 있는 꼴(스킴·머리말·끝 빗금·기본 문서·추적 매개변수 제거). 못 읽으면 None."""
    s = _split(url)
    if s is None:
        return None
    host, path, query, frag = s
    out = host + path
    if query:
        out += "?" + "&".join(f"{k}={v}" if v else k for k, v in query)
    if frag:
        out += "#" + frag
    return out


@dataclasses.dataclass(frozen=True)
class KeyRule:
    """주소 꼴 → 대표 열쇠. 표의 위에서부터 보고 처음 맞는 줄을 쓴다."""
    kind: str                 # 열쇠 종류(links.json 의 via 로 나간다)
    hosts: tuple              # 이 호스트일 때만
    path: str                 # 경로 정규식(이름 붙은 묶음이 fmt 에 들어간다)
    fmt: str                  # 열쇠 값 꼴
    query: str = ""           # 값이 경로가 아니라 이 매개변수에 있을 때


_SEG = r"[^/]+"
_ARXIV_ID = r"(?P<id>\d{4}\.\d{4,5}|[a-z-]+(?:\.[a-z]{2})?/\d{7})"
KEY_RULES = (
    # GitHub: 릴리스 한 판 / 저장소 첫 화면(가지 보기 포함). 그 밖의 하위 쪽은 대표 열쇠가 없다(주소 일치로만).
    KeyRule("release", ("github.com",), rf"^/(?P<o>{_SEG})/(?P<r>{_SEG})/releases/tag/(?P<t>{_SEG})$", "{o}/{r}@{t}"),
    KeyRule("repo", ("github.com",), rf"^/(?P<o>{_SEG})/(?P<r>{_SEG}?)(?:\.git)?(?:/tree/{_SEG})?$", "{o}/{r}"),
    # 논문: arXiv 번호(판 번호·.pdf 꼬리 제거). 같은 번호를 쓰는 다른 화면도 같은 논문이다.
    KeyRule("arxiv", ("arxiv.org", "alphaxiv.org"), rf"^/(?:abs|pdf|html|overview)/{_ARXIV_ID}(?:v\d+)?(?:\.pdf)?$", "{id}"),
    KeyRule("arxiv", ("huggingface.co",), rf"^/papers/{_ARXIV_ID}$", "{id}"),
    # Hugging Face: 데이터셋·스페이스·모델 첫 화면
    KeyRule("hfdata", ("huggingface.co",), rf"^/datasets/(?P<o>{_SEG})/(?P<m>{_SEG})$", "{o}/{m}"),
    KeyRule("hfspace", ("huggingface.co",), rf"^/spaces/(?P<o>{_SEG})/(?P<m>{_SEG})$", "{o}/{m}"),
    KeyRule("hf", ("huggingface.co",), rf"^/(?P<o>{_SEG})/(?P<m>{_SEG})$", "{o}/{m}"),
    # 토론 글·영상: 값이 매개변수에 있거나, 줄인 주소의 경로에 있다
    KeyRule("hn", ("news.ycombinator.com",), r"^/item$", "{q}", query="id"),
    KeyRule("video", ("youtube.com",), r"^/watch$", "{q}", query="v"),
    KeyRule("video", ("youtu.be",), rf"^/(?P<q>{_SEG})$", "{q}"),
)
_KEY_RULES_C = tuple((r, re.compile(r.path, re.I)) for r in KEY_RULES)
_CASELESS_KINDS = frozenset(("release", "repo", "hf", "hfdata", "hfspace", "arxiv"))   # 대소문자를 가리지 않는 열쇠


def url_keys(url):
    """주소 하나 → [(열쇠, 종류)]. 주소 일치 열쇠(u:)와, 표에 맞으면 대표 열쇠 하나.
    경로도 매개변수도 없는 첫 화면 주소는 'site:' 로 따로 표시한다(같은 글의 근거로 약하다)."""
    s = _split(url)
    if s is None:
        return []
    host, path, query, frag = s
    bare = not path and not query and not frag
    out = [(("site:" if bare else "u:") + canon_url(url), "site" if bare else "url")]
    for rule, rx in _KEY_RULES_C:
        if host not in rule.hosts:
            continue
        m = rx.match(path)
        if not m:
            continue
        g = m.groupdict()
        if rule.query:
            g["q"] = dict(query).get(rule.query, "")
        if not all(g.values()):
            continue
        value = rule.fmt.format(**g)
        out.append((f"{rule.kind}:" + (value.lower() if rule.kind in _CASELESS_KINDS else value), rule.kind))
        break
    return out


@dataclasses.dataclass(frozen=True)
class SourcePolicy:
    """출처별 입력 정책. 새 출처는 여기 한 줄을 더한다(줄이 없으면 DEFAULT_POLICY: 주소·열쇠로만 잇는다)."""
    kind: str = "article"        # article = 글(같은 소식이 여러 곳에 뜬다) / thing = 저장소·모델·논문·제품 같은 물건
    id_key: str = ""             # 항목 id 의 뒷부분이 곧 대표 열쇠일 때 그 종류
    text_fields: tuple = ("title",)   # 글자 겹침에 쓰는 칸. 본문·요약은 v0 에서 어느 출처도 쓰지 않는다
    text_link: bool = False      # 글자 겹침만으로 이어도 되는가
    model_input: bool = True     # (v0 는 모델을 쓰지 않는다) 다음 단계에서 이 출처의 글을 모델에 넣어도 되는가
    url_fields: tuple = ("url", "discussUrl", "origUrl")   # 대표 열쇠를 뽑는 주소 칸
    note: str = ""


DEFAULT_POLICY = SourcePolicy(note="정책 줄이 없는 출처: 주소·열쇠로만 잇는다")
SOURCE_POLICY = {
    "hackernews": SourcePolicy("article", "hn", ("title",), True, True,
                               note="부제는 도메인 이름이라 글이 아니다"),
    "lobsters": SourcePolicy("article", "", ("title",), True, False,
                             note="robots: ai-input=no, search=yes → 제목만 글자 겹침에 쓰고 본문·설명은 쓰지 않는다. 모델 입력 금지"),
    "geeknews": SourcePolicy("article", "", ("title",), True, True,
                             note="robots: ai-train=no, ai-input=yes. 부제(긴 한국어 요약)는 쓰지 않는다. 주소는 자기 쪽 글 주소다"),
    "announcements": SourcePolicy("article", "", ("title",), True, True),
    "producthunt": SourcePolicy("thing", "", ("title",), False, True, note="주소가 자기 쪽 제품 화면이다"),
    "github": SourcePolicy("thing", "repo", ("title",), False, True),
    "hf-models": SourcePolicy("thing", "hf", ("title",), False, True),
    "papers": SourcePolicy("thing", "arxiv", ("title",), False, True,
                           note="githubRepo 는 열쇠로 쓰지 않는다(논문 두 편이 같은 저장소를 단 사례가 있다)"),
    "releases": SourcePolicy("thing", "", ("title",), False, True,
                             note="id 는 저장소 이름이라 판마다 같다 → 주소의 릴리스 열쇠만 쓴다"),
}


def policy_of(source):
    return SOURCE_POLICY.get(source, DEFAULT_POLICY)


def item_keys(item):
    """항목 → {열쇠: 종류}. 열쇠가 하나라도 같으면 같은 대상이다('site:' 열쇠만 예외로 제목 확인을 거친다)."""
    pol = policy_of(item.get("source") or "")
    keys = {}
    if pol.id_key:
        tail = (item.get("id") or "").split(":", 1)[-1].strip()
        if tail:
            keys[f"{pol.id_key}:" + (tail.lower() if pol.id_key in _CASELESS_KINDS else tail)] = pol.id_key
    for f in pol.url_fields:
        for k, kind in url_keys(item.get(f) or ""):
            keys.setdefault(k, kind)
    return keys


# ════════════════════════════════════════════════════════════════ 2. 제목 정규화와 글자 n-그램

_TAIL_TAG = re.compile(r"\s*(?:\[[^\]\[]{1,12}\]|\((?:19|20)\d\d\))\s*$")   # 끝의 [pdf] [video] (2019)
_LATIN_RUN = re.compile(r"[0-9a-z]+")


def norm_title(s):
    """제목 → 소문자·기호 없는 낱말 열. 끝에 붙은 형식 꼬리표([pdf], (2019))는 뗀다."""
    s = unicodedata.normalize("NFKC", s or "")
    prev = None
    while prev != s:
        prev, s = s, _TAIL_TAG.sub("", s)
    s = s.casefold()
    s = "".join(ch if (ch.isalnum() or ch.isspace()) else " " for ch in s)
    return " ".join(s.split())


def _is_latin(ch):
    return ch.isascii() or (ch.isalpha() and ord(ch) < 0x250)


def script_of(normed):
    """정규화한 제목의 문자 체계: 로마자·숫자가 아닌 글자가 열에 하나를 넘으면 'other', 아니면 'latin'."""
    letters = [ch for ch in normed if not ch.isspace()]
    other = sum(1 for ch in letters if not _is_latin(ch))
    return "other" if other * 10 > len(letters) else "latin"


def latin_part(normed):
    """정규화한 제목에서 로마자·숫자 조각만(문자 체계가 다른 제목과 견줄 때 쓴다). 'deno의 몰락' → 'deno'."""
    return " ".join(_LATIN_RUN.findall(normed))


def char_ngrams(normed, ns=(2, 3, 4)):
    """낱말 경계 안 글자 n-그램(낱말 앞뒤에 빈칸을 붙여 자른다)."""
    out = []
    for w in normed.split(" "):
        if not w:
            continue
        w = " " + w + " "
        for n in ns:
            if len(w) >= n:
                out += [w[i:i + n] for i in range(len(w) - n + 1)]
    return out


class Tfidf:
    """글자 n-그램 TF-IDF. fit 한 문서들의 IDF 만 쓴다."""

    def __init__(self, ns=(2, 3, 4)):
        self.ns = tuple(ns)
        self.n_docs = 0
        self.df = collections.Counter()

    def fit(self, normed_texts):
        for t in normed_texts:
            self.df.update(set(char_ngrams(t, self.ns)))
            self.n_docs += 1
        return self

    def idf(self, g):
        return math.log((1 + self.n_docs) / (1 + self.df.get(g, 0))) + 1

    def vector(self, normed):
        """→ 단위 벡터 {그램: 무게}. 빈 글이면 {}."""
        c = collections.Counter(char_ngrams(normed, self.ns))
        v = {g: (1 + math.log(n)) * self.idf(g) for g, n in c.items()}
        norm = math.sqrt(sum(x * x for x in v.values()))
        return {g: x / norm for g, x in v.items()} if norm else {}


def cosine(a, b):
    if len(a) > len(b):
        a, b = b, a
    return sum(w * b[g] for g, w in a.items() if g in b)


# ════════════════════════════════════════════════════════════════ 3. 설정

@dataclasses.dataclass(frozen=True)
class Config:
    ngrams: tuple = (2, 3, 4)
    text_window_hours: float = 72.0    # 글자 겹침으로 잇는 두 항목의 첫 수집 시각 차 상한
    thr_same: float = 0.75             # 문자 체계가 같은 제목끼리의 코사인 문턱
    thr_cross: float = 0.25            # 문자 체계가 다른 제목끼리: 로마자·숫자 부분의 코사인 문턱
    thr_contain: float = 0.50          # 문자 체계가 다를 때: 한쪽의 로마자·숫자 부분이 다른 쪽에 이만큼은 들어 있어야 한다
    margin: float = 0.90               # 2등 후보 점수가 1등 × 이 값 이하일 때만 잇는다(짝이 분명히 하나일 때만)
    min_cross_chars: int = 2           # 문자 체계가 다를 때 두 제목이 함께 가진 로마자·숫자 낱말의 글자 수 하한
    thr_site: float = 0.30             # 첫 화면 주소가 같을 때 함께 요구하는 제목 코사인
    min_tokens: int = 2                # 글자 겹침에 쓰려면 제목 낱말이 이만큼은 있어야 한다
    text_kinds: tuple = ("title", "title-x")   # 제목 글자만으로 잇는 종류. 빈 묶음이면 글자 겹침 단계를 건너뛴다
    # 번역 다리: 낱말 BM25(k1·b) 두 방향 평균 점수가 문턱 이상이고 두 항목의 시각 차가 창 안이면 잇는다.
    # 21.17 은 조정용 A 구간(12-03~05)에서 '주소 규칙 → 번역 다리 BM25 [제목]'의 정밀도 0.95 문턱으로 고른 값이다
    # (B 구간 12-06~08 에서 정밀도 0.973, 한↔영 64/64). 창 96시간도 그 측정과 같다. IDF 는 기억 전체에서 센다.
    bridge_thr: float = 21.17
    bridge_window_hours: float = 96.0
    bm25_k1: float = 1.2
    bm25_b: float = 0.75


DEFAULT_CONFIG = Config()
# 그림자 운행 설정: 주소·열쇠 연결 + 번역 다리만. 제목 글자만으로 잇는 연결(한↔영 'title-x', 같은 문자 체계 'title')은 끈다.
SHADOW_CONFIG = Config(text_kinds=())


# ════════════════════════════════════════════════════════════════ 3-1. 번역 다리(낱말 BM25)

_HANGUL = re.compile(r"[가-힣]")


def needs_translation(item):
    """제목에 한글이 있고 그 출처의 글을 모델에 넣어도 되면 → True(번역 다리 대상)."""
    return bool(_HANGUL.search(item.get("title") or "")) and policy_of(item.get("source") or "").model_input


def word_tokens(s):
    """낱말 BM25 용 낱말: 로마자·숫자 낱말(점·더하기·샵으로 이은 것 포함) + 한글은 두 글자 조각. 측정 때와 같은 규칙."""
    s = unicodedata.normalize("NFKC", s or "").lower()
    out = re.findall(r"[a-z0-9]+(?:[.+#][a-z0-9]+)*", s)
    for run in re.findall(r"[가-힣]+", s):
        out += [run[i:i + 2] for i in range(len(run) - 1)] if len(run) > 1 else [run]
    return out


class BM25:
    """낱말 BM25(측정 때 쓴 것과 같은 식). fit 한 글들이 곧 문서이고, score(q, d) 는 글 q 를 질의로 문서 d 를 잰 값."""

    def __init__(self, k1=1.2, b=0.75):
        self.k1, self.b = k1, b

    def fit(self, texts):
        self.tf = [collections.Counter(word_tokens(t)) for t in texts]
        self.len = [sum(c.values()) for c in self.tf]
        self.avg = (sum(self.len) / len(self.len)) if self.len else 1.0
        self.avg = self.avg or 1.0
        df = collections.Counter()
        for c in self.tf:
            df.update(c.keys())
        n = len(texts)
        self.idf = {w: math.log(1 + (n - c + 0.5) / (c + 0.5)) for w, c in df.items()}
        self.inv = collections.defaultdict(list)
        for i, c in enumerate(self.tf):
            for w in c:
                self.inv[w].append(i)
        return self

    def score(self, q, d):
        """문서 q 의 낱말(겹침 없이)로 문서 d 를 잰 점수."""
        tf, k1, b = self.tf[d], self.k1, self.b
        norm = k1 * (1 - b + b * self.len[d] / self.avg)
        return sum(self.idf[w] * f * (k1 + 1) / (f + norm) for w in self.tf[q] if (f := tf.get(w)))

    def neighbors(self, q):
        """문서 q 와 낱말을 하나라도 나누는 문서 번호들."""
        return {d for w in self.tf[q] for d in self.inv.get(w, ())}


def bridge_candidates(items, docs, translations, cfg=DEFAULT_CONFIG):
    """번역 다리 후보 [(점수, i, j)] (i < j, 점수 ≥ 문턱, 점수 내림차순).
    한쪽 이상이 번역된 항목이고, 출처가 다르고, 두 출처 모두 모델 입력이 허용되고(정밀도를 잰 범위), 시각 차가 창 안인 쌍.
    번역된 항목의 글은 옮긴 영어 제목, 나머지는 원제목이다."""
    if not translations:
        return []
    texts = [translations.get(d.id) or (it.get("title") or "").strip() for it, d in zip(items, docs)]
    bm = BM25(cfg.bm25_k1, cfg.bm25_b).fit(texts)
    out = {}
    for i, d in enumerate(docs):
        if d.id not in translations or not d.pol.model_input or d.time is None:
            continue
        for j in bm.neighbors(i):
            e = docs[j]
            if j == i or e.source == d.source or not e.pol.model_input or not _within(d, e, cfg.bridge_window_hours):
                continue
            key = (min(i, j), max(i, j))
            if key in out:
                continue
            s = (bm.score(i, j) + bm.score(j, i)) / 2
            if s >= cfg.bridge_thr:
                out[key] = s
    return sorted(((s, i, j) for (i, j), s in out.items()), key=lambda x: (-x[0], x[1], x[2]))


# ════════════════════════════════════════════════════════════════ 4. 잇기

def parse_time(s):
    """ISO 시각 글 → UTC 초. 날짜만 있으면 그날 낮 12시(한국 시각)로 본다. 못 읽으면 None."""
    if not s:
        return None
    s = str(s).strip()
    try:
        if len(s) == 10:
            d = dt.datetime.fromisoformat(s + "T12:00:00+09:00")
        else:
            d = dt.datetime.fromisoformat(s.replace("Z", "+00:00"))
    except ValueError:
        return None
    if d.tzinfo is None:
        d = d.replace(tzinfo=dt.timezone.utc)
    return d.timestamp()


def item_time(item):
    """잇기에 쓰는 시각: 수집기가 처음 본 때(firstSeen). 없으면 출처가 준 시각."""
    for f in ("firstSeen", "publishedAt", "createdAt"):
        t = parse_time(item.get(f))
        if t is not None:
            return t
    return None


def origin_time(item):
    """출처가 준 시각(올라온 때). 대표를 고를 때 첫 수집 시각이 같은 항목끼리의 차례를 정하는 데만 쓴다."""
    for f in ("publishedAt", "createdAt"):
        t = parse_time(item.get(f))
        if t is not None:
            return t
    return math.inf


class _Doc:
    __slots__ = ("id", "source", "pol", "time", "keys", "normed", "script", "full", "lat", "lat_words", "n_tokens")


class UnionFind:
    def __init__(self, n):
        self.p = list(range(n))

    def find(self, x):
        p = self.p
        while p[x] != x:
            p[x] = p[p[x]]
            x = p[x]
        return x

    def union(self, a, b):
        ra, rb = self.find(a), self.find(b)
        if ra == rb:
            return ra
        if rb < ra:
            ra, rb = rb, ra
        self.p[rb] = ra
        return ra


def prepare(items, cfg=DEFAULT_CONFIG, tfidf=None):
    """항목 목록 → (문서 목록, TF-IDF). IDF 는 넘겨받은 것이 없으면 이 목록에서 센다."""
    docs = []
    for it in items:
        d = _Doc()
        d.id, d.source = it["id"], it.get("source") or it["id"].split(":", 1)[0]
        d.pol = policy_of(d.source)
        d.time = item_time(it)
        d.keys = item_keys(it)
        d.normed = norm_title(" ".join((it.get(f) or "") for f in d.pol.text_fields))
        d.script = script_of(d.normed)
        d.n_tokens = len(d.normed.split())
        docs.append(d)
    if tfidf is None:
        tfidf = Tfidf(cfg.ngrams).fit(d.normed for d in docs if d.normed)
    for d in docs:
        d.full = tfidf.vector(d.normed)
        lp = latin_part(d.normed)
        d.lat_words = frozenset(lp.split())
        d.lat = d.full if d.script == "latin" else tfidf.vector(lp)
    return docs, tfidf


def _within(a, b, hours):
    return a.time is not None and b.time is not None and abs(a.time - b.time) <= hours * 3600


def containment(a, b):
    """두 단위 벡터에서, 한쪽의 무게 가운데 다른 쪽에도 있는 그램이 차지하는 몫 → 둘 중 큰 값.
    번역한 제목은 이름을 로마자 그대로 두므로 한국어 제목의 로마자 부분이 영어 제목에 거의 다 들어 있고(값 ≈ 1),
    이름 하나만 우연히 겹친 두 글은 어느 쪽에서 봐도 일부만 겹친다."""
    in_a = sum(w * w for g, w in a.items() if g in b)
    in_b = sum(w * w for g, w in b.items() if g in a)
    return max(in_a, in_b)


def text_score(a, b, cfg=DEFAULT_CONFIG):
    """두 문서의 글자 겹침 → (점수, 근거 종류, 포함 몫). 문자 체계가 같으면 제목 전체('title'),
    다르면 로마자·숫자 부분만('title-x') 견준다. 문자 체계가 다른데 함께 가진 낱말이 너무 짧으면 점수 0."""
    if a.script == b.script:
        return cosine(a.full, b.full), "title", 1.0
    if sum(len(w) for w in a.lat_words & b.lat_words) < cfg.min_cross_chars:
        return 0.0, "title-x", 0.0
    return cosine(a.lat, b.lat), "title-x", containment(a.lat, b.lat)


def text_candidates(docs, cfg=DEFAULT_CONFIG, floor=None):
    """글자 겹침 후보 쌍 [(점수, i, j, 종류, 포함 몫)] (i < j). 다른 출처·둘 다 글자 겹침 허용·시간 창 안인 쌍만.
    역색인으로 그램을 하나라도 나누는 쌍만 계산한다. floor 미만은 버린다."""
    if floor is None:
        floor = min(cfg.thr_same, cfg.thr_cross)
    full = {"latin": collections.defaultdict(list), "other": collections.defaultdict(list)}   # 제목 전체 색인
    lat = {"latin": full["latin"], "other": collections.defaultdict(list)}                    # 로마자·숫자 부분 색인
    out = []
    for i, a in enumerate(docs):
        if not (a.pol.text_link and a.time is not None and a.full):
            continue
        other = "other" if a.script == "latin" else "latin"
        for vec, index, kind in ((a.full, full[a.script], "title"), (a.lat, lat[other], "title-x")):
            acc = {}
            for g, w in vec.items():
                for j, wj in index.get(g, ()):
                    acc[j] = acc.get(j, 0.0) + w * wj
            for j, s in acc.items():
                b = docs[j]
                if s < floor or a.source == b.source or not _within(a, b, cfg.text_window_hours):
                    continue
                if kind == "title":
                    out.append((s, j, i, kind, 1.0))
                elif sum(len(w) for w in a.lat_words & b.lat_words) >= cfg.min_cross_chars:
                    out.append((s, j, i, kind, containment(a.lat, b.lat)))
        for g, w in a.full.items():
            full[a.script][g].append((i, w))
        if a.script != "latin":
            for g, w in a.lat.items():
                lat[a.script][g].append((i, w))
    return out


@dataclasses.dataclass
class Result:
    ids: list                    # 입력 차례대로 항목 id
    cluster: list                # 항목 번호 → 묶음 뿌리 번호
    edges: list                  # 받아들인 연결 [(i, j, 종류, 점수)]
    rejected: list               # 문턱은 넘었지만 버린 글자 겹침 연결 [(i, j, 종류, 점수, 까닭)]
    docs: list

    def groups(self):
        g = collections.defaultdict(list)
        for i, r in enumerate(self.cluster):
            g[r].append(i)
        return [v for v in g.values() if len(v) > 1]

    def cluster_of(self):
        """항목 id → 같은 묶음의 항목 id 집합(혼자면 자기만)."""
        g = collections.defaultdict(set)
        for i, r in enumerate(self.cluster):
            g[r].add(self.ids[i])
        return {self.ids[i]: g[r] for i, r in enumerate(self.cluster)}


def link_items(items, cfg=DEFAULT_CONFIG, tfidf=None, prepared=None, candidates=None, translations=None):
    """항목 목록 → Result. 항목은 id·source·title·url(있으면 firstSeen 등)을 가진 사전.
    prepared·candidates 는 같은 입력으로 문턱만 바꿔 여러 번 돌릴 때 다시 쓰라고 받는다.
    translations = {항목 id: 영어로 옮긴 제목} 을 주면 열쇠 다음에 번역 다리 연결('bridge')을 더한다."""
    docs, tfidf = prepared or prepare(items, cfg, tfidf)
    n = len(docs)
    uf = UnionFind(n)
    edges, rejected = [], []

    # (1) 열쇠가 같은 것. 'site:' 열쇠(첫 화면 주소)는 제목도 어느 정도 맞아야 한다.
    by_key = collections.defaultdict(list)
    for i, d in enumerate(docs):
        for k in d.keys:
            by_key[k].append(i)
    for k in sorted(by_key):
        members = by_key[k]
        if len(members) < 2:
            continue
        kind = docs[members[0]].keys[k]
        if kind == "site":
            for x in range(len(members)):
                for y in range(x + 1, len(members)):
                    a, b = docs[members[x]], docs[members[y]]
                    s = cosine(a.full, b.full) if a.script == b.script else cosine(a.lat, b.lat)
                    if s >= cfg.thr_site:
                        uf.union(members[x], members[y])
                        edges.append((members[x], members[y], "site", round(s, 4)))
            continue
        for m in members[1:]:
            uf.union(members[0], m)
            edges.append((members[0], m, kind, 1.0))

    # (1-1) 번역 다리. 문턱을 잰 방식(쌍마다 점수 ≥ 문턱이면 잇기)을 그대로 따른다. 열쇠로 이미 이은 쌍은 다시 적지 않는다.
    keyed = {(min(i, j), max(i, j)) for i, j, _, _ in edges}
    for s, i, j in bridge_candidates(items, docs, translations, cfg):
        if (i, j) in keyed:
            continue
        uf.union(i, j)
        edges.append((i, j, "bridge", round(s, 4)))

    if not cfg.text_kinds:
        return Result([d.id for d in docs], [uf.find(i) for i in range(n)], edges, rejected, docs)

    # (2) 글자 겹침. 열쇠로 묶인 덩어리를 한 단위로 보고, 두 덩어리가 서로에게 1등이면서 각자의 2등이
    #     1등에 한참 못 미칠 때만 잇는다(이름 한두 개만 겹치는 글이 여러 이야기의 다리가 되지 않게).
    #     문자 체계가 같은 제목끼리 먼저, 다른 제목끼리는 그다음. 한 덩어리는 종류마다 많아야 한 번 붙는다.
    if candidates is None:
        candidates = text_candidates(docs, cfg)
    sources_of = collections.defaultdict(set)
    for i, d in enumerate(docs):
        sources_of[uf.find(i)].add(d.source)
    for kind, thr in (("title", cfg.thr_same), ("title-x", cfg.thr_cross)):
        if kind not in cfg.text_kinds:
            continue
        top = collections.defaultdict(dict)          # 덩어리 → {상대 덩어리: 최고 점수}
        pair_of = {}
        for s, i, j, k, c in candidates:
            if k != kind or docs[i].n_tokens < cfg.min_tokens or docs[j].n_tokens < cfg.min_tokens:
                continue
            ri, rj = uf.find(i), uf.find(j)
            if ri != rj and s > top[ri].get(rj, 0.0):
                top[ri][rj] = top[rj][ri] = s
                pair_of[(min(ri, rj), max(ri, rj))] = (i, j, c)
        for (ri, rj), (i, j, c) in sorted(pair_of.items(), key=lambda kv: (-top[kv[0][0]][kv[0][1]], kv[0])):
            s = top[ri][rj]
            if s < thr:
                continue
            why = None
            for me, you in ((ri, rj), (rj, ri)):
                second = max((v for q, v in top[me].items() if q != you), default=0.0)
                if second > s:
                    why = "not-best"
                elif second > cfg.margin * s and why is None:
                    why = "ambiguous"
            if why is None and kind == "title-x" and c < cfg.thr_contain:
                why = "partial"                       # 어느 쪽 제목도 상대에 충분히 들어 있지 않다(이름 하나만 겹침)
            if why is None and sources_of[uf.find(i)] & sources_of[uf.find(j)]:
                why = "same-source"                   # 같은 출처의 서로 다른 글이 한 묶음에 들게 된다
            if why:
                rejected.append((i, j, kind, round(s, 4), why))
                continue
            merged = sources_of[uf.find(i)] | sources_of[uf.find(j)]
            sources_of[uf.union(i, j)] = merged
            edges.append((i, j, kind, round(s, 4)))
    return Result([d.id for d in docs], [uf.find(i) for i in range(n)], edges, rejected, docs)


# ════════════════════════════════════════════════════════════════ 5. 내보내기

def _iso(t):
    return dt.datetime.fromtimestamp(t, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ") if t is not None else None


def build_links(items, feed_ids=None, feed_generated_at=None, generated_at=None, cfg=DEFAULT_CONFIG,
                max_bytes=MAX_BYTES, result=None, translations=None):
    """항목 목록 → links.json 에 쓸 사전.

    feed_ids: 지금 feed.json 에 실린 항목 id 들. 주면 그 항목이 하나라도 든 묶음만 내보내고,
              피드 밖 구성원에는 토막(제목·주소)을 붙인다. 안 주면 모든 묶음을 토막 없이 내보낸다.
    크기가 max_bytes 를 넘으면 토막을 떼고, 그래도 넘으면 가장 오래된 묶음부터 뺀다(truncated 에 개수를 적는다).
    """
    by_id = {it["id"]: it for it in items}
    res = result or link_items(items, cfg, translations=translations)
    feed_ids = set(feed_ids) if feed_ids is not None else None
    via = collections.defaultdict(list)
    for i, j, kind, score in res.edges:
        via[i].append((kind, score))
        via[j].append((kind, score))
    stories = []
    for members in res.groups():
        if feed_ids is not None and not any(res.ids[m] in feed_ids for m in members):
            continue
        order = sorted(members, key=lambda m: (res.docs[m].time if res.docs[m].time is not None else math.inf,
                                               origin_time(by_id[res.ids[m]]), res.ids[m]))   # 대표 = 가장 먼저 뜬 글
        rows = []
        for m in order:
            d = res.docs[m]
            row = {"id": d.id, "source": d.source, "at": _iso(d.time), "via": sorted({k for k, _ in via[m]})}
            scores = [s for k, s in via[m] if k in ("title", "title-x", "site", "bridge")]
            if scores:
                row["score"] = max(scores)
            if feed_ids is not None and d.id not in feed_ids:
                it = by_id[d.id]
                row["stub"] = {"title": it.get("title") or "", "url": it.get("url") or ""}
            rows.append(row)
        times = [res.docs[m].time for m in members if res.docs[m].time is not None]
        stories.append({
            "id": "s:" + res.ids[order[0]],
            "rep": res.ids[order[0]],
            "sources": sorted({res.docs[m].source for m in members}),
            "via": sorted({k for m in members for k, _ in via[m]}),
            "firstAt": _iso(min(times)) if times else None,
            "lastAt": _iso(max(times)) if times else None,
            "members": rows,
        })
    stories.sort(key=lambda s: (s["lastAt"] or "", s["id"]), reverse=True)
    out = {
        "schema": SCHEMA,
        "method": {"name": METHOD, "rev": METHOD_REV, "model": None,
                   "textWindowHours": cfg.text_window_hours,
                   "thresholds": {"same": cfg.thr_same, "cross": cfg.thr_cross, "contain": cfg.thr_contain,
                                  "margin": cfg.margin, "site": cfg.thr_site, "bridge": cfg.bridge_thr},
                   "textKinds": list(cfg.text_kinds), "bridgeWindowHours": cfg.bridge_window_hours},
        "generatedAt": generated_at,
        "feedGeneratedAt": feed_generated_at,
        "truncated": {"stubs": 0, "stories": 0},
        "stories": stories,
        "items": {},
    }

    def size():
        out["items"] = {m["id"]: n for n, s in enumerate(out["stories"]) for m in s["members"]}
        return len(dumps(out).encode("utf-8"))

    if size() > max_bytes:
        for s in out["stories"]:
            for m in s["members"]:
                if m.pop("stub", None) is not None:
                    out["truncated"]["stubs"] += 1
    while size() > max_bytes and out["stories"]:
        drop = max(1, len(out["stories"]) // 10)
        del out["stories"][-drop:]
        out["truncated"]["stories"] += drop
    return out


def dumps(links):
    """links 사전 → 올릴 글. 묶음 하나가 한 줄이라 회차 사이 git 차이가 작다."""
    head = {k: v for k, v in links.items() if k not in ("stories", "items")}
    lines = [json.dumps(head, ensure_ascii=False, separators=(",", ":"))[:-1] + ',"stories":[']
    last = len(links["stories"]) - 1
    lines += [json.dumps(s, ensure_ascii=False, separators=(",", ":")) + ("" if n == last else ",")
              for n, s in enumerate(links["stories"])]
    lines.append('],"items":' + json.dumps(links["items"], ensure_ascii=False, separators=(",", ":")) + "}")
    return "\n".join(lines) + "\n"


# ════════════════════════════════════════════════════════════════ 6. 수집기에 붙는 자리

MEMORY_FIELDS = ("id", "source", "title", "url", "discussUrl", "origUrl", "publishedAt", "createdAt")
KEEP_HOURS = 24 * 7          # 기억에 두는 기간(마지막으로 본 뒤). 하루 새 항목 약 270개 × 7일 ≈ 0.6MB
MEMORY_NAME = "links-memory.json"
LINKS_NAME = "links.json"


def merge_memory(memory, items, now_iso, keep_hours=KEEP_HOURS):
    """기억(지난 항목의 토막 목록)에 이번 회차 항목을 더하고 오래 안 보인 것을 버린다 → 새 기억 목록.
    firstSeen 은 기억에 처음 들어온 때로 고정된다(다음 회차에도 같은 값이라 시간 창이 흔들리지 않는다)."""
    now = parse_time(now_iso)
    old = {m["id"]: m for m in memory if m.get("id")}
    for it in items:
        slim = {k: it[k] for k in MEMORY_FIELDS if it.get(k)}
        slim["firstSeen"] = (old.get(it["id"]) or {}).get("firstSeen") or it.get("firstSeen") or now_iso
        slim["lastSeen"] = now_iso
        old[it["id"]] = slim
    keep = [m for m in old.values()
            if now is None or (parse_time(m.get("lastSeen")) or now) >= now - keep_hours * 3600]
    keep.sort(key=lambda m: (parse_time(m.get("firstSeen")) or 0, m["id"]))
    return keep


def dump_memory(memory, now_iso, max_bytes=MEMORY_MAX_BYTES):
    """기억 목록 → 올릴 글(항목 하나가 한 줄). 상한을 넘으면 오래된 것부터 버린다."""
    memory = list(memory)
    while True:
        rows = ",\n".join(json.dumps(m, ensure_ascii=False, separators=(",", ":")) for m in memory)
        text = '{"schema":1,"updatedAt":%s,"items":[\n%s\n]}\n' % (json.dumps(now_iso), rows)
        if len(text.encode("utf-8")) <= max_bytes or not memory:
            return text
        memory = memory[max(1, len(memory) // 10):]


def collector_step(out_dir, feed, all_items, cfg=DEFAULT_CONFIG, keep_hours=KEEP_HOURS):
    """수집기 한 회차에서 부르는 입구. feed.json 을 쓴 뒤에 부른다.

    out_dir/links-memory.json 을 읽어 이번 항목을 더하고, out_dir/links.json 을 쓴다.
    feed: 방금 만든 feed 사전(generatedAt 과 화면에 실린 항목), all_items: 자르기 전 전체 항목.
    어떤 예외든 삼키고 False 를 돌려준다(feed.json 은 이미 나갔다).
    기억 파일이 있는데 읽지 못하면 빈 기억으로 덮어쓰지 않고 그 회차를 건너뛴다.
    """
    try:
        mem_path = os.path.join(out_dir, MEMORY_NAME)
        memory = []
        if os.path.exists(mem_path):
            with open(mem_path, encoding="utf-8") as f:
                memory = json.load(f)["items"]
        now_iso = feed["generatedAt"]
        memory = merge_memory(memory, all_items, now_iso, keep_hours)
        feed_ids = {x["id"] for v in feed.values() if isinstance(v, list)
                    for x in v if isinstance(x, dict) and "id" in x and "source" in x}   # 주제·출처 목록은 뺀다
        links = build_links(memory, feed_ids=feed_ids, feed_generated_at=now_iso, generated_at=now_iso, cfg=cfg)
        for path, text in ((mem_path, dump_memory(memory, now_iso)), (os.path.join(out_dir, LINKS_NAME), dumps(links))):
            with open(path + ".tmp", "w", encoding="utf-8", newline="\n") as f:
                f.write(text)
            os.replace(path + ".tmp", path)
        return True
    except Exception as e:  # 잇기가 실패해도 수집은 성공이다
        print(f"[links 건너뜀] {type(e).__name__}: {e}")
        return False
