import Testing
@testable import Core

@MainActor
@Suite struct SerialQueueTests {
    @MainActor final class Log { var lines: [String] = [] }

    @Test func runsOperationsOneAtATime() async {
        let queue = SerialQueue()
        let log = Log()
        async let first: Void = queue.run {
            log.lines.append("a-start")
            for _ in 0..<20 { await Task.yield() }
            log.lines.append("a-end")
        }
        async let second: Void = queue.run {
            log.lines.append("b-start")
            log.lines.append("b-end")
        }
        _ = await (first, second)
        #expect(log.lines == ["a-start", "a-end", "b-start", "b-end"])
    }
}
