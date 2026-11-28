import Foundation
import Network
import Observation
import SwiftData
import BuchhalterCore

// Mac-only: the app's end of the MCP server. Agents start `buchhalter-mcp`,
// which connects here over 127.0.0.1 (`AgentLink`); the tools run in
// `AgentTools` on the main context.

/// The listener for `buchhalter-mcp`, its connections, and what Settings →
/// Agents shows. The listener runs whenever the app runs, so a helper can be
/// told "off" instead of finding nothing; the checkbox decides whether a
/// helper may use the library.
@Observable
final class AgentServer {
    enum Status: Equatable {
        case off, on, problem
    }

    struct LastChange: Equatable {
        var date: Date
        var change: AgentChange
    }

    /// The checkbox, per Mac.
    static let enabledKey = "agentServerEnabled"

    private(set) var isEnabled: Bool
    /// The port could not be opened (another copy of Buchhalter has it).
    private(set) var listenerFailed = false
    /// The agents' names, in the order they connected.
    private(set) var clientNames: [String] = []
    /// Since Buchhalter was opened.
    private(set) var lastChange: LastChange?

    var status: Status {
        if !isEnabled { return .off }
        return listenerFailed ? .problem : .on
    }

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let sources: BookSources
    /// Complete Books, which agents can start, read and control.
    @ObservationIgnored private let completion: CompletionRunner
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let port: UInt16
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var connections: [AgentConnection] = []

    init(container: ModelContainer, sources: BookSources, completion: CompletionRunner, defaults: UserDefaults = .standard) {
        self.container = container
        self.sources = sources
        self.completion = completion
        self.defaults = defaults
        port = AgentLink.port()
        isEnabled = defaults.bool(forKey: Self.enabledKey)
    }

    // MARK: Switching

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        defaults.set(enabled, forKey: Self.enabledKey)
        if !enabled {
            for connection in connections { connection.shutDown() }
        }
    }

    // MARK: Listening

    func start() {
        guard listener == nil else { return }
        do {
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            // Only this Mac: nothing on the network can connect.
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port) ?? 47823)
            let listener = try NWListener(using: parameters)
            listener.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated { self?.listenerChanged(state) }
            }
            listener.newConnectionHandler = { [weak self] connection in
                MainActor.assumeIsolated { self?.accept(connection) }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            FileHandle.standardError.write(Data("agents: can't listen on \(port): \(error)\n".utf8))
            listenerFailed = true
        }
    }

    /// Try Again in Settings: a new listener on the same port.
    func retry() {
        listener?.cancel()
        listener = nil
        listenerFailed = false
        start()
    }

    private func listenerChanged(_ state: NWListener.State) {
        switch state {
        case .ready:
            listenerFailed = false
            FileHandle.standardError.write(Data("agents: listening on 127.0.0.1:\(port)\n".utf8))
        case .failed(let error):
            FileHandle.standardError.write(Data("agents: can't listen on \(port): \(error)\n".utf8))
            listenerFailed = true
            listener?.cancel()
            listener = nil
        default:
            break
        }
    }

    private func accept(_ connection: NWConnection) {
        let agent = AgentConnection(connection: connection, server: self) { [container, sources, completion] in
            AgentTools(
                context: container.mainContext,
                lookup: { sources.lookup },
                suggestsGoogleBooks: { sources.suggestsGoogleBooks },
                completion: completion
            )
        }
        connections.append(agent)
        agent.start()
    }

    // MARK: From the connections

    func connected(_ connection: AgentConnection) {
        updateNames()
    }

    func closed(_ connection: AgentConnection) {
        connections.removeAll { $0 === connection }
        updateNames()
    }

    func record(_ change: AgentChange) {
        lastChange = LastChange(date: .now, change: change)
    }

    private func updateNames() {
        clientNames = connections.compactMap(\.clientName)
    }
}
