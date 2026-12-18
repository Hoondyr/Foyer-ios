import Foundation
import Testing
@testable import Core

@Suite struct MachineMergeTests {
    let hub = UUID()
    let portainer = UUID()

    func beszel(_ name: String, host: String? = nil) -> MachineSummary {
        MachineSummary(id: MachineID(server: hub, key: name), name: name, host: host, status: .up, kindID: "beszel", serverName: "Hub")
    }

    func docker(_ key: String, name: String, host: String? = nil, dockerName: String? = nil, running: Int = 3) -> MachineSummary {
        MachineSummary(
            id: MachineID(server: portainer, key: key), name: name, host: host, status: .up, kindID: "portainer", serverName: "Portainer",
            role: .docker, docker: DockerSummary(running: running, stopped: 1), dockerName: dockerName
        )
    }

    func card(_ name: String, in merged: [MachineSummary]) -> MachineSummary? { merged.first { $0.name == name } }

    @Test func joinsByName() throws {
        let merged = MachineMerge.merge([beszel("nas"), docker("1", name: "NAS")], links: MachineLinks())
        #expect(merged.count == 1)
        let nas = try #require(card("nas", in: merged))
        #expect(nas.docker == DockerSummary(running: 3, stopped: 1))
        #expect(nas.joined.map(\.id) == [MachineID(server: portainer, key: "1")])
    }

    @Test func joinsByHostThenDockerName() throws {
        let byHost = MachineMerge.merge([beszel("nas", host: "10.0.0.2"), docker("1", name: "local", host: "10.0.0.2")], links: MachineLinks())
        #expect(byHost.count == 1)
        #expect(card("nas", in: byHost)?.joined.count == 1)
        let byDockerName = MachineMerge.merge([beszel("mediaserver"), docker("2", name: "local", dockerName: "MediaServer")], links: MachineLinks())
        #expect(byDockerName.count == 1)
        #expect(card("mediaserver", in: byDockerName)?.joined.count == 1)
    }

    @Test func nameBeatsHost() {
        let merged = MachineMerge.merge(
            [beszel("pi", host: "10.0.0.9"), beszel("nas", host: "10.0.0.2"), docker("1", name: "pi", host: "10.0.0.2")],
            links: MachineLinks()
        )
        #expect(card("pi", in: merged)?.joined.count == 1)
        #expect(card("nas", in: merged)?.joined.isEmpty == true)
    }

    @Test func oneDockerPerMachine() {
        let merged = MachineMerge.merge([beszel("nas"), docker("1", name: "nas"), docker("2", name: "NAS")], links: MachineLinks())
        #expect(merged.count == 2)
        #expect(merged.filter { $0.role == .docker }.count == 1)
        #expect(card("nas", in: merged)?.joined.count == 1)
    }

    @Test func handLinkWins() {
        let pi = beszel("pi")
        var links = MachineLinks()
        links.link(MachineID(server: portainer, key: "b"), to: pi.id)
        let merged = MachineMerge.merge([pi, docker("a", name: "pi"), docker("b", name: "other")], links: links)
        #expect(card("pi", in: merged)?.joined.map(\.id.key) == ["b"])
        #expect(merged.contains { $0.id.key == "a" && $0.role == .docker })
    }

    @Test func handLinkNoneKeepsApart() {
        let nas = beszel("nas")
        var links = MachineLinks()
        links.link(nil, to: nas.id)
        let merged = MachineMerge.merge([nas, docker("1", name: "nas")], links: links)
        #expect(merged.count == 2)
        #expect(card("nas", in: merged.filter { $0.role == .metrics })?.docker == nil)
    }

    @Test func linkToMissingDockerFallsBackToNone() {
        let nas = beszel("nas")
        var links = MachineLinks()
        links.link(MachineID(server: portainer, key: "gone"), to: nas.id)
        let merged = MachineMerge.merge([nas], links: links)
        #expect(merged.count == 1)
        #expect(merged.first?.docker == nil)
    }

    @Test func clearingGoesBackToAutomatic() {
        let nas = beszel("nas")
        var links = MachineLinks()
        links.link(nil, to: nas.id)
        links.clear(nas.id)
        #expect(links.linked(for: nas.id) == .automatic)
        #expect(MachineMerge.merge([nas, docker("1", name: "nas")], links: links).count == 1)
    }

