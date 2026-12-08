import Foundation

// X 글 한 개의 본문·사진·영상·인용 글(앱 안 X 글 화면, XPostView). Foundation만 쓴다(tools/tests/xpost_check.swift가
// 이 파일만 따로 컴파일해 견본 표로 확인한다).
//
// 받는 곳: X가 바깥 사이트에 글을 붙일 때 쓰는 공개 주소(cdn.syndication.twimg.com/tweet-result). 로그인이 필요 없다.
// 앱이 기기에서 X에 바로 묻는다: X 원문은 우리 저장소·gh-pages를 거치지 않는다(저장소 원칙 9).
// 공식 API가 아니라 X가 형식을 바꾸거나 막으면 받기가 실패한다. 그때 화면은 피드의 한국어 한 줄 요약으로 물러선다.
//
// 알려진 한계: 긴 글(note_tweet)은 앞부분(약 280자)만 온다(isTruncated). 비공개 계정 글·지운 글은 오지 않는다(unavailable).

struct XPostContent: Equatable, Sendable {
    struct Author: Equatable, Sendable {
        var name: String?
        var handle: String?          // "@" 없이
        var avatar: URL?
    }

    struct Photo: Equatable, Sendable {
        var url: URL
        var width: Int?
        var height: Int?
        /// 글쓴이가 단 대체 글(VoiceOver가 읽는다)
        var alt: String? = nil
    }

    struct Video: Equatable, Sendable {
        var poster: URL?
        var stream: URL              // HLS(m3u8)가 있으면 그것, 없으면 가장 큰 mp4
        var aspect: Double?          // 너비 ÷ 높이
        var isGIF: Bool
    }

    struct Link: Equatable, Sendable {
        var display: String          // "github.com/foo/bar"
        var url: String              // 실제 주소(t.co가 아닌 expanded_url)
    }

    /// X 아티클(긴 글 기능). 본문은 로그인 없이 받을 수 없어 제목·앞부분만 있다.
    struct Article: Equatable, Sendable {
        var title: String?
        var preview: String?
        var cover: URL?
    }

    var id: String
    var author: Author
    /// 화면에 보일 본문: 답글 앞 @멘션·사진 t.co 주소를 빼고, 링크 t.co는 보이는 주소로 바꾸고, HTML 낱자(&amp; 등)를 푼 글
    var text: String
    /// X가 붙인 언어 코드("en", "ja" …). 알 수 없으면 nil("und"·"zxx"·"qme" 같은 값 포함)
    var lang: String?
    /// X가 붙인 그대로의 언어 코드(소문자). 번역할지 정할 때 und(모름)·qst(너무 짧음)·zxx(글자 없음)·qht(해시태그만)를 가른다.
    var rawLang: String?
    var createdAt: String?
    var likes: Int?
    var replies: Int?
    var photos: [Photo]
    var video: Video?
    var links: [Link]
    var article: Article?
    /// 긴 글이라 본문 앞부분만 받았는지
    var isTruncated: Bool
    /// 인용한 글(한 겹만). 재귀 구조라 배열로 둔다(0개 또는 1개).
    var quotedPosts: [XPostContent]

    var quoted: XPostContent? { quotedPosts.first }

    /// 받은 결과
    enum Parsed: Equatable, Sendable {
        case post(XPostContent)
        /// 지웠거나 비공개·정지된 글(X가 TweetTombstone으로 답함)
        case unavailable
        /// 모양이 예상과 다름(X가 형식을 바꿈 등)
        case invalid
    }

    // MARK: 주소

    /// 받기 주소. id가 숫자가 아니면 nil.
    static func requestURL(id: String) -> URL? {
        guard isStatusID(id) else { return nil }
        var c = URLComponents(string: "https://cdn.syndication.twimg.com/tweet-result")
        c?.queryItems = [
            URLQueryItem(name: "id", value: id),
            URLQueryItem(name: "lang", value: "en"),
            URLQueryItem(name: "token", value: token(for: id)),
        ]
        return c?.url
    }

