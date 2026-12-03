# 기술 레이더 (trend-radar)

> 이 파일은 CLAUDE.md와 같은 내용이다. 고칠 때는 CLAUDE.md를 고치고 복사한다.

전 세계 기술 트렌드를 아이폰 홈 화면 위젯과 앱으로 빠르게 본다. 주인(개인)용 TestFlight 앱이다.

## 구조

```
[GitHub Actions, 3시간마다]  collector/collect.py ─┐
  GitHub Trending · Hacker News · HF 모델·논문 · 릴리스 │
  GeekNews · Lobsters · Product Hunt · 회사 공식 발표    ├→ gh-pages 브랜치 → https://didgmltmd.github.io/trend-radar/
[이 PC, 매시간]  tools/tick.py ────────────────────┘     feed.json · history/ · briefing/latest.json · explain.json
  브리핑 올리기 · 수집이 3시간 넘게 묵으면 직접 실행 · 기술 설명(학과 Gemma, .env)
  보관함 D:\orca\vault\_work\briefing\날짜.md (Orca 자동 실행 '최신 기술 트렌드', 매일 09:00)
                                                    ↓
                                   ios/ (SwiftUI 앱 + WidgetKit 위젯) 이 두 JSON을 읽는다
```

- `main`: 코드. `gh-pages`: 데이터만(사람이 손으로 고치지 않는다). 공개 저장소다.
- `history/`는 30일만 둔다. 주제 추세는 이 기록으로 그린다.

## 바꾸지 않는 원칙

1. **지어낸 데이터를 넣지 않는다.** 원문에 없는 숫자는 비워 두고, 출처가 실패하면 `sources[].ok=false`로 남긴다. 예시·견본 데이터를 실데이터처럼 올리지 않는다.
2. **공개 주소에 개인 사정을 올리지 않는다.** 브리핑의 '왜 나한테' 줄은 빼고 올린다. 비밀값·내부 주소(테일넷 이름 등)는 코드에도 데이터에도 넣지 않는다. 서명 키는 저장소 비밀값으로만.
3. **설명은 원문만 근거로.** `tools/explain.py`는 README·본문·댓글과 코드가 센 반응 수치만 모델에 주고, 원문에 없는 숫자가 나오면 다시 쓰게 하거나 그 칸을 비운다. 모델은 학과 Gemma(무료, `.env`, 커밋 안 함)만 쓴다.
4. **수집기는 모델·유료 API를 부르지 않는다.** 공개 페이지와 무료 공개 API만. 주제 분류는 `collector/topics.py`의 낱말 사전으로 한다(날마다 같은 기준으로 세야 추세를 비교할 수 있다). 사전을 고치면 날짜를 README에 적는다.
5. **위젯은 높이·여백을 고정한다.** 글 길이가 달라도 줄 수·줄 높이가 출렁이지 않게 한다(주인 UI 취향: 토스처럼 편하고 실제 출시 제품 수준).
6. **맥이 없다.** `.xcodeproj`는 저장소에 두지 않고 `ios/project.yml`(XcodeGen)로 러너에서 만든다. Swift를 고치면 Actions 'iOS 빌드 확인'이 통과해야 끝난 것이다.
7. **TestFlight 업로드는 주인이 시킬 때만**(`testflight` 브랜치로 올리거나 워크플로를 손으로 실행).

## 검사

- 수집기: `python -X utf8 collector/collect.py --out <임시 폴더>` 가 아홉 출처를 모두 ok로 내야 한다.
- 브리핑 변환: `python -X utf8 tools/publish_briefing.py --dry-run` 결과에 '왜 나한테'가 없어야 한다.
- iOS: `main`에 `ios/**`를 올리면 Actions 'iOS 빌드 확인'(시뮬레이터 빌드, 서명 없음)이 돈다. 통과해야 올린 것이다.

## 커밋

- 접두사(`feat:` `fix:` `docs:` `data:`)만 영어, 나머지는 한국어. AI 표기(`Co-Authored-By`, `Generated with`)를 넣지 않는다.
- `main`에 바로 올린다(혼자 쓰는 저장소). 커밋·푸시는 주인이 시킬 때만.
