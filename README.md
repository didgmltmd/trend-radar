# 기술 레이더

GitHub Trending, Hacker News, Hugging Face(모델·논문), 주요 개발 도구 릴리스를 세 시간마다 모아 **지금 관심이 몰리는 기술**과 **주제별 추세**를 아이폰 위젯으로 보여 줍니다. 매일 아침 정리한 기술 브리핑(오늘의 세 줄)도 함께 봅니다.

## 데이터

`https://didgmltmd.github.io/trend-radar/`

| 파일 | 내용 | 만드는 곳 |
|---|---|---|
| `feed.json` | 지금 뜨는 항목(출처별 상위를 섞음), 주제별 오늘 건수·14일 추세, 출처별 목록, 릴리스 | Actions `트렌드 수집` (3시간마다) |
| `history/YYYY-MM-DD.json` | 그날 주제별 건수와 본 항목 ID(30일 보관) | 같음 |
| `briefing/latest.json` · `briefing/YYYY-MM-DD.json` | 최신·날짜별 아침 브리핑(세 줄·바로 써 볼 만함·지켜볼 만함·참고·GitHub Trending 표) | 이 PC 매시간 작업의 08:30 실행 (`tools/briefing_api.py`, Claude API). 받침은 Actions `아침 브리핑` |
| `x/feed.json` | 앱 '소식' 탭 X 구간. 암호화(AES-256-GCM)해 올려 앱만 풉니다(아래 'X 소식') | 이 PC 매시간 작업 (`tools/seal_x_feed.py`) |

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
- 수집 목록의 도구 릴리스 가운데 최근 것(브리핑 날짜 09:00 이전 48시간, 월요일은 72시간)은 코드가 GitHub REST API(무료, `GITHUB_TOKEN`·`GH_TOKEN`이 있으면 인증, 없으면 익명. Actions는 워크플로가 워크플로 토큰을 넣어 인증)로 릴리스 노트 본문을 미리 받아 모델 입력에 따로 넣습니다(한 건 6,000자, 6건까지, 실패한 건은 건너뜀). 가져오기 도구가 github.com 릴리스 페이지를 못 여는 날이 있어서입니다. 받은 본문은 그 릴리스 주소를 가져온 원문처럼 검사 근거로 쓰고 응답 기록(`releaseNotes`)에 함께 남깁니다.
- 코드가 결과를 다시 검사합니다: 형식(앱의 `Briefing`), http(s) 링크, 항목마다 이번 실행에서 직접 가져와 읽었거나 수집 목록에 있는 링크가 적어도 하나(검색 결과로만 본 주소, X 글이 단 링크, 그 항목에 단 링크 가운데 직접 가져온 원문의 본문에 적힌 주소는 보조 링크로만. 다른 항목 때문에 가져온 문서·댓글에 적힌 주소는 근거로 치지 않음), 공개 링크로 쓸 수 없는 주소(localhost·`*.local`·`*.internal`, 사설·루프백 IP, 사용자 정보 `@`가 든 주소) 빼기, 링크의 추적 꼬리표(`utm_*`·`fbclid` 등, X 글 주소의 `s`·`t`) 빼기, 빈 항목 지우기, 오늘의 세 줄 3개 이하, 개인 맥락 낱말(`tools/privacy.py`), '해 보기' 명령의 설치 주소가 가져온 원문이나 그 항목에서 직접 가져와 읽은·수집 목록 링크와 맞는지(X 글 주소·X 글이 단 링크·검색 결과로는 믿지 않음). GitHub Trending 표의 스타 수·언어는 수집기가 읽은 값으로 맞춥니다. 통과하지 못하면 모델에게 한두 번 고치게 하고, 그래도 안 되면 올리지 않고 실패로 끝납니다.
- 필요한 것: 이 PC는 `.env`의 `ANTHROPIC_API_KEY`와 브리핑 전용 가상 환경(`%LOCALAPPDATA%\trend-radar\briefing-venv`, 아래 잠금 파일로 설치), Actions는 저장소 비밀값 `ANTHROPIC_API_KEY`(없으면 워크플로가 넣는 방법을 안내하며 실패합니다).
- 비용 상한(한 번 실행): 요청 8번(이어 보내기·고치기·다시 보내기 포함), 추정 비용 $6 — 다음 요청을 보내기 전에 보고 넘었으면 멈추고 올리지 않는다(요청 하나 안에서는 넘을 수 있고, 그 요청의 결과가 검사를 통과하면 올린다). 검색·가져오기는 요청마다 20번씩(max_uses는 한 턴 단위이고, 동적 필터링 안의 호출은 이어 보낸 요청마다 다시 센다). 누적이 20번을 넘으면 마무리하라고 지시하고, 상한의 1.5배(30번)를 넘었는데 더 이어 보내야 하면 멈추고 올리지 않는다. (저장소 변수 `BRIEFING_MAX_SEARCHES`·`BRIEFING_MAX_FETCHES`·`BRIEFING_MAX_COST_USD`, 모델·노력은 `BRIEFING_MODEL`·`BRIEFING_EFFORT`.) 일시 오류는 같은 요청을 연달아 3번까지 다시 보내고, 서버 fallback이 받치지 못한 거부는 다른 모델(`BRIEFING_REFUSAL_MODEL`, 기본 `claude-opus-4-8`)로 한 번 다시 보냅니다. 둘 다 같은 상한에 셉니다.
- 토큰 수와 추정 비용은 실행 로그에 찍고 gh-pages 데이터에는 넣지 않습니다. 다만 공개 저장소라 Actions 로그와 응답 기록은 누구나 볼 수 있습니다(비밀값은 들어 있지 않음).
- 같은 날 브리핑이 이미 있으면 다시 만들지 않습니다. 다시 만들려면 손으로 실행하면서 `force`를 켭니다.
- 응답 기록은 Actions 기록(`briefing-run-날짜`, 7일 보관, 로그인한 GitHub 사용자면 누구나 받을 수 있음)에 남아, 돈을 들이지 않고 후처리·검사를 다시 돌려 볼 수 있습니다.
- SDK는 하위 의존성까지 버전·해시를 잠근 `tools/requirements-briefing.txt`(입력은 `tools/requirements-briefing.in`, 갱신 방법은 파일 머리 주석)로 워크플로와 이 PC의 브리핑 전용 가상 환경에서만 `--require-hashes`로 설치합니다. 같은 파일에 X 피드 봉인용 `cryptography`도 잠가 둡니다(아래 'X 소식').
- 종료 코드: 0 성공(또는 이미 있어 건너뜀), 1 실패(API를 불렀을 수 있음), 3 실패(API 요청을 하나도 보내지 않음, 비용 없음), 4 검사는 통과했는데 gh-pages 올리기만 실패(결과는 `--out-dir`에 있음).

