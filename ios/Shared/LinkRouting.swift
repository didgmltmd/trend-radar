import Foundation

// 바깥 링크를 어디서 열지 정하는 규칙 하나(앱의 AppModel.openURL과 기술 카드 주 버튼 이름이 같이 쓴다).
// Foundation만 쓴다: Shared는 위젯에도 같이 컴파일되므로 UIKit(UIApplication)을 부르는 일은 앱 쪽이 한다.
//
// X(트위터) 글은 앱 안 사파리(SFSafariViewController)에서 열면 X의 로그인 벽("앱에서 이 게시물을 확인하세요")에 막힌다.
// 주인은 X 앱에만 로그인해 있으므로 X 주소는 시스템에 넘긴다(유니버설 링크 → X 앱, 앱이 없으면 사파리).
// 그 밖의 주소는 앱 안 사파리로 연다.

enum LinkRouting {
    enum Destination: Equatable {
        /// 앱 안 사파리 시트(RootSheet.safari)
        case inApp
        /// 시스템에 넘긴다(UIApplication.open → 유니버설 링크면 그 앱, 아니면 사파리)
        case system
    }

    /// 시스템에 넘기는 X(트위터) 주소의 호스트(소문자, 정확히 같을 때만)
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

    /// X(트위터) 글 주소인지(호스트만 본다)
    static func isX(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return xHosts.contains(host)
    }

    /// 글로 된 주소가 X(트위터) 글 주소인지. http(s)가 아니면 false.
    static func isX(_ raw: String) -> Bool {
        guard let url = webURL(raw) else { return false }
        return isX(url)
    }

    /// 이 주소를 어디서 열지
    static func destination(_ url: URL) -> Destination {
        isX(url) ? .system : .inApp
    }

    // MARK: 여는 곳 이름(한 규칙)
    // X 주소는 X 앱(없으면 사파리)으로 가므로 이름이 가는 곳을 말한다. 버튼은 "보기", 꾹 누르기 메뉴는 "열기".
    //   버튼(기술 카드 아래 띠 주 버튼, PrimaryAction): "X에서 보기" / 출처별 이름("원문 보기" 등)
    //   메뉴(꾹 누르기): "X에서 열기" / "원문 열기"

    /// 주 버튼 이름(X 주소일 때)
    static let xButtonTitle = "X에서 보기"
    /// 꾹 누르기 메뉴 이름(X 주소일 때)
    static let xMenuTitle = "X에서 열기"
    /// 꾹 누르기 메뉴 이름(X가 아닌 주소)
    static let sourceMenuTitle = "원문 열기"

    /// 꾹 누르기 메뉴의 여는 항목 이름: X 주소면 "X에서 열기", 아니면 "원문 열기"(Hacker News 글이 x.com을 가리킬 때도 맞게).
    static func menuTitle(_ raw: String) -> String {
        isX(raw) ? xMenuTitle : sourceMenuTitle
    }
}
