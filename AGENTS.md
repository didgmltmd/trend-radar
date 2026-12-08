# 기술 레이더 (trend-radar)

> 이 파일은 CLAUDE.md와 같은 내용이다. 고칠 때는 CLAUDE.md를 고치고 복사한다.

전 세계 기술 트렌드를 아이폰 홈 화면 위젯과 앱으로 빠르게 본다. 주인(개인)용 TestFlight 앱이다.

## 구조

```
[GitHub Actions, 3시간마다]  collector/collect.py ─┐
  GitHub Trending · Hacker News · HF 모델·논문 · 릴리스 │
  GeekNews · Lobsters · Product Hunt · 회사 공식 발표    │
[이 PC, 매일 08:30]  tools/tick.py → tools/briefing_api.py ┤
  X 수집(private/x_collect.py, gitignore, 이 PC 에만) 뒤    │
  Claude API(웹 검색·가져오기)로 아침 브리핑, 공개까지      ├→ gh-pages 브랜치 → https://didgmltmd.github.io/trend-radar/
[이 PC, 매시간]  tools/tick.py ────────────────────┘     feed.json · history/ · briefing/ · explain.json · x/feed.json(봉인)
  이 PC 경로가 실패하면 보관함 Orca 브리핑으로 대신 올림 · 그것도 없으면 Actions '아침 브리핑'(예약 없음) 직접 실행
  올라간 API 브리핑은 보관함에 사본 D:\orca\vault\_work\briefing\날짜(-api).md
  수집이 3시간 넘게 묵으면 직접 실행 · 기술 설명(학과 Gemma, .env)
  새 앱용 X 피드가 있으면 tools/seal_x_feed.py 로 AES-256-GCM 봉인해 x/feed.json 에 올림(앱만 X_FEED_KEY 로 푼다)
                                                    ↓
                                   ios/ (SwiftUI 앱 + WidgetKit 위젯) 이 JSON들을 읽는다
```

- `main`: 코드. `gh-pages`: 데이터만(사람이 손으로 고치지 않는다). 공개 저장소다.
- `history/`는 30일만 둔다. 주제 추세는 이 기록으로 그린다.
- Orca 자동 실행 '최신 기술 트렌드'(매일 09:00)는 보관함에 브리핑을 쓴다. 평소에는 올리지 않고, 그날 이 PC의 API 브리핑이 못 올라가면(API를 쓰고 실패했을 때, API를 쓰기 전에 2번 실패했을 때) 매시간 작업이 그 파일을 `tools/publish_briefing.py`로 대신 올린다(전환 기간 받침, 개인 맥락 검사를 거침). 예전처럼 손으로 올릴 때도 같은 스크립트를 쓴다.

## 바꾸지 않는 원칙

