"""주제 사전. 제목·설명·태그에 이 낱말이 나오면 그 주제로 센다.

모델 없이 낱말로만 가르는 이유: 매번 같은 입력에 같은 결과가 나와야 날마다 센 숫자를 비교할 수 있다.
주제를 더하거나 낱말을 고치면 지난 기록의 숫자와 바로 비교되지 않으니, 고친 날짜를 README에 적는다.
"""

import re

# (id, 화면 이름, 정규식 목록). 정규식은 소문자로 바꾼 글에 맞춘다.
TOPICS = [
    ("coding-agents", "코딩 에이전트", [
        r"claude[ -]?code", r"\bcodex\b", r"\bcursor\b", r"coding agent", r"\bopencode\b",
        r"\bcopilot\b", r"\baider\b", r"\bswe-?bench", r"\bswe-agent", r"grok build", r"\bkiro\b",
        r"gemini cli", r"\bantigravity\b",
    ]),
    ("agents", "AI 에이전트", [
        r"\bagents?\b", r"\bagentic\b", r"multi-agent", r"orchestrat", r"\bharness", r"computer use",
    ]),
    ("mcp", "MCP", [r"\bmcp\b", r"model context protocol"]),
    ("skills", "스킬·프롬프트", [r"\bskills?\b", r"\bprompts?\b", r"system prompt", r"\bplugins?\b"]),
    ("llm", "언어 모델", [
        r"\bllms?\b", r"language model", r"\bgpt-?\d", r"\bgemini\b", r"\bqwen", r"\bllama\b",
        r"\bdeepseek", r"\bmistral\b", r"\bkimi\b", r"\bglm-?\d", r"\bmoe\b", r"text-generation",
        r"reasoning model", r"\bopus\b", r"\bsonnet\b",
    ]),
    ("local-ai", "로컬·오픈 모델", [
        r"\bgguf\b", r"llama\.cpp", r"\bollama\b", r"\bmlx\b", r"\bvllm\b", r"quantiz", r"open[- ]weights?",
        r"\blocal(ly)?\b.*\b(llm|model|ai)\b", r"on-device", r"offline", r"\blm studio\b",
    ]),
    ("speech", "음성", [
        r"\bspeech\b", r"\btts\b", r"\basr\b", r"transcri", r"\bvoice\b", r"\bwhisper\b", r"\bstt\b",
        r"text-to-speech", r"automatic-speech-recognition",
    ]),
    ("vision", "이미지·영상 생성", [
        r"text-to-image", r"image-to-video", r"text-to-video", r"\bdiffusion\b", r"\bvideo (model|generation)",
        r"image (generation|editing)", r"super-resolution",
    ]),
    ("rag", "검색·RAG·임베딩", [
        r"\brag\b", r"retrieval", r"\bembeddings?\b", r"vector (db|database|search)", r"knowledge graph",
        r"\bcrawl",
    ]),
    ("security", "보안", [
        r"\bsecurity\b", r"vulnerab", r"red[- ]team", r"\bsandbox", r"\bcve-", r"exploit", r"malware",
        r"post-quantum", r"\bencrypt", r"privacy", r"\bbug hunt",
    ]),
    ("web-frontend", "웹 프론트엔드", [
        r"\breact\b", r"\btypescript\b", r"next\.js", r"\bvite\b", r"frontend", r"\bcss\b", r"tailwind",
        r"\bsvelte\b", r"\bsolid(js)?\b", r"\bnpm\b", r"\bjavascript\b",
    ]),
    ("rust", "Rust", [r"\brust\b", r"\bcargo\b", r"written in rust"]),
    ("desktop", "데스크톱·모바일 앱", [
        r"\btauri\b", r"\belectron\b", r"\bdesktop app", r"\bios\b", r"\bandroid\b", r"\bswiftui\b",
        r"\bflutter\b",
    ]),
    ("hardware", "칩·하드웨어", [
        r"\bgpus?\b", r"\btpus?\b", r"\bnvidia\b", r"\bchips?\b", r"\bsemiconductor", r"\bcuda\b",
        r"\bvram\b", r"\brisc-v\b",
    ]),
    ("research", "연구·논문", [r"\barxiv\b", r"\bpaper\b", r"benchmark", r"\breinforcement learning\b", r"\brl\b"]),
]

_COMPILED = [(tid, name, [re.compile(p) for p in pats]) for tid, name, pats in TOPICS]
TOPIC_NAMES = {tid: name for tid, name, _ in TOPICS}


def match_topics(*texts):
    blob = " ".join(t for t in texts if t).lower()
    return [tid for tid, _, pats in _COMPILED if any(p.search(blob) for p in pats)]
