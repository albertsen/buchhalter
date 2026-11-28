import Foundation
import Network
import BuchhalterCore

/// The helper's connection to the running app, on 127.0.0.1 (`AgentLink`).
/// One connection at a time; it is opened on demand, so an app opened or
/// turned on after the agent started is found by the next call.
actor AppLink: AgentBackend {
    private let port: NWEndpoint.Port
    private let queue = DispatchQueue(label: "de.juergenalbertsen.buchhalter.mcp.link")
    private var connection: NWConnection?
    private var isOn = false
    private var buffer = LineBuffer()
    private var pending: [Int: CheckedContinuation<JSONValue, any Error>] = [:]
    private var nextID = 1

    /// How long a connection may take; the app on the same Mac answers at once.
    private static let connectTimeout: TimeInterval = 2

    init(port: UInt16) {
        self.port = NWEndpoint.Port(rawValue: port) ?? 47823
    }

    // MARK: AgentBackend

    func connect(client: AgentClientInfo) async -> AgentLinkState {
        if connection != nil, isOn { return .on }
        close()
        let candidate = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        guard await Self.ready(candidate, on: queue) else {
            candidate.cancel()
            return .notOpen
        }
        connection = candidate
        receive(on: candidate)
        do {
            let answer = try await request(AgentLink.hello, params: client.json)
            switch answer["state"]?.string {
            case "on":
                isOn = true
                return .on
            case "off":
                close()
                return .off
            default:
                close()
                return .notOpen
            }
        } catch {
            close()
            return .notOpen
        }
    }

    func send(method: String, params: JSONValue?) async throws -> JSONValue {
        guard connection != nil, isOn else { throw AgentLinkError.lost }
        return try await request(method, params: params)
    }

    // MARK: Requests

    private func request(_ method: String, params: JSONValue?) async throws -> JSONValue {
        guard let connection else { throw AgentLinkError.lost }
        let id = nextID
        nextID += 1
        let line = JSONRPCMessage.request(id: .number(Double(id)), method: method, params: params).line
        return try await withCheckedThrowingContinuation { continuation in
            pending[id] = continuation
            connection.send(content: line, completion: .contentProcessed { [weak self] error in
                guard error != nil, let self else { return }
                Task { await self.close() }
            })
        }
    }

    // MARK: Receiving

    /// The next chunk is asked for only after this one is handled, so lines stay in order.
    private nonisolated func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            Task { await self.received(data, isComplete: isComplete || error != nil, from: connection) }
        }
    }

    private func received(_ data: Data?, isComplete: Bool, from source: NWConnection) {
        guard source === connection else { return }
        for line in buffer.append(data ?? Data()) {
            guard let message = try? JSONRPCMessage.decode(line) else { continue }
            switch message {
            case .response(let id, let result):
                if let key = id.int { pending.removeValue(forKey: key)?.resume(returning: result) }
            case .error(let id, _, _):
                if let key = id?.int { pending.removeValue(forKey: key)?.resume(throwing: AgentLinkError.lost) }
            case .notification(let method, _) where method == AgentLink.off:
                close()
                return
            default:
                break
            }
        }
        if isComplete {
            close()
        } else {
            receive(on: source)
        }
    }

    /// Ends the connection and fails every call still waiting for the app.
    private func close() {
        connection?.cancel()
        connection = nil
        isOn = false
        buffer = LineBuffer()
        let waiting = pending
        pending = [:]
        for continuation in waiting.values { continuation.resume(throwing: AgentLinkError.lost) }
    }

    // MARK: Connecting

    /// True once the connection is ready; false when it fails, waits (the
    /// port is closed: nothing listens) or takes longer than the timeout.
    private static func ready(_ connection: NWConnection, on queue: DispatchQueue) async -> Bool {
        let once = Once()
        return await withCheckedContinuation { continuation in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: once.run { continuation.resume(returning: true) }
                case .failed, .waiting, .cancelled: once.run { continuation.resume(returning: false) }
                default: break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + connectTimeout) {
                once.run { continuation.resume(returning: false) }
            }
        }
    }
}

/// Runs its closure the first time only; the connection's state handler and
/// the timeout race to resume one continuation.
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func run(_ body: () -> Void) {
        lock.lock()
        let first = !done
        done = true
        lock.unlock()
        if first { body() }
    }
}