1. **지어낸 데이터를 넣지 않는다.** 원문에 없는 숫자는 비워 두고, 출처가 실패하면 `sources[].ok=false`로 남긴다. 예시·견본 데이터를 실데이터처럼 올리지 않는다.
2. **공개 주소에 개인 사정을 올리지 않는다.** 브리핑에는 '왜 나한테' 같은 개인 맥락을 만들지 않는다(생성 프롬프트 `tools/briefing_prompt.md`에 개인 사정을 적지 않는다). 브리핑을 올리는 두 경로(`briefing_api.py`, `publish_briefing.py`)는 같은 낱말 목록 `tools/privacy.py`로 검사하고, 끝까지 남으면 올리지 않는다(보관함 md 경로는 걸린 문장을 빼고 다시 본다). 비밀값·내부 주소(테일넷 이름 등)는 코드에도 데이터에도 넣지 않는다. 서명 키는 저장소 비밀값으로만.
3. **설명은 원문만 근거로.** `tools/explain.py`는 README·본문·댓글과 코드가 센 반응 수치만 모델에 주고, 원문에 없는 숫자가 나오면 다시 쓰게 하거나 그 칸을 비운다. 모델은 학과 Gemma(무료, `.env`, 커밋 안 함)만 쓴다.
4. **수집기는 모델·유료 API를 부르지 않는다.** 공개 페이지와 무료 공개 API만. 주제 분류는 `collector/topics.py`의 낱말 사전으로 한다(날마다 같은 기준으로 세야 추세를 비교할 수 있다). 사전을 고치면 날짜를 README에 적는다.
5. **위젯은 높이·여백을 고정한다.** 글 길이가 달라도 줄 수·줄 높이가 출렁이지 않게 한다(주인 UI 취향: 토스처럼 편하고 실제 출시 제품 수준).
6. **맥이 없다.** `.xcodeproj`는 저장소에 두지 않고 `ios/project.yml`(XcodeGen)로 러너에서 만든다. Swift를 고치면 Actions 'iOS 빌드 확인'이 통과해야 끝난 것이다.
7. **TestFlight 업로드는 주인이 시킬 때만**(`testflight` 브랜치로 올리거나 워크플로를 손으로 실행).
8. **유료 API는 브리핑 생성기만 쓴다.** `tools/briefing_api.py`(이 PC 매시간 작업의 08:30 실행과 그 받침인 Actions '아침 브리핑')만 Claude API를 부른다. 키는 이 PC `.env`(커밋 안 함)와 저장소 비밀값 `ANTHROPIC_API_KEY`에만 둔다. 상한(한 번 실행): 요청 8번(이어 보내기·고치기·다시 보내기 포함), 추정 비용 $6 — 다음 요청을 보내기 전에 보고 넘었으면 멈추고 올리지 않는다(요청 하나 안에서는 넘을 수 있고, 그 요청의 결과가 검사를 통과하면 올린다). 검색·가져오기는 요청마다 20번씩(max_uses는 한 턴 단위이고, 동적 필터링 안의 호출은 이어 보낸 요청마다 다시 센다). 누적이 20번을 넘으면 마무리하라고 지시하고, 상한의 1.5배(30번)를 넘었는데 더 이어 보내야 하면 멈추고 올리지 않는다. 자동 실행은 이 PC의 08:30 실행(API를 쓰기 전에 실패했을 때만 다음 시간에 한 번 더)과 그 받침인 Actions 직접 실행(이 PC 경로가 API를 쓰기 전에 실패했고 09:40이 지나도 보관함 Orca 브리핑이 없을 때만, 하루 2번까지)뿐이고, 그날 실행 하나라도 API를 쓰고 끝났으면 다시 만들지 않으므로 API를 쓰는 실행은 하루 최대 2번이다. Actions '아침 브리핑'에는 예약 실행이 없다(넣으면 08:30 이 PC 실행과 겹친다). 하루 최악 어림 약 $18(2번 × ($6 + 요청 하나 초과분, 캐시가 먹을 때 약 $3)). 같은 날 다시 만들기는 `force`를 켜고 손으로 실행할 때만. 모델·effort·상한을 올리거나 실행 횟수를 늘리는 것, 실제 API로 시험하는 것은 예상 비용을 말하고 주인 승인을 받은 뒤에만. SDK는 `tools/requirements-briefing.txt`(하위 의존성까지 버전·해시를 잠근 파일)로 그 워크플로와 이 PC의 브리핑 전용 가상 환경(`%LOCALAPPDATA%\trend-radar\briefing-venv`)에서만 `--require-hashes`로 설치한다. 같은 잠금 파일의 `cryptography`(X 피드 봉인)도 그 가상 환경에서만 쓴다(매시간 작업의 시스템 파이썬에는 없다).
9. **X 원문은 모델 입력으로만 이 PC 밖에 나간다.** X 글은 `private/x_collect.py`(gitignore)가 이 PC에만 모은다. 원문이 이 PC 밖으로 나가는 길은 모델 입력 둘뿐이다: 상위 30개 한국어 한 줄 요약(학과 Gemma, `.env`의 `LLM_BASE_URL`, 글마다 원문 앞 2000자와 작성자, `--no-summary`면 보내지 않음)과 Claude API 브리핑 입력(아래). 그 밖의 공개 경로(저장소·gh-pages·Actions 입력·아티팩트·로그)로는 내보내지 않는다. 비공개(protected) 계정 글은 이 PC 하루 파일에만 두고(순위·요약·앱 피드·브리핑 입력에서 뺌), 비공개 여부를 모르는 글은 브리핑 입력에서 뺀다. `briefing_api.py`는 `x-briefing-input.json`(`"visibility": "local-only"`)을 모델 입력으로만 쓰고, 결과가 원문과 길게 겹치면 고치게 돌려보내며 끝까지 남으면 올리지 않는다. X 원문이 든 응답 기록·요청 본문은 git 작업 트리 밖 로컬 경로(`%LOCALAPPDATA%\trend-radar\briefing-runs`, 30일)에만 쓰고, Actions(`GITHUB_ACTIONS`)에서는 X 입력을 쓰지 않는다. 앱용 X 피드는 `%LOCALAPPDATA%\trend-radar\x\x-feed.json` 하나만(원문 없음, 원문을 옮긴 요약은 비움) 내보내고, 그것도 매시간 작업이 `tools/seal_x_feed.py`로 AES-256-GCM 봉인해 gh-pages `x/feed.json`에 올린다(앱만 푼다. 시각·개수 같은 평문 정보는 다른 칸·커밋 메시지에 넣지 않고, 입력은 허용 목록(앱용 피드 칸, 수집기의 x-serve 검사와 같은 규칙)으로 검사해 그 밖의 칸이 있거나 X 원문이 든 이 PC 전용 파일을 가리키면 올리지 않는다). 열쇠 `X_FEED_KEY`는 이 PC `.env`(커밋 안 함)와 저장소 비밀값에 두고, 값은 코드·로그·문서에 찍거나 적지 않는다. 다만 앱 빌드에는 Info.plist(`XFeedKey`)로 평문이 들어가 앱 파일(.ipa)을 가진 사람은 꺼낼 수 있으므로 열쇠가 든 빌드는 내부 테스터(주인) 밖으로 나누지 않는다. TestFlight 외부 테스트 그룹(공개 링크)에는 `iOS TestFlight 올리기`를 입력 `share`(나눔용 빌드: 열쇠를 넣지 않고, 아카이브의 모든 Info.plist에 `XFeedKey` 값이 없는지 확인한 뒤에만 올림, 앱에 X 구간 없음)로 돌린 빌드만 넣는다. 열쇠가 새면 바꾸고 새 빌드를 올려야 하며, gh-pages 기록에 남은 옛 봉인본은 옛 열쇠로 계속 풀린다(앞 기록 보호 없음). 봉인 형식(계약)은 `tools/seal_x_feed.py` 머리 주석과 시험 벡터 `tools/tests/fixtures/x-feed-seal-vector.json`이 정하고, 바꾸면 앱 쪽 풀기 코드와 함께 바꾼다. 내부 주소는 저장소에 적지 않는다. 앱 안 X 글 화면(`ios/App/XPostView.swift`)은 기기가 X 공개 임베드 주소(`cdn.syndication.twimg.com`)에서 글을 직접 받아 애플 기기 번역으로 옮긴다. 원문·번역은 우리 저장소·gh-pages·이 PC를 거치지 않고, 저장소의 견본(`tools/tests/fixtures/xpost-cases.json`)은 지어낸 글이다.

