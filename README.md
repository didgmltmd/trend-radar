# 기술 레이더

GitHub Trending, Hacker News, Hugging Face(모델·논문), 주요 개발 도구 릴리스를 세 시간마다 모아 **지금 관심이 몰리는 기술**과 **주제별 추세**를 아이폰 위젯으로 보여 줍니다. 매일 아침 정리한 기술 브리핑(오늘의 세 줄)도 함께 봅니다.

## 데이터

`https://didgmltmd.github.io/trend-radar/`

| 파일 | 내용 | 만드는 곳 |
|---|---|---|
| `feed.json` | 지금 뜨는 항목(출처별 상위를 섞음), 주제별 오늘 건수·14일 추세, 출처별 목록, 릴리스 | Actions `트렌드 수집` (3시간마다) |
| `history/YYYY-MM-DD.json` | 그날 주제별 건수와 본 항목 ID(30일 보관) | 같음 |
| `briefing/latest.json` · `briefing/YYYY-MM-DD.json` | 최신·날짜별 아침 브리핑(세 줄·바로 써 볼 만함·지켜볼 만함·참고·GitHub Trending 표) | 이 PC 매시간 작업의 08:30 실행 (`tools/briefing_api.py`, Claude API). 받침은 Actions `아침 브리핑` |

- '지금 뜨는'은 출처마다 오늘 값(GitHub 오늘 늘어난 스타, HN 점수, HF 트렌딩 점수, 논문 추천 수)을 그 출처의 1위로 나눈 비율로 줄 세우고, 한 출처는 4개까지만 넣습니다.
- 주제 건수는 `collector/topics.py`의 낱말이 제목·설명·태그에 들어간 항목 수입니다. 사전을 고친 날: 2026-12-03(처음).
- 추세(평소보다 ▲/▼)는 기록이 2일 이상 쌓여야 나옵니다.

## 앱

- `ios/`: SwiftUI 앱(오늘 · 지금 뜨는 · 추세)과 위젯(지금 뜨는 기술: 작게·중간·크게·잠금 화면 / 오늘의 세 줄: 중간·크게).
- 위젯은 30분마다 새로 받기를 요청하지만, 실제 갱신 간격은 iOS가 정합니다.
- 빌드: `ios/project.yml`(XcodeGen) → Actions `iOS 빌드 확인`(시뮬레이터) / `iOS TestFlight 올리기`(서명·업로드).

## 아침 브리핑

이 PC의 매시간 작업(`tools/tick.py`)이 매일 한국 시각 08:30 실행에서 `tools/briefing_api.py`를 돌려 공개까지 합니다. Actions `아침 브리핑`(`.github/workflows/briefing.yml`)은 예약 실행이 없는 받침입니다. 월요일은 지난 72시간, 그 밖은 지난 24시간을 봅니다.

- 이 PC 실행은 이 PC에만 있는 X 글 목록(`%LOCALAPPDATA%\trend-radar\x\x-briefing-input.json`, `"visibility": "local-only"`)이 그날 것이면 모델 입력에 더합니다. 원문은 결과에 싣지 않고(원문과 길게 겹치면 고치게 돌려보내고 끝까지 남으면 올리지 않음), 항목 링크로 X 글 주소를 쓸 수 있습니다. X 원문이 든 응답 기록은 git 작업 트리 밖(`%LOCALAPPDATA%\trend-radar\briefing-runs`, 30일)에만 쓰고, Actions에서는 X 입력을 쓰지 않습니다(`--x-input`을 주면 실패). 키는 이 PC `.env`(커밋 안 함)의 `ANTHROPIC_API_KEY`를 읽습니다.