    /// 글 번호 모양(숫자 1~20자리)
    static func isStatusID(_ s: String) -> Bool {
        !s.isEmpty && s.count <= 20 && s.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// 받기 주소의 token. X 웹 임베드 코드와 같은 식: ((Number(id) / 1e15) * π).toString(36)에서 '0'과 '.'을 뺀 것.
    /// JavaScript의 Number.prototype.toString(36)(V8 DoubleToRadixCString)을 그대로 옮겼다.
    /// 지금은 X가 값을 검사하지 않지만(빈 값만 거절), 검사하게 돼도 맞도록 같은 값을 만든다.
    static func token(for id: String) -> String {
        guard let n = Double(id) else { return "0" }
        let s = jsRadixString((n / 1e15) * Double.pi, radix: 36)
        return s.filter { $0 != "0" && $0 != "." }
    }

    /// V8 DoubleToRadixCString(양수·2^53 미만 정수부)
    static func jsRadixString(_ input: Double, radix: Int) -> String {
        let chars = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        let negative = input < 0
        let value = abs(input)
        var integer = value.rounded(.down)
        var fraction = value - integer
        var delta = max(0.5 * (value.nextUp - value), Double(0).nextUp)
        var fractionDigits: [Character] = []
        let r = Double(radix)
        if fraction >= delta {
            repeat {
                fraction *= r
                delta *= r
                let digit = Int(fraction)
                fractionDigits.append(chars[digit])
                fraction -= Double(digit)
                if fraction > 0.5 || (fraction == 0.5 && (digit & 1) == 1) {
                    if fraction + delta > 1 {
                        // 반올림해 올리고 끝낸다
                        while true {
                            guard let last = fractionDigits.popLast() else {
                                integer += 1
                                break
                            }
                            let d = chars.firstIndex(of: last) ?? 0
                            if d + 1 < radix {
                                fractionDigits.append(chars[d + 1])
                                break
                            }
                        }
                        break
                    }
                }
            } while fraction >= delta
        }
        var integerDigits: [Character] = []
        repeat {
            let remainder = integer.truncatingRemainder(dividingBy: r)
            integerDigits.append(chars[Int(remainder)])
            integer = (integer - remainder) / r
        } while integer > 0
        var out = negative ? "-" : ""
        out += String(integerDigits.reversed())
        if !fractionDigits.isEmpty { out += "." + String(fractionDigits) }
        return out
    }

    // MARK: 읽기

    /// 받은 JSON 본문을 읽는다. 빈 객체("{}")·모양이 다름은 invalid, TweetTombstone은 unavailable.
    static func parse(data: Data) -> Parsed {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .invalid }
        return parse(obj)
    }

    static func parse(_ obj: [String: Any]) -> Parsed {
        let kind = obj["__typename"] as? String
        if kind == "TweetTombstone" || kind == "TweetUnavailable" { return .unavailable }
        guard let post = post(obj, depth: 0) else { return .invalid }
        return .post(post)
    }

    private static func post(_ obj: [String: Any], depth: Int) -> XPostContent? {
        guard let id = obj["id_str"] as? String, isStatusID(id), let raw = obj["text"] as? String else { return nil }
        let user = obj["user"] as? [String: Any] ?? [:]
        let entities = obj["entities"] as? [String: Any] ?? [:]
        let urlEntities = entities["urls"] as? [[String: Any]] ?? []
        let mediaEntities = entities["media"] as? [[String: Any]] ?? []

        var quotedPosts: [XPostContent] = []
        if depth == 0, let q = obj["quoted_tweet"] as? [String: Any], let quoted = post(q, depth: 1) {
            quotedPosts = [quoted]
        }

        let quotedID = quotedPosts.first?.id
        let links = links(urlEntities, excludingStatus: quotedID)
        let text = displayText(raw, range: obj["display_text_range"] as? [Any],
                               urls: urlEntities, media: mediaEntities, quotedID: quotedID)

        return XPostContent(
            id: id,
            author: Author(name: clean(user["name"] as? String),
                           handle: clean(user["screen_name"] as? String),
                           avatar: (user["profile_image_url_https"] as? String).flatMap(avatarURL)),
            text: text,
            lang: language(obj["lang"] as? String),
            rawLang: clean(obj["lang"] as? String)?.lowercased(),
            createdAt: clean(obj["created_at"] as? String),
            likes: int(obj["favorite_count"]),
            replies: int(obj["conversation_count"]) ?? int(obj["reply_count"]),
            photos: photos(obj),
            video: video(obj),
            links: links,
            article: article(obj["article"] as? [String: Any]),
            isTruncated: obj["note_tweet"] != nil,
            quotedPosts: quotedPosts
        )
    }

