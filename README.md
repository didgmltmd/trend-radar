# 기술 레이더

GitHub Trending, Hacker News, Hugging Face(모델·논문), 주요 개발 도구 릴리스를 세 시간마다 모아 **지금 관심이 몰리는 기술**과 **주제별 추세**를 아이폰 위젯으로 보여 줍니다. 매일 아침 정리한 기술 브리핑(오늘의 세 줄)도 함께 봅니다.

## 데이터

`https://didgmltmd.github.io/trend-radar/`

| 파일 | 내용 | 만드는 곳 |
|---|---|---|
| `feed.json` | 지금 뜨는 항목(출처별 상위를 섞음), 주제별 오늘 건수·14일 추세, 출처별 목록, 릴리스 | Actions `트렌드 수집` (3시간마다) |
| `history/YYYY-MM-DD.json` | 그날 주제별 건수와 본 항목 ID(30일 보관) | 같음 |
| `briefing/latest.json` | 최신 아침 브리핑(세 줄·바로 써 볼 만함·지켜볼 만함·참고) | `tools/publish_briefing.py` |

- '지금 뜨는'은 출처마다 오늘 값(GitHub 오늘 늘어난 스타, HN 점수, HF 트렌딩 점수, 논문 추천 수)을 그 출처의 1위로 나눈 비율로 줄 세우고, 한 출처는 4개까지만 넣습니다.
- 주제 건수는 `collector/topics.py`의 낱말이 제목·설명·태그에 들어간 항목 수입니다. 사전을 고친 날: 2026-12-03(처음).
- 추세(평소보다 ▲/▼)는 기록이 2일 이상 쌓여야 나옵니다.

## 앱

- `ios/`: SwiftUI 앱(오늘 · 지금 뜨는 · 추세)과 위젯(지금 뜨는 기술: 작게·중간·크게·잠금 화면 / 오늘의 세 줄: 중간·크게).
- 위젯은 30분마다 새로 받기를 요청하지만, 실제 갱신 간격은 iOS가 정합니다.
- 빌드: `ios/project.yml`(XcodeGen) → Actions `iOS 빌드 확인`(시뮬레이터) / `iOS TestFlight 올리기`(서명·업로드).

## 이 PC에서 브리핑 올리기

```
python -X utf8 tools/publish_briefing.py            # 최신 브리핑을 올림(같으면 건너뜀)
python -X utf8 tools/publish_briefing.py --dry-run  # 올리지 않고 JSON만 출력
```

Windows 작업 스케줄러 `trend-radar 브리핑 올리기`가 매시간 이 명령을 돌립니다(`tools/register_task.ps1`).
