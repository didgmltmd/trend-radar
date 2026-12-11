# 개편 v3 부품 사용법 (화면 작업자용)

기준 명세: `docs/redesign-v3.md`. 뼈대·부품은 아래 파일에 있다. 화면 파일은 이 부품만 쓰고 애니메이션 값·색을 따로 짓지 않는다(값은 `ios/Shared/Tokens.swift`).
모든 움직임 부품은 움직임 줄이기면 스스로 짧은 페이드로 바뀐다(화면에서 따로 가를 필요 없음).

| 파일 | 내용 |
|---|---|
| `ios/App/TrendRadarApp.swift` | `RootView`: 탭 4개를 모두 살려 두고 보이기만 바꿈(스크롤·경로·검색어 유지), 알약 탭바·저장 비행 층·시트 |
| `ios/App/Shell.swift` | `ShellState`, `FloatingTabBar`, `tabBarClearance`, `saveFlight(when:)`, `AppTab.title/.symbol` |
| `ios/App/ScrollHeader.swift` | `tabRootTitle(...)`, `ScrollHeaderTitle`, `ScrollHeader`, `HeaderToolButton`, `HeaderTextButton`, `scrollHeaderSource()`, `headerRefreshable` |
| `ios/App/Motion.swift` | `LoopGate`, `staggerIn`, `PressScale`, `RollingNumber`, `Haptic`/`haptic` |
| `ios/App/Graphics.swift` | `Sparkline`, `RadarScope`, `Blip`, `RadarPing`, `PillSegment` |

## 뼈대 규칙

- 시스템 탭 막대·큰 제목은 없다. 탭 뿌리는 `.tabRootTitle(...)`을 붙이고 **스크롤 내용 맨 위에 `ScrollHeaderTitle()`** 을 둔다(List면 첫 줄, 빈 화면이면 EmptyState 위).
- 탭 뿌리의 `ScrollView`에는 `.scrollHeaderSource()`(iOS 18 접힘 계산), 새로고침은 `.refreshable` 대신 `.headerRefreshable { … }`.
- 아래 여백: 탭 뿌리는 `TabShell`이, 아이패드 밀어 넣은 화면은 `RouteView`가 `tabBarClearance()`를 이미 건다. 화면에서 더 걸지 않는다.
- 아이폰에서 밀어 넣은 화면(`nav.main[tab]`이 비지 않음)이 열리면 탭바가 숨는다. 직접 만든 뒤로 버튼은 `accessibilityLabel("뒤로")`.
- 고정 보조 줄(구간·칩)은 `LazyVStack(pinnedViews: [.sectionHeaders])`의 `Section` 머리로 두고 `tabRootTitle(..., stickyBelow: true)`.
- 가려진 탭은 `environment(\.tabIsActive)`가 false다. 배경 루프는 `LoopGate`를 거치면 저절로 멈춘다.

## 부품 (서명 · 예시)

**머리**
- `tabRootTitle(_ title:, eyebrow: String? = nil, search: Binding<String>? = nil, searchPrompt:, stickyBelow: Bool = false, tools: { }, accessory: { })`
  예: `.tabRootTitle("소식", search: $query, stickyBelow: true) { HeaderToolButton("넘겨 보기", systemImage: "rectangle.stack") { … } }`
  eyebrow가 nil이면 오늘 날짜("12월 11일 목요일"). search를 주면 돋보기 도구 → 머리 아래 고정 검색 칸. 새로고침 중엔 위 줄 옆에 레이더 핑.
- `ScrollHeaderTitle()` — 큰 탭 이름 28pt. 같은 탭 다시 누르기의 맨 위 자리(`ScrollHeaderAnchor.top`).
- `ScrollHeader(title:, eyebrow:, progress: 0...1, refreshing:, background:, showsHairline:, tools: { }, accessory: { })` — 머리 막대 그 자체(기술 카드처럼 직접 접히는 머리가 필요할 때).
- `HeaderToolButton(_ label:, systemImage:, action:)` — 원형 36 도구. `HeaderTextButton(_ title:, role: ButtonRole? = nil, action:)` — 글자 알약(편집·완료·삭제).
- `.headerRefreshable { await model.refresh(force: true, quiet: true) }` — 핑 + 끝나면 light 햅틱.

**탭바·저장 비행**
- `.saveFlight(when: isSaved)` — 저장 버튼에 붙이면 false→true 때 북마크가 탭바 저장함 아이콘으로 날아가고 아이콘 통통 + success 햅틱. 탭바가 숨은 화면에서는 햅틱만.
- `shell.launchSaveFlight(from: CGPoint)` — 버튼이 아닌 곳(밀어서 저장)에서 전역 좌표로 직접. `@EnvironmentObject private var shell: ShellState`.
- `shell.scrollToTop(tab)` — 맨 위로 + 머리 펼침(탭바가 같은 탭 다시 누르기에 씀).

