import Foundation
import Testing
@testable import BuchhalterCore

struct JSONRPCTests {
    @Test func messagesRoundTripAsOneLine() throws {
        let request = JSONRPCMessage.request(id: .number(7), method: "tools/call", params: .fields([("name", .string("get_book"))]))
        let line = request.line
        #expect(line.last == 0x0A)
        #expect(line.dropLast().contains(0x0A) == false)
        #expect(try JSONRPCMessage.decode(Data(line.dropLast())) == request)
        let error = JSONRPCMessage.error(id: .string("a"), code: -32601, message: "x\ny")
        #expect(try JSONRPCMessage.decode(Data(error.line.dropLast())) == error)
    }

    @Test func wholeNumbersHaveNoFraction() {
        #expect(JSONValue.number(1924).encodedString() == "1924")
        #expect(JSONValue.number(4.5).encodedString() == "4.5")
    }

    @Test func anHTTPRequestIsNotJSON() {
        #expect(throws: JSONRPCMessage.DecodingError.notJSON) {
            try JSONRPCMessage.decode("POST /mcp HTTP/1.1")
        }
        #expect(throws: JSONRPCMessage.DecodingError.notJSONRPC) {
            try JSONRPCMessage.decode(#"{"id":1,"method":"x"}"#)
        }
    }

    @Test func aNullIdIsANotification() throws {
        #expect(try JSONRPCMessage.decode(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#)
            == .notification(method: "notifications/initialized", params: nil))
    }

    @Test func linesAreSplitAcrossChunks() {
        var buffer = LineBuffer()
        #expect(buffer.append(Data("{\"a\":1}\n{\"b\"".utf8)) == [Data("{\"a\":1}".utf8)])
        #expect(buffer.append(Data(":2}\r\n\n".utf8)) == [Data("{\"b\":2}".utf8)])
    }
}

/// A backend whose state the test sets, recording what the session sent.
actor FakeBackend: AgentBackend {
    var state: AgentLinkState
    var failsNextSend = false
    private(set) var sent: [(method: String, params: JSONValue?)] = []
    private(set) var clients: [AgentClientInfo] = []

    init(_ state: AgentLinkState) {
        self.state = state
    }

    func set(_ state: AgentLinkState, failing: Bool = false) {
        self.state = state
        failsNextSend = failing
    }

    func connect(client: AgentClientInfo) async -> AgentLinkState {
        clients.append(client)
        return state
    }

    func send(method: String, params: JSONValue?) async throws -> JSONValue {
        sent.append((method, params))
        if failsNextSend {
            failsNextSend = false
            state = .off
            throw AgentLinkError.lost
        }
        return method == "tools/list" ? .fields([("tools", .array([]))]) : .fields([("from", .string("app"))])
    }
}

struct MCPSessionTests {
    private func request(_ method: String, _ params: JSONValue? = nil, id: Double = 1) -> JSONRPCMessage {
        .request(id: .number(id), method: method, params: params)
    }

    private func result(_ messages: [JSONRPCMessage]) -> JSONValue? {
        for message in messages { if case .response(_, let result) = message { return result } }
        return nil
    }

    private func text(_ messages: [JSONRPCMessage]) -> String? {
        result(messages)?["content"]?.array?.first?["text"]?.string
    }

    @Test func initializeAnswersTheClientsVersionOrTheNewest() async {
        let session = MCPSession(backend: FakeBackend(.on), version: "1.0")
        let known = await session.handle(request("initialize", .fields([
            ("protocolVersion", .string("2025-06-18")),
            ("clientInfo", .fields([("name", .string("claude-code")), ("title", .string("Claude Code")), ("version", .string("2.1"))])),
        ])))
        #expect(result(known)?["protocolVersion"]?.string == "2025-06-18")
        #expect(result(known)?["capabilities"]?["tools"]?["listChanged"]?.bool == true)
        #expect(result(known)?["serverInfo"]?["name"]?.string == "buchhalter")
        let unknown = await session.handle(request("initialize", .fields([("protocolVersion", .string("2099-01-01"))])))
        #expect(result(unknown)?["protocolVersion"]?.string == "2025-11-25")
    }

