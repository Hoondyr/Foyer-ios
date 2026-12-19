import Foundation
import Testing
@testable import SSHCore

@Suite struct JournalTests {
    @Test func journalCommands() {
        let system = Journal.command(source: .system, range: .recent, after: nil, asRoot: true)
        #expect(system == "command -v journalctl >/dev/null 2>&1 || echo @@none; journalctl -o json --no-pager -n 500; true")
        let auth = Journal.command(source: .auth, range: .hour, after: nil, limit: 200, asRoot: false)
        #expect(auth.contains("{ sudo -n journalctl -o json --no-pager SYSLOG_FACILITY=4 SYSLOG_FACILITY=10 -n 200 --since=-1h 2>/dev/null"
            + " || journalctl -o json --no-pager SYSLOG_FACILITY=4 SYSLOG_FACILITY=10 -n 200 --since=-1h 2>/dev/null; }; true"))
        #expect(Journal.command(source: .kernel, range: .boot, after: nil, asRoot: true).contains("journalctl -o json --no-pager -k -n 500 -b;"))
        let unit = Journal.command(source: .unit("it's.service", user: false), range: .today, after: nil, asRoot: true)
        #expect(unit.contains("-u 'it'\\''s.service' -n 500 --since=today"))
        let following = Journal.command(source: .unit("a.service", user: true), range: .today, after: "s=1;i=2", asRoot: false)
        #expect(following.contains("journalctl -o json --no-pager --user-unit 'a.service' --after-cursor='s=1;i=2'; true"))
        #expect(!following.contains("sudo"))
        #expect(!following.contains("-n 500"))
    }

    static let lines = """
    {"__CURSOR":"c1","__REALTIME_TIMESTAMP":"1766134800000000","PRIORITY":"6","SYSLOG_IDENTIFIER":"sshd","_PID":"812","MESSAGE":"Accepted publickey for me"}
    {"__CURSOR":"c2","__REALTIME_TIMESTAMP":"1766134801000000","PRIORITY":"3","_COMM":"nginx","MESSAGE":[104,105,255]}
    {"__CURSOR":"c3","__REALTIME_TIMESTAMP":"1766134802000000","PRIORITY":"4","_TRANSPORT":"kernel"}
    Hint: You are currently not seeing messages from other users and the system.
    {"__CURSOR":"c4","__REALTIME_TIMESTAMP":"1766134803000000","SYSLOG_IDENTIFIER":"cron","MESSAGE":"job ran"}
    """

    @Test func parsesJSONLines() {
        let read = Journal.parse(Self.lines)
        #expect(!read.unavailable)
        #expect(read.entries.map(\.cursor) == ["c1", "c2", "c3", "c4"])
        let first = read.entries[0]
        #expect(first.identifier == "sshd" && first.pid == 812 && first.priority == 6 && first.message == "Accepted publickey for me")
        #expect(first.date == Date(timeIntervalSince1970: 1_766_134_800))
        #expect(read.entries[1].identifier == "nginx" && read.entries[1].message.hasPrefix("hi"))
        #expect(read.entries[2].identifier == "kernel" && read.entries[2].message == "")
        #expect(read.entries[3].priority == 6)
    }

    @Test func countsAndFilters() {
        let entries = Journal.parse(Self.lines).entries
        let counts = Journal.counts(entries)
        #expect(counts.warnings == 2 && counts.errors == 1)
        #expect(Journal.filtered(entries, level: .errors, search: "").map(\.cursor) == ["c2"])
        #expect(Journal.filtered(entries, level: .warnings, search: "").map(\.cursor) == ["c2", "c3"])
        #expect(Journal.filtered(entries, level: .all, search: "CRON").map(\.cursor) == ["c4"])
        #expect(Journal.filtered(entries, level: .all, search: "publickey").map(\.cursor) == ["c1"])
    }

    @Test func noJournalctl() {
        #expect(Journal.parse("@@none\n").unavailable)
        #expect(Journal.parse("@@none\n").entries.isEmpty)
    }
}