**모션** (`Motion.swift`)
- `.staggerIn(index)` — I1 차례로 떠오름(0.035초, 8줄까지, 9번째부터 바로). 실행마다 한 번만이면 기존 `.appearIn(index)`.
- `.buttonStyle(.pressScale)` / `PressScale(scale: 0.97, cornerRadius: Radius.card, pressedTint: true)` — I2 눌림 + 바탕 진해짐 + 스프링 복귀.
- `RollingNumber(1234)` / `RollingNumber(value: 12.5, text: "+12.5%", font: Typo.numeral, color: Palette.signal)` — 굴러가는 숫자.
- `.haptic(.success, trigger: count)` — `Haptic.selection / .success / .light / .warning`.
- `LoopGate { running in … }` — 보일 때·앱 앞·움직임 줄이기 꺼짐일 때만 running = true.

**그래픽** (`Graphics.swift`)
- `Sparkline(values: [Int], emphasized: Bool, color: Color? = nil)` — 처음 보일 때 왼쪽에서 그려짐(trim).
- `RadarScope(size:, tint: Palette.accent, ringOpacity: 0.35, sweepOpacity: 0.45, period: Motion.sweepPeriod, spins: true)` — 동심원 + 도는 부채꼴. 남색 카드 위: `RadarScope(size: 220, tint: Palette.onBrandAccent)`.
  (정지 고리 `RadarRings`·대기 기호 `RadarSweep`는 위젯도 써서 `Shared/Radar.swift`에 그대로 있다.)
- `Blip(color: Palette.signal, size: 8)` — 맥박 치는 신호점(자리 크기 고정).
- `RadarPing(active: Bool, size: 20)` — 퍼지는 동심원(새로고침 표시). 머리가 이미 쓴다.
- `PillSegment(_ options: [T], selection: Binding<T>, style: .track | .chips) { $0.title }` — 미끄러지는 강조 알약. `.track` = 같은 폭 세그먼트(구간), `.chips` = 가로 칩 줄(좌우 여백 스스로).

## 토큰 (더한 것만, 기존 이름은 그대로)

- 색: `Palette.signal`(#E8590C / 다크 #FF8A3D), `Palette.raised`(떠 있는 면 #FFFFFF / 다크 #262C3B). `PaletteRole.signal/.raised`로 위젯도 쓸 수 있다.
- 모서리: `Radius.card` 20, `Radius.tile` 14(칩·알약은 `Capsule`).
- 그림자: `.elevation(Elevation.float)`(탭바·떠 있는 띠·몰입 카드), `.elevation(Elevation.raised)`(잠깐 뜨는 작은 것). 떠 있는 것에만.
- 글자: `Typo.headerTitle`(28 굵게), `Typo.headerInline`(17), `Typo.tabLabel`.
- 움직임: `Motion.fade`, `.slide`, `.collapse`, `.stagger(index:reduce:)`, `staggerStep`/`staggerLimit`, `drawSeconds`, `flightSeconds`, `sweepPeriod`, `pingPeriod`, `pulsePeriod`.

## UI 테스트(`ios/UITests/ScreenshotTests.swift`)

- `tab("소식")`은 이름이 같은 버튼(알약 탭바)을 누른다. `back()`은 `"뒤로"` 버튼, 없으면 시스템 뒤로.
- 촬영: 01-briefing, 01b-briefing-collapsed, 02-briefing-more, 03-news, 03b-news-collapsed, 03c-briefing-kept(탭 오가도 스크롤 유지), 04-detail, 05-detail-more, 06-trends, 07-topic, 08-saved, 09-briefing-scrolled, 10-briefing-top(같은 탭 다시 누름).
- 목록 끌기는 `scroll(_, x: listX)`(아이패드는 왼쪽 칸), 기술 카드는 `x: detailX`(아이패드는 오른쪽 칸).
- 딥링크(`app.open`)로 기술 카드를 연 뒤에는 앱이 다시 띄워진 것처럼 탭 상태가 처음으로 돌아갈 수 있다(v3 첫 실행 캡처에서 관찰). 상태 유지 확인은 딥링크 전에 한다.

## 합친 뒤 알아 둘 것 (2026-12-11)

- 줌 전환(`C_Zoom.swift`): 네임스페이스는 `TabShell`이 한 번 건다(`.zoomNamespaceRoot()`). 출발 줄은 `.zoomSource(id: route.zoomID)`, 도착 화면은 `.zoomDestination(id: route.zoomID)`.
- 줌으로 열리는 화면에는 `staggerIn`을 쓰지 않는다: 줌에서는 `onAppear`가 전환 끝에 와서 커지는 동안 화면이 비어 보인다.
- 스크롤 안의 SwiftUI `DragGesture`는 iOS 18부터 세로 스크롤을 막는다. 가로 끌기는 `B_RowParts.swift`의 UIKit 팬 방식을 쓴다.
- 탭 4개를 모두 살려 두므로, 가려진 탭의 `staggerIn`은 실행 직후 미리 끝난다(처음 들어갈 때 떠오름이 안 보일 수 있다).
- 밀어 넣은 화면의 머리는 `C_PushedHeader.swift`의 `.pushedHeader(...)` + `.pushedHeaderTitle()`/`PushedLargeTitle`.
