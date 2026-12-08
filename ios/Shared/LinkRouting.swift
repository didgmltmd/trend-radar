import Foundation

// 바깥 링크를 어디서 열지 정하는 규칙 하나(앱의 AppModel.openURL과 기술 카드 주 버튼 이름이 같이 쓴다).
// Foundation만 쓴다: Shared는 위젯에도 같이 컴파일된다.
//
// 모든 링크는 앱 안에서 끝낸다(2026-12-08 주인: "X로 연결이동시키는건 없애주고 모든걸 이 어플 하나에서 끝내도록").
// X(트위터) 글 주소는 앱 안 X 글 화면(Route.xPost → XPostView)으로 연다. 앱이 X 공개 임베드 주소에서 본문을 받아 기기에서
// 번역한다(XPostContent). 앱 안 사파리로 열면 X 로그인 벽("앱에서 이 게시물을 확인하세요")에 막히기 때문이다.
// 그 밖의 주소(X의 글이 아닌 주소 포함)는 앱 안 사파리로 연다. X 앱이나 시스템 사파리로 넘기지 않는다.

enum LinkRouting {
    enum Destination: Equatable {
        /// 앱 안 사파리 시트(RootSheet.safari)
        case inApp
        /// 앱 안 X 글 화면(글 번호)
        case xPost(String)
    }

    /// X(트위터) 주소의 호스트(소문자, 정확히 같을 때만)
    static let xHosts: Set<String> = [
        "x.com", "www.x.com", "mobile.x.com",
        "twitter.com", "www.twitter.com", "mobile.twitter.com",
    ]

    /// 앞뒤 공백을 지운 http(s) 주소만. 그 밖의 scheme·잘못된 글은 nil(열지 않음).
    static func webURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    /// X(트위터) 주소인지(호스트만 본다)
    static func isX(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return xHosts.contains(host)
    }

    /// X 글 주소면 글 번호. "/<계정>/status/<번호>", "/i/status/<번호>", "/i/web/status/<번호>"(statuses도), 뒤에 /photo/1 등이
    /// 붙어도 된다. 그 밖(계정·검색·아티클 주소)은 nil.
    static func xStatusID(_ url: URL) -> String? {
        guard isX(url) else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        guard let i = parts.firstIndex(where: { $0 == "status" || $0 == "statuses" }), i >= 1, i + 1 < parts.count else {
            return nil
        }
        let id = parts[i + 1]
        return XPostContent.isStatusID(id) ? id : nil
    }

    /// 글로 된 주소가 X 글 주소면 글 번호
    static func xStatusID(_ raw: String) -> String? {
        webURL(raw).flatMap(xStatusID)
    }

    /// 이 주소를 어디서 열지
    static func destination(_ url: URL) -> Destination {
        if let id = xStatusID(url) { return .xPost(id) }
        return .inApp
    }

    // MARK: 여는 곳 이름(한 규칙)
    // X 글 주소는 앱 안 X 글 화면으로 가므로 "X 글 보기", 그 밖은 출처별 이름("원문 보기" 등) / 꾹 누르기 메뉴 "원문 열기".

    /// 주 버튼·꾹 누르기 메뉴 이름(X 글 주소일 때)
    static let xPostTitle = "X 글 보기"
    /// 꾹 누르기 메뉴 이름(X 글이 아닌 주소)
    static let sourceMenuTitle = "원문 열기"

    /// 꾹 누르기 메뉴의 여는 항목 이름: X 글 주소면 "X 글 보기", 아니면 "원문 열기"(Hacker News 글이 x.com을 가리킬 때도 맞게).
    static func menuTitle(_ raw: String) -> String {
        xStatusID(raw) != nil ? xPostTitle : sourceMenuTitle
    }

    /// 꾹 누르기 메뉴 기호: X 글은 앱 안 화면이라 말풍선, 그 밖은 바깥으로 나가는 화살표
    static func menuSymbol(_ raw: String) -> String {
        xStatusID(raw) != nil ? "text.bubble" : "arrow.up.right"
    }
}