    @Test func theAgentsNameGoesToTheApp() async {
        let backend = FakeBackend(.on)
        let session = MCPSession(backend: backend, version: "1.0")
        _ = await session.handle(request("initialize", .fields([
            ("clientInfo", .fields([("name", .string("claude-code")), ("title", .string("Claude Code")), ("version", .string("2.1"))])),
        ])))
        _ = await session.handle(request("tools/list"))
        #expect(await backend.clients.last?.name == "Claude Code")
    }

    @Test func serverDiscoverIsUnknownSoTheClientFallsBack() async {
        let session = MCPSession(backend: FakeBackend(.on), version: "1.0")
        let out = await session.handle(request("server/discover"))
        guard case .error(_, let code, _) = out.first else { Issue.record("no error"); return }
        #expect(code == JSONRPCMessage.methodNotFound)
    }

    @Test func notificationsGetNoAnswerAndPingAnswers() async {
        let session = MCPSession(backend: FakeBackend(.on), version: "1.0")
        #expect(await session.handle(.notification(method: "notifications/initialized", params: nil)).isEmpty)
        #expect(result(await session.handle(request("ping"))) == .object([:]))
    }

    @Test func closedAppListsTheCatalogAndExplainsOnCall() async {
        let session = MCPSession(backend: FakeBackend(.notOpen), version: "1.0")
        let list = await session.handle(request("tools/list"))
        #expect(result(list)?["tools"]?.array?.count == AgentToolCatalog().tools.count)
        let call = await session.handle(request("tools/call", .fields([("name", .string("list_lists"))])))
        #expect(result(call)?["isError"]?.bool == true)
        #expect(text(call) == AgentMessages().notOpen)
    }

    @Test func offAppExplainsTheCheckbox() async {
        let session = MCPSession(backend: FakeBackend(.off), version: "1.0")
        let call = await session.handle(request("tools/call", .fields([("name", .string("list_lists"))])))
        #expect(text(call) == AgentMessages().off)
    }

    @Test func anOpenAppAnswersAndTheListChangesOnceAfterAnOfflineList() async {
        let backend = FakeBackend(.notOpen)
        let session = MCPSession(backend: backend, version: "1.0")
        _ = await session.handle(request("tools/list"))
        await backend.set(.on)
        let first = await session.handle(request("tools/call", .fields([("name", .string("list_lists"))]), id: 2))
        #expect(first.first == .notification(method: "notifications/tools/list_changed", params: nil))
        #expect(result(first)?["from"]?.string == "app")
        let second = await session.handle(request("tools/call", .fields([("name", .string("list_lists"))]), id: 3))
        #expect(second.count == 1)
    }

    @Test func aCallLostToTurningOffSaysSo() async {
        let backend = FakeBackend(.on)
        await backend.set(.on, failing: true)
        let session = MCPSession(backend: backend, version: "1.0")
        let call = await session.handle(request("tools/call", .fields([("name", .string("list_lists"))])))
        #expect(text(call) == AgentMessages().off)
    }

    @Test func aCoverFileIsSentAsItsBytes() async throws {
        let backend = FakeBackend(.on)
        let session = MCPSession(backend: backend, version: "1.0", readFile: { path in
            guard path == "~/cover.jpg" else { throw CocoaError(.fileNoSuchFile) }
            return Data([1, 2, 3])
        })
        _ = await session.handle(request("tools/call", .fields([
            ("name", .string("set_cover")),
            ("arguments", .fields([("book_id", .string("x")), ("file", .string("~/cover.jpg"))])),
        ])))
        let arguments = try #require(await backend.sent.last?.params?["arguments"])
        #expect(arguments["file"] == nil)
        #expect(arguments["image_base64"]?.string == Data([1, 2, 3]).base64EncodedString())
        let missing = await session.handle(request("tools/call", .fields([
            ("name", .string("set_cover")), ("arguments", .fields([("file", .string("/nope.jpg"))])),
        ])))
        #expect(text(missing) == AgentMessages().fileUnreadable("/nope.jpg"))
    }
}