- Claude API(공식 `anthropic` SDK, 기본 모델 `claude-opus-5-5`, effort `high`)가 수집 목록(`feed.json`)을 출발점으로 웹 검색·가져오기로 원문을 직접 확인하고, 앱이 읽는 모양 그대로 `submit_briefing` 도구로 결과를 냅니다. 지시문은 `tools/briefing_prompt.md`입니다.
- 코드가 결과를 다시 검사합니다: 형식(앱의 `Briefing`), http(s) 링크, 항목마다 이번 실행에서 직접 가져와 읽었거나 수집 목록에 있는 링크가 적어도 하나(검색 결과로만 본 주소는 보조 링크로만), 빈 항목 지우기, 오늘의 세 줄 3개 이하, 개인 맥락 낱말(`tools/privacy.py`), '해 보기' 명령의 설치 주소가 가져온 원문이나 그 항목에서 직접 가져와 읽은·수집 목록 링크와 맞는지(X 글 주소·X 글이 단 링크·검색 결과로는 믿지 않음). GitHub Trending 표의 스타 수·언어는 수집기가 읽은 값으로 맞춥니다. 통과하지 못하면 모델에게 한두 번 고치게 하고, 그래도 안 되면 올리지 않고 실패로 끝납니다.
- 필요한 것: 이 PC는 `.env`의 `ANTHROPIC_API_KEY`와 브리핑 전용 가상 환경(`%LOCALAPPDATA%\trend-radar\briefing-venv`, 아래 잠금 파일로 설치), Actions는 저장소 비밀값 `ANTHROPIC_API_KEY`(없으면 워크플로가 넣는 방법을 안내하며 실패합니다).
- 비용 상한(한 번 실행): 요청 8번(이어 보내기·고치기·다시 보내기 포함), 추정 비용 $6 — 다음 요청을 보내기 전에 보고 넘었으면 멈추고 올리지 않는다(요청 하나 안에서는 넘을 수 있고, 그 요청의 결과가 검사를 통과하면 올린다). 검색·가져오기는 요청마다 20번씩(max_uses는 한 턴 단위이고, 동적 필터링 안의 호출은 이어 보낸 요청마다 다시 센다). 누적이 20번을 넘으면 마무리하라고 지시하고, 상한의 1.5배(30번)를 넘었는데 더 이어 보내야 하면 멈추고 올리지 않는다. (저장소 변수 `BRIEFING_MAX_SEARCHES`·`BRIEFING_MAX_FETCHES`·`BRIEFING_MAX_COST_USD`, 모델·노력은 `BRIEFING_MODEL`·`BRIEFING_EFFORT`.) 일시 오류는 같은 요청을 연달아 3번까지 다시 보내고, 서버 fallback이 받치지 못한 거부는 다른 모델(`BRIEFING_REFUSAL_MODEL`, 기본 `claude-opus-4-8`)로 한 번 다시 보냅니다. 둘 다 같은 상한에 셉니다.
- 토큰 수와 추정 비용은 실행 로그에 찍고 gh-pages 데이터에는 넣지 않습니다. 다만 공개 저장소라 Actions 로그와 응답 기록은 누구나 볼 수 있습니다(비밀값은 들어 있지 않음).
- 같은 날 브리핑이 이미 있으면 다시 만들지 않습니다. 다시 만들려면 손으로 실행하면서 `force`를 켭니다.
- 응답 기록은 Actions 기록(`briefing-run-날짜`, 7일 보관, 로그인한 GitHub 사용자면 누구나 받을 수 있음)에 남아, 돈을 들이지 않고 후처리·검사를 다시 돌려 볼 수 있습니다.
- SDK는 하위 의존성까지 버전·해시를 잠근 `tools/requirements-briefing.txt`(입력은 `tools/requirements-briefing.in`, 갱신 방법은 파일 머리 주석)로 워크플로와 이 PC의 브리핑 전용 가상 환경에서만 `--require-hashes`로 설치합니다.
- 종료 코드: 0 성공(또는 이미 있어 건너뜀), 1 실패(API를 불렀을 수 있음), 3 실패(API 요청을 하나도 보내지 않음, 비용 없음), 4 검사는 통과했는데 gh-pages 올리기만 실패(결과는 `--out-dir`에 있음).

```
pip install --require-hashes -r tools/requirements-briefing.txt                  # 생성기 전용 SDK(수집기는 표준 라이브러리만)
python -X utf8 tools/briefing_api.py --dry-run                                   # API를 부르지 않고 요청 요약·비용 어림
python -X utf8 tools/briefing_api.py --input-only req.json                        # 보낼 요청 본문을 파일로
python -X utf8 tools/briefing_api.py --from-response run.json --out-dir out       # 저장된 응답으로 검사만(API 안 부름, 올리지 않음)
python -X utf8 tools/briefing_api.py --no-upload --out-dir out                   # 만들되 올리지 않음(비용이 듦)
python -X utf8 tools/briefing_api.py --no-x --dry-run                            # X 입력 없이(--x-input <파일>로 지정도 가능)
```

이 PC의 작업 스케줄러 `trend-radar 매시간`(`tools/tick.py`, 등록은 `tools/register_task.ps1`, 매시 30분)의 하루: 08:30 실행에서 X 입력(`private/`, 이 PC 전용 선택 입력, 실패·멈춤이어도 계속)을 한 번 만들고, 오늘 브리핑이 없으면 `tools/briefing_api.py`를 이 PC에서 돌려 공개합니다. API를 쓰고 실패했으면 같은 날 다시 만들지 않고, 그날 Orca 자동 실행이 보관함에 쓴 브리핑을 `tools/publish_briefing.py`로 대신 올립니다. API를 쓰기 전에 실패했으면(가상 환경·키 없음 등) 다음 시간에 한 번 더 해 보고, 그래도 안 되면 Orca 브리핑을, 09:40이 지나도 그것도 없으면 이 워크플로를 직접 실행합니다(하루 2번까지). 하루에 API를 쓰는 실행은 최대 2번입니다. 검사는 통과했는데 올리기만 실패했으면(종료 코드 4) 다음 시간부터 그 결과를 API 없이 다시 올리고, 그래도 안 되면 Orca 브리핑으로 받칩니다. 올라간 것이 API로 만든 판이면 이 PC의 보관함에 사람이 읽기 좋은 마크다운 사본을 남깁니다(그날 Orca 브리핑 파일이 있으면 `날짜-api.md`로. 보관함 md에서 만든 판이면 쓰지 않음). `latest.json`이 오늘보다 옛 날짜면 오늘 것으로 맞춥니다. gh-pages를 확인하지 못하면(네트워크 등) 그 시간은 건너뛰고, 실행 기록이 깨졌으면 그 시간의 X 입력·브리핑을 건너뜁니다. 같은 PC에서 둘이 겹쳐 돌지 않게 잠금 파일을 잡습니다.

되돌리기: 예전처럼 보관함 마크다운 브리핑을 JSON으로 바꿔 올리려면 `python -X utf8 tools/publish_briefing.py`(`--dry-run`이면 출력만). '왜 나한테' 줄과 개인 맥락 낱말이 걸린 문장은 빼고, 그래도 남으면 올리지 않습니다.
