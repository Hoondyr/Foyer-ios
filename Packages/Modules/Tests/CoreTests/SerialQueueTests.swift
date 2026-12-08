import Testing
@testable import Core

@MainActor
@Suite struct SerialQueueTests {
    @Test func runsOperationsOneAtATime() async {
        let queue = SerialQueue()
        var log: [String] = []
        async let first: Void = queue.run {
            log.append("a-start")
            for _ in 0..<20 { await Task.yield() }
            log.append("a-end")
        }
        async let second: Void = queue.run {
            log.append("b-start")
            log.append("b-end")
        }
        _ = await (first, second)
        #expect(log == ["a-start", "a-end", "b-start", "b-end"])
    }
}
