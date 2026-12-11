import SwiftUI

// 화면 안 검색 칸. 탭 뿌리는 내비게이션 막대를 숨기므로(개편 v3 스크롤 머리) .searchable 대신 이 칸을 머리 아래에 둔다
// (tabRootTitle(search:)의 돋보기 도구가 열고 닫는다). 글자·색·간격은 토큰만 쓴다.

/// 돋보기 + 글 칸 + (글이 있으면) 지우기 버튼. 바탕 surface, 모서리 14(개편 v3 작은 면), 최소 높이 36(@ScaledMetric, 글자와 함께 커짐).
/// 좌우 여백은 화면이 준다(소식은 screenGutter, 저장함은 목록 여백). 지우기 버튼이 나타나도 칸 높이·폭은 그대로다.
/// 알약 전체(돋보기·빈 곳 포함)를 누르면 글 칸에 커서가 간다. 지우기 버튼은 자기 누르기가 먼저다(안쪽 버튼이 바깥 탭보다 앞섬).
struct SearchField: View {
    @Binding private var text: String
    private let prompt: String
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 36
    @FocusState private var focused: Bool
    private let autofocus: Bool

    /// autofocus: 나타나자마자 커서를 둔다(머리의 돋보기로 열었을 때)
    init(text: Binding<String>, prompt: String, autofocus: Bool = false) {
        self._text = text
        self.prompt = prompt
        self.autofocus = autofocus
    }

    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "magnifyingglass")
                .font(Typo.rowSub)
                .foregroundStyle(Palette.ink3)
                .accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Palette.ink3))
                .font(Typo.body)
                .foregroundStyle(Palette.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
                // VoiceOver가 '검색 칸'으로 읽는다
                .accessibilityAddTraits(.isSearchField)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(Typo.rowSub)
                        .foregroundStyle(Palette.ink3)
                        // 보이는 크기는 그대로, 누르는 영역만 넓힌다(C-3)
                        .hitArea(vertical: Space.m, horizontal: Space.s)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        // 글 줄 밖(돋보기·위아래 여백·오른쪽 빈 곳)을 눌러도 글 칸에 커서가 가게 알약 모양 전체를 누르는 영역으로
        .contentShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        .onTapGesture {
            focused = true
        }
        .onAppear {
            if autofocus { focused = true }
        }
        // VoiceOver는 안의 글 칸·지우기 버튼을 따로 읽는다(바깥 탭이 알약을 한 덩어리로 묶지 않게)
        .accessibilityElement(children: .contain)
    }
}
