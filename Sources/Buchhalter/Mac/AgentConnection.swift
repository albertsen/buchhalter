import Foundation
import Network
import BuchhalterCore

/// One `buchhalter-mcp` connected to the app. It runs on the main queue, so
/// its calls reach the main context directly; the helper's calls are handled
/// one at a time, in the order they arrive.
final class AgentConnection {
    private let connection: NWConnection
    private weak var server: AgentServer?
    private let makeTools: () -> AgentTools
    private var tools: AgentTools?
    private var buffer = LineBuffer()
    private var inbox: [Data] = []
    private var isWorking = false
    private var isClosing = false
    private var isClosed = false
    /// Set by a valid hello; nil until then.
    private(set) var clientName: String?

    init(connection: NWConnection, server: AgentServer, makeTools: @escaping () -> AgentTools) {
        self.connection = connection
        self.server = server
        self.makeTools = makeTools
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .failed, .cancelled: self?.close()
                default: break
                }
            }
        }
        connection.start(queue: .main)
        receive()
    }

    /// The checkbox was turned off: the call in progress gets its answer,
    /// then the helper is told and the connection ends.
    func shutDown() {
        isClosing = true
        inbox.removeAll()
        if !isWorking { sendOffAndClose() }
    }

    // MARK: Receiving

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 22) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self, !self.isClosed else { return }
                for line in self.buffer.append(data ?? Data()) { self.arrived(line) }
                if isComplete || error != nil {
                    self.close()
                } else {
                    self.receive()
                }
            }
        }
    }

    private func arrived(_ line: Data) {
        guard clientName != nil else {
            hello(line)
            return
        }
        guard !isClosing else { return }
        inbox.append(line)
        workOff()
    }

    /// The first line must be the helper's hello; anything else (an HTTP
    /// request from a web page) closes the connection without an answer.
    private func hello(_ line: Data) {
        guard case .request(let id, AgentLink.hello, let params)? = try? JSONRPCMessage.decode(line) else {
            close()
            return
        }
        let on = server?.isEnabled == true
        write(.response(id: id, result: AgentLink.helloResult(on: on)))
        guard on else {
            closeAfterSending()
            return
        }
        clientName = AgentClientInfo(json: params).name
        tools = makeTools()
        server?.connected(self)
    }

    // MARK: Calls

    private func workOff() {
        guard !isWorking, !inbox.isEmpty else { return }
        isWorking = true
        let line = inbox.removeFirst()
        Task {
            if let answer = await answer(line) { write(answer) }
            isWorking = false
            if isClosing {
                sendOffAndClose()
            } else {
                workOff()
            }
        }
    }

    private func answer(_ line: Data) async -> JSONRPCMessage? {
        guard case .request(let id, let method, let params)? = try? JSONRPCMessage.decode(line) else { return nil }
        switch method {
        case "tools/list":
            return .response(id: id, result: AgentToolCatalog().listResult)
        case "tools/call":
            guard let tools else { return nil }
            let result = await tools.call(params)
            if let change = result.change { server?.record(change) }
            return .response(id: id, result: result.json)
        default:
            return .error(id: id, code: JSONRPCMessage.methodNotFound, message: "Method not found: \(method)")
        }
    }

    // MARK: Writing and closing

    private func write(_ message: JSONRPCMessage) {
        guard !isClosed else { return }
        connection.send(content: message.line, completion: .contentProcessed { _ in })
    }

    private func sendOffAndClose() {
        write(.notification(method: AgentLink.off, params: nil))
        closeAfterSending()
    }

    private func closeAfterSending() {
        guard !isClosed else { return }
        connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        })
    }

    private func close() {
        guard !isClosed else { return }
        isClosed = true
        connection.cancel()
        server?.closed(self)
    }
}
