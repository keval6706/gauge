import Foundation
import Testing

@testable import NetworkFeature

/// `text` with every "\n" turned into the CRLF HTTP uses.
private func http(_ text: String) -> Data {
    Data(text.replacingOccurrences(of: "\n", with: "\r\n").utf8)
}

@Suite struct HTTPResponseTests {
    @Test func parsesTheStatusLineHeadersAndBody() throws {
        let response = try HTTPResponse.parse(
            http("HTTP/1.1 200 OK\nContent-Type: application/json\nContent-Length: 2\n\n{}"))
        #expect(response.status == 200)
        #expect(response.headers["content-type"] == "application/json")
        #expect(response.body == Data("{}".utf8))
    }

    @Test func trimsTheBodyToContentLength() throws {
        let response = try HTTPResponse.parse(http("HTTP/1.1 200 OK\nContent-Length: 2\n\n{}junk"))
        #expect(response.body == Data("{}".utf8))
    }

    @Test func rejectsATruncatedBody() {
        #expect(throws: PublicAddressError.malformedResponse) {
            try HTTPResponse.parse(http("HTTP/1.1 200 OK\nContent-Length: 10\n\n{}"))
        }
    }

    @Test func readsABodyWithoutContentLengthToTheEnd() throws {
        let response = try HTTPResponse.parse(http("HTTP/1.0 200 OK\nConnection: close\n\n{\"a\":1}"))
        #expect(response.body == Data("{\"a\":1}".utf8))
    }

    @Test func decodesAChunkedBody() throws {
        let response = try HTTPResponse.parse(
            http("HTTP/1.1 200 OK\nTransfer-Encoding: chunked\n\n4\n{\"a\"\n3;ext=1\n:1}\n0\n\n"))
        #expect(response.body == Data("{\"a\":1}".utf8))
    }

    @Test func rejectsABrokenChunk() {
        #expect(throws: PublicAddressError.malformedResponse) {
            try HTTPResponse.parse(http("HTTP/1.1 200 OK\nTransfer-Encoding: chunked\n\nZZ\n{}\n0\n\n"))
        }
        #expect(throws: PublicAddressError.malformedResponse) {
            try HTTPResponse.parse(http("HTTP/1.1 200 OK\nTransfer-Encoding: chunked\n\n9\n{}\n"))
        }
    }

    @Test func reportsANonOKStatus() throws {
        let response = try HTTPResponse.parse(http("HTTP/1.1 503 Service Unavailable\nContent-Length: 0\n\n"))
        #expect(response.status == 503)
        #expect(throws: PublicAddressError.httpStatus(503)) { try response.requireOK() }
    }

    @Test func reportsRateLimiting() throws {
        let response = try HTTPResponse.parse(http("HTTP/1.1 429 Too Many Requests\nRetry-After: 60\n\n"))
        #expect(response.status == 429)
        #expect(throws: PublicAddressError.rateLimited) { try response.requireOK() }
    }

    @Test(arguments: ["", "garbage", "HTTP/1.1 abc OK\n\n", "SMTP 200 OK\n\n", "HTTP/1.1 200 OK\nNo-Blank-Line"])
    func rejectsMalformedResponses(_ text: String) {
        #expect(throws: PublicAddressError.malformedResponse) { try HTTPResponse.parse(http(text)) }
    }

    /// Nothing that identifies the Mac or the app: no cookies, no User-Agent, only Accept.
    @Test func buildsAMinimalGetRequest() {
        let data = HTTPResponse.request(host: "example.com", path: "/a")
        let request = String(bytes: data, encoding: .utf8)
        #expect(
            request == "GET /a HTTP/1.1\r\nHost: example.com\r\nConnection: close\r\nAccept: application/json\r\n\r\n")
    }
}
