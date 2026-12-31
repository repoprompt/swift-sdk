#if !os(Linux)
import Foundation
import Testing

@testable import MCP

private struct ByteArraySequence: AsyncSequence, Sendable {
    typealias Element = UInt8
    let bytes: [UInt8]

    struct AsyncIterator: AsyncIteratorProtocol {
        var index = 0
        let bytes: [UInt8]
        mutating func next() async throws -> UInt8? {
            guard index < bytes.count else { return nil }
            defer { index += 1 }
            return bytes[index]
        }
    }

    func makeAsyncIterator() -> AsyncIterator {
        AsyncIterator(bytes: bytes)
    }
}

@Suite("SSE Event Stream Parser Tests")
struct SSEParserTests {
    private func parse(_ raw: String) async throws -> [ClientSSEEvent] {
        var results: [ClientSSEEvent] = []
        for try await event in ClientSSEEventStream(bytes: ByteArraySequence(bytes: Array(raw.utf8))) {
            results.append(event)
        }
        return results
    }

    @Test("Parses single and multi-line data events across LF, CRLF, and CR")
    func parsesLineEndingsAndMultilineData() async throws {
        let payload = "\u{FEFF}: keepalive\r\nevent: message\r\nid: 42\r\nretry: 1500\r\ndata: line1\ndata: line2\r\r"
        let events = try await parse(payload)
        #expect(events.count == 1)
        #expect(events[0] == ClientSSEEvent(id: "42", event: "message", data: "line1\nline2", retry: 1500))
    }

    @Test("Ignores NUL in id and non-numeric retry values")
    func validatesIdAndRetryFields() async throws {
        let payload = "id: bad\0id\nretry: 12ms\ndata: ok\n\n"
        let events = try await parse(payload)
        #expect(events == [ClientSSEEvent(id: nil, event: nil, data: "ok", retry: nil)])
    }

    @Test("Preserves priming events with id/retry and empty data")
    func preservesPrimingEvent() async throws {
        let payload = "id: prime-1\nretry: 2000\n\ndata: second\n\n"
        let events = try await parse(payload)
        #expect(events == [
            ClientSSEEvent(id: "prime-1", event: nil, data: "", retry: 2000),
            ClientSSEEvent(id: nil, event: nil, data: "second", retry: nil),
        ])
    }
}
#endif
