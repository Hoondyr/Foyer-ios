import Core
import Foundation
import Testing
@testable import SSHCore

private func freshDefaults() -> UserDefaults {
    UserDefaults(suiteName: "SSHCoreTests.\(UUID().uuidString)")!
}

@Suite struct SSHKeyStoreTests {
    @Test func addKeepsPrivateKeyInSecrets() throws {
        let defaults = freshDefaults()
        let secrets = InMemorySecretStore()
        let store = SSHKeyStore(defaults: defaults, secrets: secrets)
        let record = SSHKeyRecord(name: "Laptop", kind: .ed25519, publicKey: "ssh-ed25519 AAAA foyer")
        try store.add(record, privateKey: "-----BEGIN OPENSSH PRIVATE KEY-----\nabc", passphrase: "pw")
        #expect(store.keys() == [record])
        #expect(store.privateKey(for: record.id) == SSHPrivateKey(pem: "-----BEGIN OPENSSH PRIVATE KEY-----\nabc", passphrase: "pw"))
        #expect(try secrets.secret(for: "ssh.key.\(record.id.uuidString)") != nil)
        let saved = String(decoding: defaults.data(forKey: "ssh.keys") ?? Data(), as: UTF8.self)
        #expect(!saved.contains("BEGIN OPENSSH"))
        #expect(!saved.contains("pw"))
    }

    @Test func removeDeletesSecrets() throws {
        let secrets = InMemorySecretStore()
        let store = SSHKeyStore(defaults: freshDefaults(), secrets: secrets)
        let record = SSHKeyRecord(name: "Laptop", kind: .rsa, publicKey: "ssh-rsa AAAA foyer")
        try store.add(record, privateKey: "pem", passphrase: "pw")
        try store.remove(record.id)
        #expect(store.keys().isEmpty)
        #expect(store.privateKey(for: record.id) == nil)
        #expect(try secrets.secret(for: "ssh.passphrase.\(record.id.uuidString)") == nil)
    }
}

@Suite struct HostKeyTrustTests {
    @Test func firstConnectIsUnknown() {
        #expect(HostKeyTrust(defaults: freshDefaults()).check(host: "nas", port: 22, fingerprint: "SHA256:a") == .unknown)
    }

    @Test func acceptedIsTrusted() {
        let trust = HostKeyTrust(defaults: freshDefaults())
        trust.accept(host: "nas", port: 22, fingerprint: "SHA256:a")
        #expect(trust.check(host: "NAS", port: 22, fingerprint: "SHA256:a") == .trusted)
        #expect(trust.check(host: "nas", port: 2222, fingerprint: "SHA256:a") == .unknown)
    }

    @Test func changedKeyIsRefused() {
        let trust = HostKeyTrust(defaults: freshDefaults())
        trust.accept(host: "nas", port: 22, fingerprint: "SHA256:a")
        #expect(trust.check(host: "nas", port: 22, fingerprint: "SHA256:b") == .changed(old: "SHA256:a"))
        trust.accept(host: "nas", port: 22, fingerprint: "SHA256:b")
        #expect(trust.check(host: "nas", port: 22, fingerprint: "SHA256:b") == .trusted)
    }
}

@Suite struct InstallCommandTests {
    @Test func idempotentAndCreatesFolder() {
        let command = InstallCommand.make(publicKey: "ssh-ed25519 AAAA foyer\n")
        #expect(command.hasPrefix("mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"))
        #expect(command.contains("grep -qxF 'ssh-ed25519 AAAA foyer' ~/.ssh/authorized_keys || echo 'ssh-ed25519 AAAA foyer' >> ~/.ssh/authorized_keys"))
    }

    @Test func addsAMissingNewlineFirst() throws {
        let command = InstallCommand.make(publicKey: "ssh-ed25519 AAAA foyer")
        let guardRange = try #require(command.range(of: #"[ -z "$(tail -c1 ~/.ssh/authorized_keys)" ] || echo >> ~/.ssh/authorized_keys"#))
        let grepRange = try #require(command.range(of: "grep -qxF"))
        #expect(guardRange.lowerBound < grepRange.lowerBound)
    }

    @Test func quotesTheKey() {
        let command = InstallCommand.make(publicKey: "ssh-ed25519 AAAA it's me")
        #expect(command.contains("'ssh-ed25519 AAAA it'\\''s me'"))
        #expect(!command.contains("it's"))
    }
}

@Suite struct KeyBarTests {
    @Test func arrowsSendEscapeSequences() {
        #expect(KeyBar.bytes(for: .up) == [0x1B, 0x5B, 0x41])
        #expect(KeyBar.bytes(for: .down) == [0x1B, 0x5B, 0x42])
        #expect(KeyBar.bytes(for: .right) == [0x1B, 0x5B, 0x43])
        #expect(KeyBar.bytes(for: .left) == [0x1B, 0x5B, 0x44])
        #expect(KeyBar.bytes(for: .esc) == [0x1B])
        #expect(KeyBar.bytes(for: .tab) == [0x09])
    }

    @Test func arrowsFollowApplicationCursorMode() {
        #expect(KeyBar.bytes(for: .up, applicationCursor: true) == [0x1B, 0x4F, 0x41])
        #expect(KeyBar.bytes(for: .left, applicationCursor: true) == [0x1B, 0x4F, 0x44])
        #expect(KeyBar.bytes(for: .tab, applicationCursor: true) == [0x09])
        var state = KeyBarState()
        #expect(state.press(.down, applicationCursor: true) == [0x1B, 0x4F, 0x42])
        #expect(state.press(.down) == [0x1B, 0x5B, 0x42])
    }

    @Test func ctrlAppliesOnce() {
        var state = KeyBarState()
        #expect(state.press(.ctrl).isEmpty)
        #expect(state.ctrl)
        #expect(state.apply(Array("c".utf8)) == [0x03])
        #expect(!state.ctrl)
        #expect(state.apply(Array("c".utf8)) == Array("c".utf8))
    }

    @Test func ctrlLetterIsControlByte() {
        var state = KeyBarState()
        _ = state.press(.ctrl)
        #expect(state.apply(Array("D".utf8)) == [0x04])
        _ = state.press(.ctrl)
        #expect(state.apply(Array("[".utf8)) == [0x1B])
        _ = state.press(.ctrl)
        _ = state.press(.ctrl)
        #expect(state.apply(Array("z".utf8)) == Array("z".utf8))
    }
}

@MainActor
@Suite struct SessionListTests {
    @Test func openAndClose() {
        let list = SessionList()
        let a = list.open(title: "nas", host: "nas.local")
        let b = list.open(title: "pi", host: "pi.local")
        #expect(list.count == 2)
        #expect(list.sessions.first?.state == .connecting)
        list.close(a)
        #expect(list.sessions.map(\.id) == [b])
    }

    @Test func backgroundMarksDisconnected() {
        let list = SessionList()
        let a = list.open(title: "nas", host: "nas.local")
        let b = list.open(title: "pi", host: "pi.local")
        list.setState(.connected, for: a)
        list.setState(.disconnected("Host closed the connection"), for: b)
        list.markAllDisconnected()
        #expect(list.sessions.map(\.state) == [.disconnected(nil), .disconnected("Host closed the connection")])
    }
}
