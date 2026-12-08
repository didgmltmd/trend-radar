"""저장소 .env(커밋 안 함)를 읽는 공용 함수. 값은 찍지도 기록하지도 않고 이름만 다룬다.

briefing_api.py(ANTHROPIC_API_KEY·BRIEFING_*), explain.py(LLM_*), seal_x_feed.py(X_FEED_KEY)가 같은 규칙으로 읽는다:
빈 줄·'#' 로 시작하는 줄·'=' 없는 줄은 건너뛰고, 이름과 값의 앞뒤 공백과 값을 감싼 따옴표를 뗀다. 같은 이름이 두 번 나오면
뒤의 것을 쓴다.
"""

import os
from pathlib import Path

ENV_FILE = Path(__file__).resolve().parent.parent / ".env"


def in_public_ci():
    """공개 저장소의 Actions 안인지. 여기서는 .env 를 읽지 않는다(비밀값은 저장소 비밀값으로만 받는다)."""
    return (os.environ.get("GITHUB_ACTIONS") or "").lower() == "true"


def read_env_file(path=ENV_FILE):
    """.env → {이름: 값}. 파일이 없으면 {}."""
    path = Path(path)
    if not path.exists():
        return {}
    env = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        env[k.strip()] = v.strip().strip('"').strip("'")
    return env


def load_into_environ(pattern, path=ENV_FILE):
    """Actions 밖에서 .env 가운데 이름이 pattern(컴파일한 정규식)에 맞는 값을 환경 변수가 비어 있을 때만 넣는다.
    넣은 이름만 돌려준다."""
    if in_public_ci():
        return []
    loaded = []
    for k, v in read_env_file(path).items():
        if pattern.match(k) and v and not (os.environ.get(k) or "").strip():
            os.environ[k] = v
            loaded.append(k)
    return loaded


def setting(name, path=ENV_FILE):
    """환경 변수 name(앞뒤 공백을 뗀 값이 있으면) → 없으면 Actions 밖에서 .env 의 값 → 없으면 ''."""
    value = (os.environ.get(name) or "").strip()
    if value or in_public_ci():
        return value
    return read_env_file(path).get(name, "")