struct AgentToolCatalogTests {
    @Test func namesAreUniqueAndSchemasAreObjects() {
        let tools = AgentToolCatalog().tools
        #expect(Set(tools.map(\.name)).count == tools.count)
        for tool in tools {
            #expect(tool.inputSchema["type"]?.string == "object", "\(tool.name)")
            let required = tool.inputSchema["required"]?.array?.compactMap(\.string) ?? []
            let properties = tool.inputSchema["properties"]?.object ?? [:]
            for name in required { #expect(properties[name] != nil, "\(tool.name) requires \(name)") }
            #expect(!tool.description.isEmpty)
        }
    }

    @Test func deletingIsDestructiveAndReadingReadOnly() {
        for tool in AgentToolCatalog().tools {
            let annotations = tool.json["annotations"]
            #expect(annotations?["destructiveHint"]?.bool == (tool.name.hasPrefix("delete_") || tool.name == "set_links"), "\(tool.name)")
            let reads = tool.name.hasPrefix("list_") || tool.name.hasPrefix("get_") || tool.name == "look_up_book"
            #expect(annotations?["readOnlyHint"]?.bool == reads, "\(tool.name)")
        }
    }

    @Test func theOrderIsFixed() {
        #expect(AgentToolCatalog().names == AgentToolCatalog().names)
        #expect(AgentToolCatalog().names.first == "list_lists")
    }
}

struct AgentSetupLinesTests {
    @Test func linesNameTheRunningCopy() {
        let lines = AgentSetupLines(bundleURL: URL(fileURLWithPath: "/Applications/Buchhalter.app"))
        #expect(lines.helperPath == "/Applications/Buchhalter.app/Contents/MacOS/buchhalter-mcp")
        #expect(lines.claudeCode == "claude mcp add --scope user buchhalter -- /Applications/Buchhalter.app/Contents/MacOS/buchhalter-mcp")
        #expect(lines.codex == "codex mcp add buchhalter -- /Applications/Buchhalter.app/Contents/MacOS/buchhalter-mcp")
    }

    @Test func aPathWithSpacesIsQuoted() {
        let lines = AgentSetupLines(helperPath: "/Users/a/My Apps/Buchhalter.app/Contents/MacOS/buchhalter-mcp")
        #expect(lines.codex.hasSuffix("-- '/Users/a/My Apps/Buchhalter.app/Contents/MacOS/buchhalter-mcp'"))
    }

    @Test func theStatusTexts() {
        let messages = AgentMessages()
        #expect(messages.statusOn == "On")
        let now = Date.now
        let line = messages.lastChange(AgentChange(action: "Add Book", subject: "Der Zauberberg"), at: now, now: now)
        #expect(line.hasSuffix("· Add Book: “Der Zauberberg”"))
    }
}

struct DesktopExtensionTests {
    private let helper = "/Applications/Buchhalter.app/Contents/MacOS/buchhalter-mcp"

    @Test func theManifestStartsTheRunningCopysHelper() {
        let manifest = DesktopExtension(helperPath: helper, appVersion: "0.1").manifest
        #expect(manifest["name"]?.string == "buchhalter")
        #expect(manifest["version"]?.string == "0.1.0")
        #expect(manifest["server"]?["mcp_config"]?["command"]?.string == helper)
        #expect(manifest["icon"] == nil)
    }

    @Test func theFileIsAZipThatUnzipReads() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: DesktopExtension.fileName)
        try DesktopExtension(helperPath: helper, appVersion: "1.2.3", icon: Data([1, 2, 3])).data.write(to: file)

        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-tq", file.path]
        unzip.standardOutput = Pipe()
        try unzip.run()
        unzip.waitUntilExit()
        #expect(unzip.terminationStatus == 0)
    }
}
