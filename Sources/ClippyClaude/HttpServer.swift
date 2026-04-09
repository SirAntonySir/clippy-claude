import AppKit
import Network

// MARK: - Event model

struct ClaudeEvent: Codable {
    let type: String
    var tool: String?
    var reason: String?
    var message: String?
    var name: String?
    var tty: String?
    var termApp: String?
}

// MARK: - HTTP server

class ClippyHttpServer {
    private var listener: NWListener?
    private let port: UInt16 = 7483
    private let onEvent: (ClaudeEvent) -> Void

    init(onEvent: @escaping (ClaudeEvent) -> Void) {
        self.onEvent = onEvent
    }

    func start() {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            print("[clippy] Invalid port: \(port)")
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return
        }

        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            listener = try NWListener(using: params, on: nwPort)
        } catch {
            print("[clippy] Failed to create listener: \(error)")
            DispatchQueue.main.async { NSApp.terminate(nil) }
            return
        }

        listener?.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .failed(let error):
                let msg = "\(error)"
                if msg.contains("48") || msg.lowercased().contains("address already in use") {
                    print("[clippy] Port \(self.port) already in use \u{2014} is another instance running?")
                } else {
                    print("[clippy] Listener failed: \(error)")
                }
                DispatchQueue.main.async { NSApp.terminate(nil) }
            case .ready:
                print("[clippy] HTTP server listening on http://127.0.0.1:\(self.port)")
            default:
                break
            }
        }

        listener?.newConnectionHandler = { [weak self] conn in
            self?.handleConnection(conn)
        }

        listener?.start(queue: .global(qos: .userInitiated))
    }

    func stop() {
        listener?.cancel()
    }

    // MARK: - Connection handling

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))

        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, _ in
            guard let self, let data, let raw = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }
            self.handleRequest(connection: connection, raw: raw)
        }
    }

    private func handleRequest(connection: NWConnection, raw: String) {
        let lines = raw.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            respond(connection, status: 400, body: "")
            return
        }

        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            respond(connection, status: 400, body: "")
            return
        }

        let method = String(parts[0])
        let path = String(parts[1])

        // Parse headers
        var headers: [String: String] = [:]
        for i in 1..<lines.count {
            let line = lines[i]
            if line.isEmpty { break }
            if let colonIdx = line.firstIndex(of: ":") {
                let key = String(line[line.startIndex..<colonIdx]).lowercased()
                let value = String(line[line.index(after: colonIdx)...]).trimmingCharacters(in: .whitespaces)
                headers[key] = value
            }
        }

        // Routes
        if method == "GET" && path == "/health" {
            respond(connection, status: 200, body: "{\"ok\":true}")
            return
        }

        if method == "POST" && path == "/event" {
            guard headers["x-clippy-token"] == AuthToken.current else {
                respond(connection, status: 403, body: "{\"error\":\"forbidden\"}")
                return
            }

            if let bodyRange = raw.range(of: "\r\n\r\n") {
                let bodyStr = String(raw[bodyRange.upperBound...])
                if let bodyData = bodyStr.data(using: .utf8),
                   let event = try? JSONDecoder().decode(ClaudeEvent.self, from: bodyData) {
                    print("[clippy] Event: \(event.type) \(event.tool ?? "")")
                    onEvent(event)
                    respond(connection, status: 200, body: "{\"ok\":true}")
                    return
                }
            }

            respond(connection, status: 400, body: "{\"error\":\"bad json\"}")
            return
        }

        respond(connection, status: 404, body: "")
    }

    private func respond(_ connection: NWConnection, status: Int, body: String) {
        let statusText: String = switch status {
        case 200: "OK"
        case 400: "Bad Request"
        case 403: "Forbidden"
        case 404: "Not Found"
        default: "Error"
        }

        let response = """
        HTTP/1.1 \(status) \(statusText)\r
        Content-Type: application/json\r
        Content-Length: \(body.utf8.count)\r
        Connection: close\r
        \r
        \(body)
        """

        connection.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
