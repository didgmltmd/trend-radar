// 앱 안 X 글 화면의 받기·읽기 확인. 'iOS 빌드 확인'(맥 러너)이 앱 코드(ios/Shared/XPostContent.swift, LinkRouting.swift)와
// 함께 컴파일해 견본 표(tools/tests/fixtures/xpost-cases.json)를 돌린다. 앱 소스에 섞이지 않게 여기 둔다.
//   xcrun --sdk macosx swiftc -parse-as-library ios/Shared/XPostContent.swift ios/Shared/LinkRouting.swift \
//     tools/tests/xpost_check.swift -o xpost_check
//   ./xpost_check tools/tests/fixtures/xpost-cases.json
// 견본 표는 지어낸 글이다(X 원문을 저장소에 두지 않는다, 저장소 원칙 9). 세 부분:
//   tokens: 글 번호 → 받기 주소 token(JavaScript ((Number(id)/1e15)*Math.PI).toString(36)에서 0과 . 을 뺀 값을 node로 만든 것)
//   routes: 주소 → X 글 번호(없으면 null)
//   posts:  받은 JSON → 읽은 결과(본문·언어·작성자·사진·영상·링크·인용 글·아티클·긴 글 여부)
// 하나라도 어긋나면 0이 아닌 코드로 끝난다.
import Foundation

@main
enum XPostCheck {
    static var failures = 0

    static func fail(_ message: String) -> Never {
        print("  FAIL ", message)
        exit(1)
    }

    static func check(_ ok: Bool, _ message: @autoclosure () -> String) {
        if !ok {
            print("  FAIL ", message())
            failures += 1
        }
    }

    static func main() {
        guard CommandLine.arguments.count == 2 else { fail("사용: xpost_check <견본 표 json 경로>") }
        let path = CommandLine.arguments[1]
        guard let raw = FileManager.default.contents(atPath: path),
              let table = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else {
            fail("견본 표를 읽지 못함: \(path)")
        }
        let tokens = table["tokens"] as? [[String: Any]] ?? []
        let routes = table["routes"] as? [[String: Any]] ?? []
        let posts = table["posts"] as? [[String: Any]] ?? []
        guard !tokens.isEmpty, !routes.isEmpty, !posts.isEmpty else { fail("tokens·routes·posts 중 빈 것이 있음") }

        for row in tokens {
            guard let id = row["id"] as? String, let want = row["token"] as? String else { fail("tokens 줄 모양이 다름") }
            let got = XPostContent.token(for: id)
            check(got == want, "token \(id): \(got) (기대 \(want))")
        }

        for row in routes {
            guard let raw = row["url"] as? String else { fail("routes 줄 모양이 다름") }
            let want = row["id"] as? String
            let got = LinkRouting.xStatusID(raw)
            check(got == want, "주소 \(raw): \(got ?? "nil") (기대 \(want ?? "nil"))")
            let dest = LinkRouting.webURL(raw).map(LinkRouting.destination)
            let wantDest: LinkRouting.Destination = want.map { .xPost($0) } ?? .inApp
            check(dest == wantDest, "주소 \(raw): 여는 곳이 다름")
        }

        for row in posts {
            let name = row["name"] as? String ?? "?"
            guard let json = row["json"] as? [String: Any], let expect = row["expect"] as? [String: Any],
                  let kind = expect["kind"] as? String else { fail("posts 줄 모양이 다름: \(name)") }
            let data = try! JSONSerialization.data(withJSONObject: json)
            let parsed = XPostContent.parse(data: data)
            switch (kind, parsed) {
            case ("unavailable", .unavailable), ("invalid", .invalid):
                continue
            case ("post", .post(let post)):
                checkPost(post, expect, name)
            default:
                check(false, "\(name): 결과 종류가 다름(\(parsed), 기대 \(kind))")
            }
        }

        // 받기 주소: 숫자가 아닌 번호는 만들지 않는다
        check(XPostContent.requestURL(id: "12a") == nil, "숫자가 아닌 글 번호로 받기 주소를 만듦")
        check(XPostContent.requestURL(id: "20")?.query?.contains("token=6dq1a2xwd93") == true, "받기 주소에 token이 없음")

        if failures > 0 {
            print("실패 \(failures)개")
            exit(1)
        }
        print("통과: token \(tokens.count)개, 주소 \(routes.count)개, 글 \(posts.count)개")
    }