```
pip install --require-hashes -r tools/requirements-briefing.txt                  # 생성기 전용 SDK(수집기는 표준 라이브러리만)
python -X utf8 tools/briefing_api.py --dry-run                                   # API를 부르지 않고 요청 요약·비용 어림
python -X utf8 tools/briefing_api.py --input-only req.json                        # 보낼 요청 본문을 파일로
python -X utf8 tools/briefing_api.py --from-response run.json --out-dir out       # 저장된 응답으로 검사만(API 안 부름, 올리지 않음)
python -X utf8 tools/briefing_api.py --no-upload --out-dir out                   # 만들되 올리지 않음(비용이 듦)
python -X utf8 tools/briefing_api.py --no-x --dry-run                            # X 입력 없이(--x-input <파일>로 지정도 가능)
```

이 PC의 작업 스케줄러 `trend-radar 매시간`(`tools/tick.py`, 등록은 `tools/register_task.ps1`, 매시 30분)의 하루: 08:30 실행에서 X 입력(`private/`, 이 PC 전용 선택 입력, 실패·멈춤이어도 계속)을 한 번 만들고, 매 실행(08:30은 X 입력 바로 뒤) 아직 안 올린 새 앱용 X 피드가 있으면 봉인해 올리고(아래 'X 소식', 실패해도 계속), 오늘 브리핑이 없으면 `tools/briefing_api.py`를 이 PC에서 돌려 공개합니다. API를 쓰고 실패했으면 같은 날 다시 만들지 않고, 그날 Orca 자동 실행이 보관함에 쓴 브리핑을 `tools/publish_briefing.py`로 대신 올립니다. API를 쓰기 전에 실패했으면(가상 환경·키 없음 등) 다음 시간에 한 번 더 해 보고, 그래도 안 되면 Orca 브리핑을, 09:40이 지나도 그것도 없으면 이 워크플로를 직접 실행합니다(하루 2번까지). 하루에 API를 쓰는 실행은 최대 2번입니다. 검사는 통과했는데 올리기만 실패했으면(종료 코드 4) 다음 시간부터 그 결과를 API 없이 다시 올리고, 그래도 안 되면 Orca 브리핑으로 받칩니다. 올라간 것이 API로 만든 판이면 이 PC의 보관함에 사람이 읽기 좋은 마크다운 사본을 남깁니다(그날 Orca 브리핑 파일이 있으면 `날짜-api.md`로. 보관함 md에서 만든 판이면 쓰지 않음). `latest.json`이 오늘보다 옛 날짜면 오늘 것으로 맞춥니다. gh-pages를 확인하지 못하면(네트워크 등) 그 시간은 건너뛰고, 실행 기록이 깨졌으면 그 시간의 X 입력·브리핑을 건너뜁니다. 같은 PC에서 둘이 겹쳐 돌지 않게 잠금 파일을 잡습니다.

되돌리기: 예전처럼 보관함 마크다운 브리핑을 JSON으로 바꿔 올리려면 `python -X utf8 tools/publish_briefing.py`(`--dry-run`이면 출력만). '왜 나한테' 줄과 개인 맥락 낱말이 걸린 문장은 빼고, 그래도 남으면 올리지 않습니다.

