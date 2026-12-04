"""이 PC의 매시간 작업. 작업 스케줄러 'trend-radar 매시간'이 돌린다(tools/register_task.ps1).

1. 아침 브리핑이 새로 생겼으면 올린다(publish_briefing).
2. feed.json이 3시간 넘게 묵었으면 Actions '트렌드 수집'을 직접 실행한다.
   GitHub 예약 실행은 늦거나 건너뛸 때가 있어서, 이 PC가 켜져 있는 동안은 여기서 받친다.
3. .env에 모델 설정이 있으면 새 항목의 기술 설명을 만든다(explain).
한 단계가 실패해도 다음 단계는 돈다.
"""

import datetime as dt
import json
import subprocess
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
PY = sys.executable
STALE_HOURS = 2.75  # 매시간 확인이라 3시간 딱 맞을 때 놓치지 않게


def run(args, timeout=1800):
    r = subprocess.run(args, capture_output=True, text=True, encoding="utf-8", timeout=timeout)
    out = (r.stdout + r.stderr).strip()
    return r.returncode, out


def feed_age_hours():
    with urllib.request.urlopen("https://didgmltmd.github.io/trend-radar/feed.json", timeout=30) as r:
        gen = json.loads(r.read())["generatedAt"]
    return (dt.datetime.now(dt.timezone.utc) - dt.datetime.fromisoformat(gen)).total_seconds() / 3600


def main():
    stamp = dt.datetime.now().strftime("%Y-%m-%d %H:%M")
    print(f"[{stamp}]")

    code, out = run([PY, "-X", "utf8", str(HERE / "publish_briefing.py")])
    print(" 브리핑:", out.splitlines()[-1] if out else code)

    try:
        age = feed_age_hours()
        if age > STALE_HOURS:
            code, out = run(["gh", "workflow", "run", "collect.yml", "-R", "didgmltmd/trend-radar"])
            print(f" 수집: {age:.1f}시간 묵어서 직접 실행 ({'ok' if code == 0 else out[:200]})")
        else:
            print(f" 수집: {age:.1f}시간 전 것이라 그대로 둠")
    except Exception as e:
        print(" 수집 확인 실패:", str(e)[:200])

    code, out = run([PY, "-X", "utf8", str(HERE / "explain.py")], timeout=3000)
    print(" 설명:", " / ".join(out.splitlines()[-2:]) if out else code)
    return 0


if __name__ == "__main__":
    sys.exit(main())