## 검사

- 수집기: `python -X utf8 collector/collect.py --out <임시 폴더>` 가 아홉 출처를 모두 ok로 내야 한다.
- 브리핑 생성기: `python -X utf8 tools/briefing_api.py --dry-run`(API를 부르지 않음)이 실제 feed와 지난 브리핑으로 요청을 만들어야 하고, 저장된 응답(Actions 기록 `briefing-run-날짜`, 공개 저장소라 로그인한 누구나 받을 수 있다)으로 `python -X utf8 tools/briefing_api.py --from-response <파일> --out-dir <임시 폴더>`가 검사를 통과해야 한다(SDK가 있으면 응답 모양도 확인한다). 이 PC 실행 기록(`briefing-runs/run-날짜-차례.json`, X 입력 포함)도 같은 명령으로 다시 검사한다(X 원문 겹침 검사 포함).
- SDK 잠금 파일: `tools/requirements-briefing.in`을 고치면 `tools/requirements-briefing.txt` 머리 주석의 명령(uv)으로 다시 만들고, 새 가상 환경에서 `pip install --require-hashes -r tools/requirements-briefing.txt`가 되는지와 위 두 검사, 아래 X 피드 봉인 검사를 다시 돌린다.
- X 피드 봉인: `"%LOCALAPPDATA%\trend-radar\briefing-venv\Scripts\python.exe" -X utf8 tools/seal_x_feed.py --dry-run`이 실제 `x-feed.json`을 봉인하고 되풀어 '되풀기 일치'를 내야 한다(올리지 않음, 열쇠·평문을 찍지 않음). 형식을 바꾸면 `tools/tests/make_seal_vector.py`로 시험 벡터를 다시 만들고 앱 쪽 풀기 확인도 다시 한다.
- 시험(네트워크·API·X 접속 없음, 지어낸 견본만): `python -X utf8 -m unittest discover -s tools/tests -v`. X 원문 차단(Actions에서 X 입력 거부, 저장소 안 경로 거부, 원문 옮김 검사의 경계, '해 보기' 주소를 X 글·보조 링크로 믿지 않음)과 매시간 작업(잠금, 실행 기록 fail-closed, 올리기만 실패한 판 다시 올리기, 보관함 사본, X 피드 올리기 연동), X 피드 봉인(왕복, 변조·다른 열쇠·열쇠 길이 거부, 시험 벡터, 매번 다른 nonce, 올리기 건너뛰기, 입력 허용 목록과 그것이 수집기 칸 목록과 같은지)을 지킨다. 봉인 시험은 cryptography 가 있어야 돌아 시스템 파이썬에서는 건너뛰므로, 브리핑 전용 가상 환경 파이썬(`"%LOCALAPPDATA%\trend-radar\briefing-venv\Scripts\python.exe" -X utf8 -m unittest discover -s tools/tests -v`)으로도 돌린다. `tools/`를 고치면 돌린다. `private/`(이 PC에만 있음)를 고치면 `python -X utf8 -m unittest discover -s private/tests -v`도 돌린다.
- 브리핑 변환(되돌리기·받침용): `python -X utf8 tools/publish_briefing.py --dry-run` 결과에 '왜 나한테'가 없어야 하고, 개인 맥락이 남으면 올리지 않고 종료 코드 2여야 한다.
- iOS: `main`에 `ios/**`를 올리면 Actions 'iOS 빌드 확인'(시뮬레이터 빌드, 서명 없음)이 돈다. 통과해야 올린 것이다.

## 커밋

- 접두사(`feat:` `fix:` `docs:` `data:`)만 영어, 나머지는 한국어. AI 표기(`Co-Authored-By`, `Generated with`)를 넣지 않는다.
- `main`에 바로 올린다(혼자 쓰는 저장소). 커밋·푸시는 주인이 시킬 때만.
