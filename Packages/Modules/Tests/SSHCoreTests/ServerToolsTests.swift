import Foundation
import Testing
@testable import SSHCore

@Suite struct ServerToolsTests {
    static let ps = """
          1 root 12 0.0 0.1 11000 /sbin/init splash
       4242 winoox 3 5.5 2.0 80000 /usr/bin/python3 app.py --port 8080
    """

    @Test func parsesProcesses() throws {
        let rows = Processes.parse(Self.ps)
        try #require(rows.count == 2)
        #expect(rows[1].pid == 4242)
        #expect(rows[1].user == "winoox")
        #expect(rows[1].cpuSeconds == 3)
        #expect(rows[1].memoryPercent == 2.0)
        #expect(rows[1].residentKB == 80000)
        #expect(rows[1].command == "/usr/bin/python3 app.py --port 8080")
        #expect(rows[1].name == "python3")
    }

    @Test func parsesBusyBoxFallback() throws {
        let rows = Processes.parse("  7 root 1.5 0.3 900 sh")
        try #require(rows.count == 1)
        #expect(rows[0].cpuSeconds == nil)
        #expect(rows[0].cpuPercent == 1.5)
        #expect(rows[0].command == "sh")
    }

    @Test func liveCPUIsTopStyle() {
        let before = [ProcessRow(pid: 5, user: "a", cpuSeconds: 10, cpuPercent: 1, memoryPercent: 0, residentKB: 0, command: "x")]
        let now = [
            ProcessRow(pid: 5, user: "a", cpuSeconds: 13, cpuPercent: 1, memoryPercent: 0, residentKB: 0, command: "x"),
            ProcessRow(pid: 6, user: "a", cpuSeconds: 1, cpuPercent: 7, memoryPercent: 0, residentKB: 0, command: "y"),
        ]
        let live = Processes.withLiveCPU(previous: before, current: now, elapsed: 3)
        #expect(live[0].cpuPercent == 100)
        #expect(live[1].cpuPercent == 7)
    }

    @Test func sortsAndSearches() {
        let rows = Processes.parse(Self.ps)
        #expect(Processes.sorted(rows, by: .memory).first?.pid == 4242)
        #expect(Processes.sorted(rows, by: .cpu).first?.pid == 4242)
        #expect(Processes.filtered(rows, search: "PYTHON").map(\.pid) == [4242])
        #expect(Processes.filtered(rows, search: " ").count == 2)
    }

    @Test func killOutcomes() {
        #expect(Processes.killOutcome("@@exit 0") == .done)
        #expect(Processes.killOutcome("bash: kill: (99) - Operation not permitted\n@@exit 1") == .notPermitted)
        #expect(Processes.killOutcome("bash: kill: (99) - No such process\n@@exit 1") == .gone)
        #expect(Processes.killCommand(pid: 99, signal: .kill).contains("kill -KILL 99"))
        #expect(Processes.sudoKillCommand(pid: 99, signal: .term) == "sudo kill -TERM 99")
    }

    @Test func parsesAptUpdates() {
        let check = SystemUpdates.parse("@@manager apt\nListing...\nopenssl/jammy-updates 3.0.2-0ubuntu1.18 amd64 [upgradable from: 3.0.2-0ubuntu1.17]\n@@reboot")
        #expect(check.manager == .apt)
        #expect(check.updates == [PackageUpdate(name: "openssl", current: "3.0.2-0ubuntu1.17", available: "3.0.2-0ubuntu1.18")])
        #expect(check.restartRequired)
    }

    @Test func parsesDnfUpdates() {
        let check = SystemUpdates.parse("@@manager dnf\n\nkernel.x86_64  6.8.9-300.fc40  updates\nObsoleting Packages\ngrub2.noarch 1:2.06 updates\n")
        #expect(check.manager == .dnf)
        #expect(check.updates.map(\.name) == ["kernel"])
        #expect(check.updates.first?.available == "6.8.9-300.fc40")
        #expect(!check.restartRequired)
    }

    @Test func parsesPacmanUpdates() {
        let check = SystemUpdates.parse("@@manager pacman\nlinux 6.8.1 -> 6.8.2")
        #expect(check.updates == [PackageUpdate(name: "linux", current: "6.8.1", available: "6.8.2")])
    }

    @Test func noManager() {
        let check = SystemUpdates.parse("")
        #expect(check.manager == nil)
        #expect(check.updates.isEmpty)
    }

    @Test func upgradeAndPowerCommands() {
        #expect(SystemUpdates.upgradeCommand(.dnf) == "sudo dnf upgrade")
        #expect(SystemUpdates.upgradeCommand(.apt) == "sudo apt-get update && sudo apt-get upgrade")
        #expect(Power.reboot.command == "sudo systemctl reboot")
        #expect(Power.shutDown.command == "sudo systemctl poweroff")
    }
}