    /// 본문: display_text_range(유니코드 스칼라 단위, HTML 낱자를 풀기 전 글 기준 — 실제 응답 30건으로 확인)로 자르고,
    /// 사진·영상 t.co와 인용한 글로 가는 t.co(인용 카드가 보이므로)는 빼고, 링크 t.co는 보이는 주소로 바꾼다.
    static func displayText(_ raw: String, range: [Any]?, urls: [[String: Any]], media: [[String: Any]],
                            quotedID: String? = nil) -> String {
        var scalars = Array(raw.unicodeScalars)
        if let range, range.count == 2, let start = int(range[0]), let end = int(range[1]),
           start >= 0, start <= end, end <= scalars.count {
            scalars = Array(scalars[start..<end])
        }
        var text = String(String.UnicodeScalarView(scalars))
        for m in media {
            if let short = m["url"] as? String, !short.isEmpty {
                text = text.replacingOccurrences(of: short, with: "")
            }
        }
        for u in urls {
            guard let short = u["url"] as? String, !short.isEmpty else { continue }
            if let quotedID, let expanded = u["expanded_url"] as? String, let url = URL(string: expanded),
               LinkRouting.xStatusID(url) == quotedID {
                text = text.replacingOccurrences(of: short, with: "")
                continue
            }
            let shown = clean(u["display_url"] as? String) ?? clean(u["expanded_url"] as? String) ?? short
            text = text.replacingOccurrences(of: short, with: shown)
        }
        text = unescapeHTML(text)
        // 사진 주소를 뺀 자리에 남는 끝 공백·빈 줄 정리
        let lines = text.components(separatedBy: "\n").map { line -> String in
            var l = line
            while l.last == " " { l.removeLast() }
            return l
        }
        text = lines.joined(separator: "\n")
        while text.contains("\n\n\n") { text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// X가 본문에 남기는 HTML 낱자 다섯 가지만 푼다(&amp;는 마지막: "&amp;lt;"가 "<"가 되지 않게).
    static func unescapeHTML(_ s: String) -> String {
        s.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    /// 글에 걸린 바깥 링크(같은 주소는 한 번). 인용한 글로 가는 X 주소는 인용 카드가 보이므로 뺀다.
    private static func links(_ entities: [[String: Any]], excludingStatus quotedID: String?) -> [Link] {
        var seen = Set<String>()
        var out: [Link] = []
        for e in entities {
            guard let expanded = clean(e["expanded_url"] as? String), LinkRouting.webURL(expanded) != nil else { continue }
            if let quotedID, let url = URL(string: expanded), LinkRouting.xStatusID(url) == quotedID { continue }
            guard seen.insert(expanded).inserted else { continue }
            out.append(Link(display: clean(e["display_url"] as? String) ?? expanded, url: expanded))
        }
        return out
    }

    private static func photos(_ obj: [String: Any]) -> [Photo] {
        let details = (obj["mediaDetails"] as? [[String: Any]] ?? []).filter { ($0["type"] as? String) == "photo" }
        // 대체 글은 mediaDetails에만 있다(사진 주소로 맞춘다)
        var alts: [String: String] = [:]
        for m in details {
            if let s = m["media_url_https"] as? String, let alt = clean(m["ext_alt_text"] as? String) { alts[s] = alt }
        }
        var out: [Photo] = []
        for p in obj["photos"] as? [[String: Any]] ?? [] {
            guard let s = p["url"] as? String, let url = httpsURL(s) else { continue }
            out.append(Photo(url: url, width: int(p["width"]), height: int(p["height"]), alt: alts[s]))
        }
        if out.isEmpty {
            // photos가 없고 mediaDetails에만 사진이 있는 모양
            for m in details {
                guard let s = m["media_url_https"] as? String, let url = httpsURL(s) else { continue }
                let info = m["original_info"] as? [String: Any]
                out.append(Photo(url: url, width: int(info?["width"]), height: int(info?["height"]), alt: alts[s]))
            }
        }
        return out
    }

    private static func video(_ obj: [String: Any]) -> Video? {
        let details = (obj["mediaDetails"] as? [[String: Any]] ?? []).first {
            let t = $0["type"] as? String
            return t == "video" || t == "animated_gif"
        }
        let isGIF = (details?["type"] as? String) == "animated_gif"
        var candidates: [(type: String, url: URL, bitrate: Int)] = []
        if let v = obj["video"] as? [String: Any] {
            for variant in v["variants"] as? [[String: Any]] ?? [] {
                guard let src = variant["src"] as? String, let url = httpsURL(src) else { continue }
                candidates.append(((variant["type"] as? String) ?? "", url, 0))
            }
        }
        if let info = details?["video_info"] as? [String: Any] {
            for variant in info["variants"] as? [[String: Any]] ?? [] {
                guard let src = variant["url"] as? String, let url = httpsURL(src) else { continue }
                candidates.append(((variant["content_type"] as? String) ?? "", url, int(variant["bitrate"]) ?? 0))
            }
        }
        let stream = candidates.first { $0.type.lowercased().contains("mpegurl") }?.url
            ?? candidates.filter { $0.type == "video/mp4" }.max { $0.bitrate < $1.bitrate }?.url
        guard let stream else { return nil }

        let v = obj["video"] as? [String: Any]
        let poster = (v?["poster"] as? String).flatMap(httpsURL)
            ?? (details?["media_url_https"] as? String).flatMap(httpsURL)
        var aspect: Double?
        let ratio = (v?["aspectRatio"] as? [Any]) ?? ((details?["video_info"] as? [String: Any])?["aspect_ratio"] as? [Any])
        if let ratio, ratio.count == 2, let w = int(ratio[0]), let h = int(ratio[1]), w > 0, h > 0 {
            aspect = Double(w) / Double(h)
        }
        return Video(poster: poster, stream: stream, aspect: aspect, isGIF: isGIF)
    }

    private static func article(_ obj: [String: Any]?) -> Article? {
        guard let obj else { return nil }
        let title = clean(obj["title"] as? String)
        let preview = clean(obj["preview_text"] as? String).map(unescapeHTML)
        let media = (obj["cover_media"] as? [String: Any])?["media_info"] as? [String: Any]
        let cover = (media?["original_img_url"] as? String).flatMap(httpsURL)
        guard title != nil || preview != nil else { return nil }
        return Article(title: title, preview: preview, cover: cover)
    }

    // MARK: 작은 도구

    /// 작은 프로필 사진(_normal 48px)을 화면용 _bigger(73px)로 바꾼다.
    private static func avatarURL(_ s: String) -> URL? {
        httpsURL(s.replacingOccurrences(of: "_normal.", with: "_bigger."))
    }

    private static func httpsURL(_ s: String) -> URL? {
        guard let url = URL(string: s.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https" else { return nil }
        return url
    }

    /// 번역 원문 언어로 쓸 수 있는 코드만(두세 글자 + 지역 꼬리 허용). und·zxx·qme·qht 같은 X 내부 값은 nil.
    static func language(_ raw: String?) -> String? {
        guard let s = clean(raw)?.lowercased() else { return nil }
        let base = s.split(separator: "-").first.map(String.init) ?? s
        guard (2...3).contains(base.count), base.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        if ["und", "zxx", "art"].contains(base) || base.hasPrefix("q") && base.count == 3 { return nil }
        return s
    }

    private static func clean(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    private static func int(_ v: Any?) -> Int? {
        switch v {
        case let n as Int: return n
        case let n as Double: return n.isFinite ? Int(n) : nil
        case let n as NSNumber: return n.intValue
        case let s as String: return Int(s)
        default: return nil
        }
    }
}