    @Test func linksSurviveBeingSaved() throws {
        let nas = beszel("nas"), pi = beszel("pi")
        var links = MachineLinks()
        links.link(MachineID(server: portainer, key: "7"), to: nas.id)
        links.link(nil, to: pi.id)
        let restored = try #require(MachineLinks(rawValue: links.rawValue))
        #expect(restored.linked(for: nas.id) == .docker(MachineID(server: portainer, key: "7")))
        #expect(restored.linked(for: pi.id) == .unlinked)
    }

    @Test func dockerOnlyMachineKeepsItsCard() {
        let only = docker("1", name: "local")
        #expect(MachineMerge.merge([only], links: MachineLinks()) == [only])
    }
}

@Suite struct SSHMachineMergeTests {
    let hub = UUID()
    let sshServer = UUID()

    func beszel(_ name: String, host: String? = nil) -> MachineSummary {
        MachineSummary(id: MachineID(server: hub, key: name), name: name, host: host, status: .up, kindID: "beszel", serverName: "Hub")
    }

    func ssh(host: String, pick: MachinePick) -> MachineSummary {
        MachineSummary(id: MachineID(server: sshServer, key: "ssh"), name: "My SSH", host: host, status: .up, kindID: "ssh",
                       serverName: "My SSH", role: .ssh, pick: pick)
    }

    @Test func sshJoinsPickedMachine() {
        let merged = MachineMerge.merge([beszel("nas", host: "10.0.0.2"), beszel("pi", host: "10.0.0.3"),
                                         ssh(host: "10.0.0.2", pick: .machine(MachineID(server: hub, key: "pi")))], links: MachineLinks())
        #expect(merged.count == 2)
        #expect(merged.first { $0.name == "pi" }?.joined.map(\.role) == [.ssh])
        #expect(merged.first { $0.name == "nas" }?.joined.isEmpty == true)
    }

    @Test func sshWithoutMachineHasOwnCard() {
        let merged = MachineMerge.merge([beszel("nas", host: "10.0.0.2"), ssh(host: "10.0.0.2", pick: .none)], links: MachineLinks())
        #expect(merged.count == 2)
        #expect(merged.contains { $0.role == .ssh && $0.joined.isEmpty })
        #expect(merged.first { $0.name == "nas" }?.joined.isEmpty == true)
    }

    @Test func defaultMachineMatchesHost() {
        let merged = MachineMerge.merge([beszel("nas", host: "NAS.local"), beszel("pi", host: "pi.local"), ssh(host: "nas.local", pick: .automatic)],
                                        links: MachineLinks())
        #expect(merged.count == 2)
        #expect(merged.first { $0.name == "nas" }?.joined.map(\.kindID) == ["ssh"])
        let alone = MachineMerge.merge([beszel("pi", host: "pi.local"), ssh(host: "nas.local", pick: .automatic)], links: MachineLinks())
        #expect(alone.count == 2)
    }

    @Test func savedPickRoundTrips() {
        let id = MachineID(server: hub, key: "abc")
        #expect(MachinePick(saved: MachinePick.machine(id).saved) == .machine(id))
        #expect(MachinePick(saved: nil) == .automatic)
        #expect(MachinePick(saved: "") == MachinePick.none)
    }
}

@Suite struct SSHAddressTests {
    @Test func buildsAnSSHURL() {
        #expect(SSHAddress.url(address: "nas.local", username: "me")?.absoluteString == "ssh://me@nas.local:22")
        #expect(SSHAddress.url(address: "ssh://root@10.0.0.2:2222/", username: "me")?.absoluteString == "ssh://me@10.0.0.2:2222")
        #expect(SSHAddress.url(address: "http://nas.local", username: "me") == nil)
        #expect(SSHAddress.url(address: "nas.local", username: " ") == nil)
        #expect(SSHAddress.url(address: "nas.local:70000", username: "me") == nil)
    }

    @Test func readsTheParts() throws {
        let url = try #require(SSHAddress.url(address: "nas.local:2222", username: "me"))
        #expect(SSHAddress.parts(of: url) == SSHAddress.Parts(username: "me", host: "nas.local", port: 2222))
        #expect(SSHAddress.formAddress(url) == "nas.local:2222")
        #expect(SSHAddress.formAddress(try #require(SSHAddress.url(address: "nas.local", username: "me"))) == "nas.local")
    }
}
