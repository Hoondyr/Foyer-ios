import Testing
@testable import SharedUI

@Suite struct LoadGateTests {
    @Test func loadsTheFirstTime() {
        #expect(LoadGate<Int>().needsLoad(1))
    }

    @Test func sameKeyAgainDoesNotReload() {
        var gate = LoadGate<Int>()
        gate.markLoaded(1)
        #expect(!gate.needsLoad(1))
    }

    @Test func newKeyReloads() {
        var gate = LoadGate<Int>()
        gate.markLoaded(1)
        #expect(gate.needsLoad(2))
    }
}
