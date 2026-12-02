import Foundation
import Darwin
import Security

/// Local-only HTTP server for delivering a signed IPA to iOS.
///
/// This server does not install applications itself.
/// iOS installation handoff is implemented separately.
final class IOSLocalInstallServer: @unchecked Sendable {

    enum ServerError: LocalizedError {
        case invalidIPA
        case socketFailure(Int32)
        case bindFailure(Int32)
        case listenFailure(Int32)
        case addressFailure(Int32)
        case alreadyRunning
        case tokenGenerationFailure
        case acceptLoopTimeout

        var errorDescription: String? {
            switch self {
            case .invalidIPA:
                return "The selected IPA is not a readable regular file."
            case .socketFailure(let code):
                return "Unable to create server socket: \(code)"
            case .bindFailure(let code):
                return "Unable to bind local server: \(code)"
            case .listenFailure(let code):
                return "Unable to start local listener: \(code)"
            case .addressFailure(let code):
                return "Unable to determine local server port: \(code)"
            case .alreadyRunning:
                return "The local installation server is already running."
            case .tokenGenerationFailure:
                return "Unable to generate a secure installation token."
            case .acceptLoopTimeout:
                return "The local installation server did not become ready."
            }
        }
    }

    private struct State {
        var listenerFD: Int32 = -1
        var running = false
        var port: UInt16 = 0
        var ipaURL: URL?
        var fileSize: UInt64 = 0
        var installToken = ""
        var activeClients: Set<Int32> = []
        var progress = IOSHTTPRangeProgress()
    }

    private let lock = NSLock()
    private var state = State()

    private let connectionSlots = DispatchSemaphore(value: 4)

    private let connectionQueue = DispatchQueue(
        label: "com.konrepo.KhmerInstaller.ios-install-connections",
        qos: .userInitiated,
        attributes: .concurrent
    )

    private let acceptQueue = DispatchQueue(
        label: "com.konrepo.KhmerInstaller.ios-install-accept",
        qos: .userInitiated
    )

    private var installToken: String {
        lock.lock()
        defer { lock.unlock() }
        return state.installToken
    }