    static func checkPost(_ post: XPostContent, _ e: [String: Any], _ name: String) {
        if let text = e["text"] as? String {
            check(post.text == text, "\(name): 본문 \(post.text.debugDescription) (기대 \(text.debugDescription))")
        }
        if e.keys.contains("lang") {
            let want = e["lang"] as? String
            check(post.lang == want, "\(name): 언어 \(post.lang ?? "nil") (기대 \(want ?? "nil"))")
        }
        if let author = e["author"] as? [String], author.count == 3 {
            check(post.author.name == author[0] && post.author.handle == author[1]
                  && post.author.avatar?.absoluteString == author[2], "\(name): 작성자가 다름 \(post.author)")
        }
        if let n = e["photos"] as? Int {
            check(post.photos.count == n, "\(name): 사진 \(post.photos.count)장 (기대 \(n))")
        }
        if e.keys.contains("video") {
            if let v = e["video"] as? [String: Any] {
                if let got = post.video {
                    check(got.stream.absoluteString == v["stream"] as? String, "\(name): 영상 주소 \(got.stream)")
                    check(got.poster?.absoluteString == v["poster"] as? String, "\(name): 대표 사진 \(String(describing: got.poster))")
                    check(abs((got.aspect ?? 0) - ((v["aspect"] as? Double) ?? -1)) < 0.001, "\(name): 영상 비율 \(String(describing: got.aspect))")
                    check(got.isGIF == (v["gif"] as? Bool), "\(name): 움직이는 그림 여부")
                } else {
                    check(false, "\(name): 영상이 없음")
                }
            } else {
                check(post.video == nil, "\(name): 영상이 있으면 안 됨")
            }
        }
        if let links = e["links"] as? [String] {
            check(post.links.map(\.url) == links, "\(name): 링크 \(post.links.map(\.url)) (기대 \(links))")
        }
        if e.keys.contains("quoted") {
            if let q = e["quoted"] as? [String: Any] {
                if let got = post.quoted {
                    check(got.id == q["id"] as? String, "\(name): 인용 글 번호 \(got.id)")
                    check(got.text == q["text"] as? String, "\(name): 인용 글 본문 \(got.text.debugDescription)")
                    check(got.author.handle == q["handle"] as? String, "\(name): 인용 글 계정")
                    if let a = q["article"] as? [String], a.count == 3 {
                        check(got.article?.title == a[0] && got.article?.preview == a[1]
                              && got.article?.cover?.absoluteString == a[2], "\(name): 아티클이 다름 \(String(describing: got.article))")
                    }
                } else {
                    check(false, "\(name): 인용 글이 없음")
                }
            } else {
                check(post.quoted == nil, "\(name): 인용 글이 있으면 안 됨")
            }
        }
        if let alts = e["alts"] as? [String] {
            check(post.photos.compactMap(\.alt) == alts, "\(name): 대체 글 \(post.photos.compactMap(\.alt))")
        }
        if let raw = e["rawLang"] as? String {
            check(post.rawLang == raw, "\(name): 원래 언어 코드 \(post.rawLang ?? "nil")")
        }
        if let truncated = e["truncated"] as? Bool {
            check(post.isTruncated == truncated, "\(name): 긴 글 여부 \(post.isTruncated)")
        }
        if let likes = e["likes"] as? Int {
            check(post.likes == likes, "\(name): 좋아요 \(String(describing: post.likes))")
        }
        if let replies = e["replies"] as? Int {
            check(post.replies == replies, "\(name): 답글 \(String(describing: post.replies))")
        }
    }
}
