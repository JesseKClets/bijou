import BijouCore
import Foundation
import Testing

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func request(_ method: String, _ path: String, body: String = "") throws -> HTTPRequest {
    let text = "\(method) \(path) HTTP/1.1\r\nHost: tv\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)"
    guard case .complete(let request) = HTTPRequest.parse(Data(text.utf8)) else {
        throw CocoaError(.coderReadCorrupt)
    }
    return request
}

@Test func aLinkIsReceivedOnce() throws {
    var pairing = Pairing(now: start)
    let path = "/" + pairing.code
    let form = try request("POST", path, body: "link=stremio%3A%2F%2Fa.test%2Fk%7C1%2Bx%2Fmanifest.json")
    #expect(pairing.answer(try request("GET", path), now: start) == .form)
    let address = try AddonAddress(pasted: "https://a.test/k|1+x/manifest.json")
    #expect(pairing.answer(form, now: start) == .received(address))
    #expect(pairing.answer(form, now: start) == .expired)
    #expect(pairing.answer(try request("GET", path), now: start) == .expired)
}

@Test func aBadLinkCanBeTriedAgain() throws {
    var pairing = Pairing(now: start)
    let path = "/" + pairing.code
    #expect(pairing.answer(try request("POST", path, body: "link=+"), now: start) == .badLink(.empty))
    #expect(pairing.answer(try request("POST", path, body: "x=1"), now: start) == .badLink(.empty))
    #expect(pairing.answer(try request("POST", path, body: "link=hello"), now: start) == .badLink(.notALink))
    #expect(pairing.answer(try request("GET", path), now: start) == .form)
}

@Test func theCodeIsNeededAndExpires() throws {
    var pairing = Pairing(now: start)
    #expect(pairing.code.count == 10)
    #expect(Pairing(now: start).code != pairing.code)
    for path in ["/", "/favicon.ico", "/" + pairing.code + "x"] {
        #expect(pairing.answer(try request("GET", path), now: start) == .notFound)
    }
    let late = start.addingTimeInterval(Pairing.lifetime)
    #expect(pairing.answer(try request("GET", "/" + pairing.code), now: late) == .expired)
}

@Test func requestsArriveInPieces() {
    let whole = Data("POST /a HTTP/1.1\r\ncontent-length: 6\r\n\r\nlink=x".utf8)
    for count in 0..<whole.count { #expect(HTTPRequest.parse(whole.prefix(count)) == .incomplete) }
    guard case .complete(let request) = HTTPRequest.parse(whole) else {
        Issue.record("not complete")
        return
    }
    #expect(request.formField("link") == "x")
}

@Test(arguments: [
    "hello\r\n\r\n", "GET / FTP/1\r\n\r\n", "POST / HTTP/1.1\r\nContent-Length: -1\r\n\r\n",
    "POST / HTTP/1.1\r\nContent-Length: 99999999\r\n\r\n", String(repeating: "a", count: 70_000),
])
func strangeRequestsAreRefused(text: String) {
    #expect(HTTPRequest.parse(Data(text.utf8)) == .invalid)
}