    private static func makeInstallToken() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 16)

        guard SecRandomCopyBytes(
            kSecRandomDefault,
            bytes.count,
            &bytes
        ) == errSecSuccess else {
            throw ServerError.tokenGenerationFailure
        }

        return bytes.map {
            String(format: "%02x", $0)
        }.joined()
    }

    var port: UInt16 {
        lock.lock()
        defer { lock.unlock() }
        return state.port
    }

    var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return state.running
    }

    var installBaseURL: String {
        "http://127.0.0.1:\(port)"
    }

    var payloadURL: String {
        "\(installBaseURL)/\(installToken)/app.ipa"
    }

    var onProgress: (@Sendable (Double) -> Void)?

    /// Starts the server and returns its loopback URL.
    @discardableResult
    func start(ipa: URL) throws -> String {
        let values = try ipa.resourceValues(
            forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        )

        guard values.isRegularFile == true,
              values.isSymbolicLink != true,
              let fileSize = values.fileSize,
              fileSize > 0,
              FileManager.default.isReadableFile(atPath: ipa.path) else {
            throw ServerError.invalidIPA
        }

        lock.lock()
        let unavailable = state.running ||
            !state.activeClients.isEmpty
        lock.unlock()

        guard !unavailable else {
            throw ServerError.alreadyRunning
        }

        let sessionToken = try Self.makeInstallToken()

        let fd = socket(AF_INET, SOCK_STREAM, 0)

        guard fd >= 0 else {
            throw ServerError.socketFailure(errno)
        }

        var noSignal: Int32 = 1
        _ = setsockopt(
            fd, SOL_SOCKET, SO_NOSIGPIPE,
            &noSignal, socklen_t(MemoryLayout<Int32>.size)
        )

        var reuse: Int32 = 1
        _ = setsockopt(
            fd, SOL_SOCKET, SO_REUSEADDR,
            &reuse, socklen_t(MemoryLayout<Int32>.size)
        )

        // Non-blocking listener allows bounded shutdown polling.
        let flags = fcntl(fd, F_GETFL, 0)

        guard flags >= 0,
              fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0 else {
            let code = errno
            close(fd)
            throw ServerError.socketFailure(code)
        }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindResult = withUnsafePointer(to: &address) {
            pointer -> Int32 in
            pointer.withMemoryRebound(
                to: sockaddr.self,
                capacity: 1
            ) {
                bind(
                    fd,
                    $0,
                    socklen_t(MemoryLayout<sockaddr_in>.size)
                )
            }
        }

        guard bindResult == 0 else {
            let code = errno
            close(fd)
            throw ServerError.bindFailure(code)
        }

        guard listen(fd, 8) == 0 else {
            let code = errno
            close(fd)
            throw ServerError.listenFailure(code)
        }

        var boundAddress = sockaddr_in()
        var addressLength = socklen_t(
            MemoryLayout<sockaddr_in>.size
        )

        let addressResult = withUnsafeMutablePointer(
            to: &boundAddress
        ) {
            pointer -> Int32 in
            pointer.withMemoryRebound(
                to: sockaddr.self,
                capacity: 1
            ) {
                getsockname(fd, $0, &addressLength)
            }
        }

        guard addressResult == 0 else {
            let code = errno
            close(fd)
            throw ServerError.addressFailure(code)
        }

        let boundPort = UInt16(bigEndian: boundAddress.sin_port)

        lock.lock()

        guard !state.running,
              state.activeClients.isEmpty else {
            lock.unlock()
            close(fd)
            throw ServerError.alreadyRunning
        }

        state.listenerFD = fd
        state.port = boundPort
        state.ipaURL = ipa.standardizedFileURL
        state.fileSize = UInt64(fileSize)
        state.installToken = sessionToken
        state.progress.reset()
        state.running = true

        lock.unlock()

        let readiness = DispatchSemaphore(value: 0)

        acceptQueue.async { [weak self] in
            guard let self else {
                readiness.signal()
                return
            }

            self.acceptLoop(fd, readiness: readiness)
        }

        guard readiness.wait(timeout: .now() + 3) == .success else {
            stop()
            throw ServerError.acceptLoopTimeout
        }

        lock.lock()
        let ready = state.running && state.listenerFD == fd
        lock.unlock()

        guard ready else {
            stop()
            throw ServerError.acceptLoopTimeout
        }

        return installBaseURL
    }

    /// Stops accepting requests and closes active connections.
    func stop() {
        lock.lock()

        guard state.running else {
            lock.unlock()
            return
        }

        state.running = false

        let listener = state.listenerFD
        let clients = state.activeClients

        state.listenerFD = -1
        state.port = 0
        state.ipaURL = nil
        state.fileSize = 0
        state.installToken = ""
        state.progress.reset()

        // Interrupt sockets before connection workers can remove and close
        // their descriptors. Workers retain ownership of close().
        if listener >= 0 {
            shutdown(listener, SHUT_RDWR)
        }

        for client in clients {
            shutdown(client, SHUT_RDWR)
        }

        // Keep active client descriptors registered until workers finish.
        lock.unlock()
    }

    deinit {
        stop()
    }

    private func acceptLoop(
        _ listener: Int32,
        readiness: DispatchSemaphore
    ) {
        // Only the accept loop closes the listening descriptor.
        defer { close(listener) }

        lock.lock()
        let ready = state.running && state.listenerFD == listener
        lock.unlock()

        readiness.signal()

        guard ready else { return }

        while true {
            lock.lock()
            let shouldRun = state.running &&
                state.listenerFD == listener
            lock.unlock()

            guard shouldRun else { break }

            var descriptor = pollfd(
                fd: listener,
                events: Int16(POLLIN),
                revents: 0
            )

            let ready = poll(&descriptor, 1, 500)

            if ready < 0 {
                if errno == EINTR { continue }
                break
            }

            guard ready > 0,
                  descriptor.revents & Int16(POLLIN) != 0 else {
                continue
            }

            let client = accept(listener, nil, nil)

            guard client >= 0 else {
                if errno == EAGAIN ||
                   errno == EWOULDBLOCK ||
                   errno == EINTR {
                    continue
                }
                break
            }

            // Darwin may inherit O_NONBLOCK from the listening socket.
            // HTTP workers use blocking recv/send with bounded timeouts.
            let clientFlags = fcntl(client, F_GETFL, 0)

            guard clientFlags >= 0,
                  fcntl(
                    client,
                    F_SETFL,
                    clientFlags & ~O_NONBLOCK
                  ) == 0 else {
                shutdown(client, SHUT_RDWR)
                close(client)
                continue
            }

            var noSignal: Int32 = 1
            var readTimeout = timeval(tv_sec: 15, tv_usec: 0)
            var writeTimeout = timeval(tv_sec: 30, tv_usec: 0)

            let configured =
                setsockopt(
                    client, SOL_SOCKET, SO_NOSIGPIPE,
                    &noSignal, socklen_t(MemoryLayout<Int32>.size)
                ) == 0 &&
                setsockopt(
                    client, SOL_SOCKET, SO_RCVTIMEO,
                    &readTimeout, socklen_t(MemoryLayout<timeval>.size)
                ) == 0 &&
                setsockopt(
                    client, SOL_SOCKET, SO_SNDTIMEO,
                    &writeTimeout, socklen_t(MemoryLayout<timeval>.size)
                ) == 0

            guard configured else {
                close(client)
                continue
            }

            lock.lock()
            let accepted = state.running &&
                state.listenerFD == listener

            if accepted {
                state.activeClients.insert(client)
            }
            lock.unlock()

            guard accepted else {
                close(client)
                break
            }

            let slots = connectionSlots

            guard slots.wait(timeout: .now()) == .success else {
                // This client has not been handed to a worker, so the
                // accept loop still owns its descriptor.
                lock.lock()
                let shouldClose = state.activeClients.remove(client) != nil
                lock.unlock()

                if shouldClose {
                    shutdown(client, SHUT_RDWR)
                    close(client)
                }
                continue
            }

            connectionQueue.async { [weak self] in
                defer { slots.signal() }

                guard let self else { return }
                self.handleConnection(client)
            }
        }
    }

    private func handleConnection(_ fd: Int32) {
        defer { finishClient(fd) }

        var buffer = Data()
        var raw = [UInt8](repeating: 0, count: 4096)
        let deadline = Date().addingTimeInterval(15)

        while buffer.count < 64 * 1024,
              Date() < deadline {

            let count = raw.withUnsafeMutableBytes {
                recv(fd, $0.baseAddress, $0.count, 0)
            }

            if count < 0 && errno == EINTR { continue }
            guard count > 0 else { return }

            buffer.append(contentsOf: raw[0..<count])

            if buffer.range(
                of: Data("\r\n\r\n".utf8)
            ) != nil {
                break
            }
        }

        guard let headerEnd = buffer.range(
            of: Data("\r\n\r\n".utf8)
        ),
        let request = String(
            data: buffer.subdata(in: 0..<headerEnd.lowerBound),
            encoding: .utf8
        ) else {
            return
        }

        let lines = request.components(separatedBy: "\r\n")

        guard let firstLine = lines.first else { return }

        let parts = firstLine.split(
            separator: " ",
            omittingEmptySubsequences: true
        )

        guard parts.count == 3,
              parts[2] == "HTTP/1.0" ||
              parts[2] == "HTTP/1.1" else {
            sendResponse(
                fd, status: "400 Bad Request",
                body: Data("bad request".utf8)
            )
            return
        }

        let method = String(parts[0]).uppercased()
        let rawTarget = String(parts[1])

        guard method == "GET" || method == "HEAD" else {
            sendResponse(
                fd, status: "405 Method Not Allowed",
                body: Data("method not allowed".utf8),
                extraHeaders: "Allow: GET, HEAD\r\n"
            )
            return
        }

        guard rawTarget.hasPrefix("/"),
              !rawTarget.contains("#"),
              !rawTarget.contains("\\") else {
            sendResponse(
                fd, status: "400 Bad Request",
                body: Data("bad request".utf8)
            )
            return
        }

        let path = rawTarget
            .split(separator: "?", maxSplits: 1)
            .first.map(String.init) ?? ""

        let rangeHeader = lines.dropFirst().compactMap {
            line -> String? in

            let fields = line.split(
                separator: ":",
                maxSplits: 1,
                omittingEmptySubsequences: false
            )

            guard fields.count == 2,
                  fields[0].trimmingCharacters(
                    in: .whitespaces
                  ).lowercased() == "range" else {
                return nil
            }

            return String(fields[1]).trimmingCharacters(
                in: .whitespaces
            )
        }.first

        switch path {
        case "/health":
            sendResponse(
                fd, status: "200 OK",
                body: Data("ok".utf8),
                headOnly: method == "HEAD"
            )

        case "/\(installToken)/app.ipa":
            lock.lock()
            let ipa = state.ipaURL
            let total = state.fileSize
            let running = state.running
            lock.unlock()

            guard running,
                  let ipa,
                  FileManager.default.fileExists(
                    atPath: ipa.path
                  ) else {
                sendResponse(
                    fd, status: "404 Not Found",
                    body: Data("not found".utf8)
                )
                return
            }

            sendFile(
                fd,
                url: ipa,
                totalLength: total,
                range: IOSHTTPRange.parse(rangeHeader),
                headOnly: method == "HEAD"
            )

        default:
            sendResponse(
                fd, status: "404 Not Found",
                body: Data("not found".utf8)
            )
        }
    }

    private func sendResponse(
        _ fd: Int32,
        status: String,
        body: Data,
        headOnly: Bool = false,
        extraHeaders: String = ""
    ) {
        var header = "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: text/plain\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += extraHeaders
        header += "Connection: close\r\n\r\n"

        var response = Data(header.utf8)

        if !headOnly {
            response.append(body)
        }

        _ = sendAll(fd, response)
    }

    private func sendFile(
        _ fd: Int32,
        url: URL,
        totalLength: UInt64,
        range: IOSHTTPRange,
        headOnly: Bool
    ) {
        guard let handle = try? FileHandle(
            forReadingFrom: url
        ) else {
            sendResponse(
                fd, status: "500 Internal Server Error",
                body: Data()
            )
            return
        }

        defer { try? handle.close() }

        let resolution = range.resolve(
            totalLength: totalLength
        )

        let offset: UInt64
        let length: UInt64
        let partial: Bool

        switch resolution {
        case .full:
            offset = 0
            length = totalLength
            partial = false

        case .partial(let resolved):
            offset = resolved.offset
            length = resolved.length
            partial = true

        case .unsatisfiable:
            sendResponse(
                fd,
                status: "416 Range Not Satisfiable",
                body: Data(),
                headOnly: true,
                extraHeaders:
                    "Content-Range: bytes */\(totalLength)\r\n"
            )
            return
        }

        do {
            try handle.seek(toOffset: offset)
        } catch {
            sendResponse(
                fd, status: "500 Internal Server Error",
                body: Data()
            )
            return
        }

        let status = partial
            ? "206 Partial Content"
            : "200 OK"

        var header = "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: application/octet-stream\r\n"
        header += "Content-Length: \(length)\r\n"
        header += "Accept-Ranges: bytes\r\n"

        if partial {
            header += "Content-Range: bytes " +
                "\(offset)-\(offset + length - 1)/\(totalLength)\r\n"
        }

        header += "Connection: close\r\n\r\n"

        guard sendAll(fd, Data(header.utf8)) else {
            return
        }

        if headOnly { return }

        var remaining = length

        while remaining > 0 {
            lock.lock()
            let running = state.running &&
                state.activeClients.contains(fd)
            lock.unlock()

            guard running else { break }

            let chunkSize = Int(
                min(UInt64(256 * 1024), remaining)
            )

            guard let chunk = try? handle.read(
                upToCount: chunkSize
            ),
            !chunk.isEmpty,
            UInt64(chunk.count) <= remaining else {
                break
            }

            let currentOffset =
                offset + (length - remaining)

            guard sendAll(fd, chunk) else { break }

            remaining -= UInt64(chunk.count)

            lock.lock()

            let callback: (@Sendable (Double) -> Void)?
            let fraction: Double

            if state.running &&
               state.activeClients.contains(fd) {
                fraction = state.progress.record(
                    offset: currentOffset,
                    length: UInt64(chunk.count),
                    totalLength: totalLength
                )
                callback = onProgress
            } else {
                fraction = 0
                callback = nil
            }

            lock.unlock()

            callback?(fraction)
        }
    }

    private func sendAll(
        _ fd: Int32,
        _ data: Data
    ) -> Bool {
        var sent = 0

        return data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else {
                return data.isEmpty
            }

            while sent < data.count {
                let count = send(
                    fd,
                    base.advanced(by: sent),
                    data.count - sent,
                    0
                )

                if count < 0 && errno == EINTR {
                    continue
                }

                guard count > 0 else {
                    return false
                }

                sent += count
            }

            return true
        }
    }

    private func finishClient(_ fd: Int32) {
        lock.lock()

        let wasActive = state.activeClients.remove(fd) != nil

        lock.unlock()

        if wasActive {
            shutdown(fd, SHUT_RDWR)
        }

        // This worker is the sole owner of close(fd).
        close(fd)
    }
}