## X 소식 (앱 '소식' 탭 X 구간)

X 글은 이 PC에서만 모읍니다(`private/`, 공개 저장소에 올리지 않음). 그 결과 가운데 앱용 피드 `%LOCALAPPDATA%\trend-radar\x\x-feed.json`(원문 없이 상위 글의 한국어 한 줄 요약·작성자·반응 수·링크)만 **암호화해 공개 GitHub Pages에 올리고, 앱만 열쇠로 풉니다.** 공개 주소의 파일만으로는 내용을 읽을 수 없습니다.

- 올리기: 이 PC 매시간 작업이 매 실행 아직 안 올린 새 피드가 있는지 보고(평문 해시와 열쇠 확인값을 올린 기록과 견줌), 있으면 브리핑 전용 가상 환경의 파이썬으로 `tools/seal_x_feed.py`를 돌려 gh-pages `x/feed.json`에 올립니다. 결과 한 줄은 `publish.log`에 남습니다. 가상 환경이 없으면 건너뛰고 한 줄 남깁니다.
- 형식: `https://didgmltmd.github.io/trend-radar/x/feed.json` = `{"v":1,"alg":"A256GCM","data":"<base64: nonce 12바이트 · 암호문 · 태그 16바이트>"}`. AES-256-GCM, nonce는 매번 무작위, AAD는 `trend-radar/x-feed/v1`. 평문은 `x-feed.json` 파일 그대로입니다. 시각·개수 같은 평문 정보는 다른 칸에도 커밋 메시지에도 넣지 않습니다.
- 열쇠 `X_FEED_KEY`(32바이트, base64): 이 PC `.env`(커밋 안 함)와 저장소 비밀값에 둡니다. 값은 어디에도 찍거나 적지 않습니다. 앱은 빌드할 때 저장소 비밀값으로 받으므로 **빌드된 앱 번들의 `Info.plist`(`XFeedKey`)에는 열쇠가 평문으로 들어갑니다.** 앱 파일(.ipa)을 가진 사람은 열쇠를 꺼내 공개 주소의 피드와 gh-pages 기록에 남은 지난 봉인본까지 모두 풀 수 있으니, 열쇠가 든 빌드는 내부 테스터(본인) 밖으로 나누지 않습니다(.ipa를 다른 곳에 두지 않음). 다른 사람에게 나눌 때(TestFlight 외부 테스트·공개 링크)는 `iOS TestFlight 올리기`를 입력 `share`로 돌린 **나눔용 빌드**(열쇠 없음, X 구간 없음, 올리기 전에 모든 Info.plist의 `XFeedKey`가 비었는지 확인)만 외부 그룹에 넣습니다.
- 열쇠 바꾸기: 열쇠를 바꾸면 다음 실행에서 같은 피드도 새 열쇠로 다시 올리고, 앱도 새 비밀값으로 다시 빌드해 올려야 X 구간이 풀립니다(옛 빌드는 '읽지 못함'). gh-pages 기록에 남은 옛 봉인본은 옛 열쇠로 계속 풀립니다(앞 기록 보호 없음). 열쇠가 샜다면 바꿔도 지난 내용은 지켜지지 않고, 그 뒤에 올리는 것만 지켜집니다.
- 올린 기록(`%LOCALAPPDATA%\trend-radar\x-feed-sealed.json`)에는 평문의 해시·열쇠 확인값·시각만 둡니다. 올리기 전에 올릴 글을 그대로 되풀어 평문과 같은지 봅니다. 입력은 허용 목록으로 검사해(맨 위 `generatedAt`·`window`·`count`·`items`, 항목은 `id`·`url`·`authorName`·`handle`·`createdAt`·`summary`·`likes`·`reposts`·`links`, 수집기가 앱용 피드를 내보낼 때 거는 검사와 같은 규칙) 그 밖의 칸이 하나라도 있거나 X 원문이 든 이 PC 전용 파일(하루 파일·브리핑 입력)을 가리키면 올리지 않습니다.
- 시험 벡터: `tools/tests/fixtures/x-feed-seal-vector.json`(시험용 고정 열쇠, 진짜 열쇠 아님). 앱 쪽 풀기 코드도 이 파일로 확인합니다. 다시 만들기는 `tools/tests/make_seal_vector.py`.
- 종료 코드: 0 올림·건너뜀·dry-run 통과, 1 입력 문제, 2 열쇠 없음·틀림, 3 봉인·되풀기 문제(cryptography 없음 포함), 4 올리기 실패. 0이 아니면 올리지 않았습니다.

```
"%LOCALAPPDATA%\trend-radar\briefing-venv\Scripts\python.exe" -X utf8 tools/seal_x_feed.py --dry-run   # 봉인·되풀기 확인만(올리지 않음)
"%LOCALAPPDATA%\trend-radar\briefing-venv\Scripts\python.exe" -X utf8 tools/seal_x_feed.py             # 새 것이면 올림(--force: 같아도 다시)
```
