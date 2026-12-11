import Testing
@testable import SharedUI

@Suite struct LoadGateTests {
    @Test func loadsTheFirstTime() {
        var gate = LoadGate<String>()
        #expect(gate.start("A"))
    }

    @Test func comingBackAfterALoadDoesNotReload() {
        var gate = LoadGate<String>()
        _ = gate.start("A")
        #expect(gate.finish("A", current: "A"))
        #expect(!gate.start("A"))
    }

    @Test func newKeyReloads() {
        var gate = LoadGate<String>()
        _ = gate.start("A")
        _ = gate.finish("A", current: "A")
        #expect(gate.start("B"))
    }

    /// Switching A → B → A quickly: B's load was cut off, so A must load again.
    @Test func switchingBackBeforeTheOtherLoadFinishedReloads() {
        var gate = LoadGate<String>()
        _ = gate.start("A")
        _ = gate.finish("A", current: "A")
        _ = gate.start("B")
        #expect(gate.start("A"))
    }

    /// A slow load for the server you left must not replace the one you're on.
    @Test func staleResultIsDropped() {
        var gate = LoadGate<String>()
        _ = gate.start("B")
        _ = gate.start("A")
        #expect(!gate.finish("B", current: "A"))
        #expect(gate.finish("A", current: "A"))
        #expect(!gate.start("A"))
    }

    @Test func failedLoadIsRetried() {
        var gate = LoadGate<String>()
        _ = gate.start("A")
        #expect(gate.start("A"))
    }
}
