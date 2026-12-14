import Foundation
import Network

/// El intermediario de ST6: un servidor mínimo en el propio aparato (127.0.0.1) al que el reproductor le pide el video como
/// si fuera Real-Debrid; contesta con lo que `ParallelStream` ya bajó con varias conexiones. Entiende GET y HEAD con
/// `Range` (lo que usa el motor para leer y saltar) y cierra cada respuesta al terminar. Nada sale del aparato.
public final class LocalStreamProxy: @unchecked Sendable {
    public static let shared = LocalStreamProxy()

    private let queue = DispatchQueue(label: "orbital.stream-proxy")
    private let lock = NSLock()
    private var listener: NWListener?
    private var port: UInt16?
    private var streams: [String: ParallelStream] = [:]
    private var nextReader = 0
    /// Lo último que hizo cortar una respuesta (diagnóstico y pruebas).
    public private(set) var lastError: String?

    public init() {}

    /// Sirve `stream` y da la dirección local que se le pasa al reproductor (nil si el servidor no pudo arrancar: se lee directo).
    public func serve(_ stream: ParallelStream, name: String = "video") -> URL? {
        // Sin otro video servido, el servidor se arma de nuevo: tras suspender la app, iOS lo deja «abierto» pero sordo (sin
        // avisar que falló) y el reproductor se quedaba cargando contra él hasta darse por vencido a los 45 s y tachar la
        // versión (Fernando, 3 dic 2026: Los Anillos de Poder en 4K, «se trabó diciendo que no funcionaba una versión»).
        if lock.withLock({ streams.isEmpty }) { restartListener() }
        guard let port = startIfNeeded() else { return nil }
        let id = UUID().uuidString
        lock.withLock { streams[id] = stream }
        let safe = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "video"
        return URL(string: "http://127.0.0.1:\(port)/s/\(id)/\(safe)")
    }

    /// Se dejó de ver: se suelta (y se borra lo bajado).
    public func release(_ url: URL) {
        guard let id = Self.id(url.path) else { return }
        let stream = lock.withLock { streams.removeValue(forKey: id) }
        if let stream { Task { await stream.close() } }
    }

    /// Deja de servirlo sin cerrarlo (se guarda lo bajado para servirlo otra vez al volver a la app).
    public func detach(_ url: URL) -> ParallelStream? {
        guard let id = Self.id(url.path) else { return nil }
        return lock.withLock { streams.removeValue(forKey: id) }
    }

    /// ¿Sigue contestando el servidor por este video? Tras una salida corta casi siempre sí (iOS no lo suspendió): entonces no
    /// hace falta pedir el video de nuevo. Tras una suspensión queda «abierto» pero sordo y esto dice que no.
    public func answers(_ url: URL, within seconds: TimeInterval = 1.5) async -> Bool {
        guard stream(for: url) != nil else { return false }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: seconds)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return ((response as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2
    }

    /// Cierra el servidor; el siguiente video arranca otro (en otro puerto). Las direcciones dadas antes dejan de servir.
    public func restartListener() {
        let old = lock.withLock { () -> NWListener? in let l = listener; listener = nil; port = nil; return l }
        old?.cancel()
    }

    /// Levanta el servidor otra vez **en el mismo puerto**, con los mismos videos: la dirección que ya tiene el reproductor
    /// vuelve a contestar y lo ya bajado se sirve desde el aparato. Es lo que hace falta al volver a la app: iOS congeló la
    /// app, dejó el servidor «abierto» pero sordo, y antes la única salida era pedir la película entera otra vez (Fer, 5 dic
    /// 2026, compilación 3202: «me salgo, un minuto, regreso y me pide y carga de nuevo la película»). `false`: el puerto ya
    /// no se pudo tomar (se pide el video de nuevo, como antes).
    public func revive() async -> Bool {
        let (old, wanted) = lock.withLock { () -> (NWListener?, UInt16?) in let l = listener; listener = nil; return (l, port) }
        old?.cancel()
        guard let wanted else { return false }
        // El puerto se libera un instante después de cerrar el de antes: se insiste un momento.
        for attempt in 0..<20 {
            if attempt > 0 { _ = await Task.nap(nanoseconds: 50_000_000) }
            guard let fresh = Self.listen(on: wanted, queue: queue, owner: self) else { continue }
            let taken = lock.withLock { () -> Bool in
                guard listener == nil, port == wanted else { return false }   // mientras, alguien arrancó otro o lo soltó todo
                listener = fresh; return true
            }
            guard taken else { fresh.cancel(); return lock.withLock { listener != nil && port == wanted } }
            // Lo que cada video tenía pidiéndole a la red se quedó colgado con la app congelada: se pide de nuevo ya.
            for stream in lock.withLock({ Array(streams.values) }) { await stream.rearm() }
            return true
        }
        lock.withLock { if listener == nil { port = nil } }
        return false
    }

    /// Solo para pruebas: el servidor se apaga sin avisarle a nadie (la dirección deja de contestar), como tras congelarse la app.
    func goDeafForTesting() { lock.withLock { listener }?.cancel() }

    public func stream(for url: URL) -> ParallelStream? { Self.id(url.path).flatMap { id in lock.withLock { streams[id] } } }

    static func id(_ path: String) -> String? {
        let parts = path.split(separator: "/")
        return parts.count >= 2 && parts[0] == "s" ? String(parts[1]) : nil
    }

    private func startIfNeeded() -> UInt16? {
        if let port = lock.withLock({ listener == nil ? nil : port }) { return port }
        // Con videos servidos y sin servidor (iOS lo apagó): en el mismo puerto, para que sus direcciones sigan sirviendo.
        let same = lock.withLock { streams.isEmpty ? nil : port }
        guard let listener = same.flatMap({ Self.listen(on: $0, queue: queue, owner: self) }) ?? Self.listen(on: nil, queue: queue, owner: self),
              let port = listener.port?.rawValue else { return nil }
        lock.withLock { self.listener = listener; self.port = port }
        return port
    }

    /// Un servidor escuchando en 127.0.0.1 (en `port`, o en el que toque); nil si no arrancó en 2 s.
    private static func listen(on port: UInt16?, queue: DispatchQueue, owner: LocalStreamProxy) -> NWListener? {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: port.flatMap { NWEndpoint.Port(rawValue: $0) } ?? .any)
        parameters.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: parameters) else { return nil }
        let ready = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var failed = false
        listener.stateUpdateHandler = { [weak owner] state in
            switch state {
            case .ready: ready.signal()
            case .failed, .cancelled:
                failed = true; ready.signal()
                // iOS puede apagarlo en segundo plano: se suelta, pero el puerto se recuerda (`revive` lo levanta ahí mismo).
                owner?.lock.withLock { if owner?.listener === listener { owner?.listener = nil } }
                listener.cancel()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak owner] connection in owner?.accept(connection) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 2) == .success, !failed, listener.port != nil else { listener.cancel(); return nil }
        return listener
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveHead(connection, buffer: Data())
    }

    private func receiveHead(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 << 10) { [weak self] data, _, complete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let end = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
                let reader = self.lock.withLock { self.nextReader += 1; return self.nextReader }
                Task { await self.respond(connection, head: head, reader: reader) }
            } else if error != nil || complete || buffer.count > 32 << 10 {
                connection.cancel()
            } else {
                self.receiveHead(connection, buffer: buffer)
            }
        }
    }

    /// Un pedido del reproductor: «GET /s/<id>/video HTTP/1.1» con, quizá, «Range: bytes=a-b».
    func respond(_ connection: NWConnection, head: String, reader: Int) async {
        let request = Self.parse(head)
        guard let request, let stream = lock.withLock({ Self.id(request.path).flatMap { streams[$0] } }) else {
            await send(connection, Data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8))
            connection.cancel(); return
        }
        do {
            let total = try await stream.size()
            guard let range = Self.byteRange(request.range, total: total) else {
                await send(connection, Data("HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */\(total)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8))
                connection.cancel(); return
            }
            var header = request.range == nil ? "HTTP/1.1 200 OK\r\n" : "HTTP/1.1 206 Partial Content\r\nContent-Range: bytes \(range.lowerBound)-\(range.upperBound)/\(total)\r\n"
            header += "Accept-Ranges: bytes\r\nContent-Type: application/octet-stream\r\nContent-Length: \(range.count)\r\nConnection: close\r\n\r\n"
            guard await send(connection, Data(header.utf8)) else { connection.cancel(); return }
            if request.method != "HEAD" {
                var at = range.lowerBound
                while at <= range.upperBound {
                    let piece = try await stream.read(offset: at, maxLength: range.upperBound - at + 1, reader: reader)
                    guard !piece.isEmpty, await send(connection, piece) else { break }
                    at += piece.count
                }
            }
        } catch {
            // Sin respuesta de Real-Debrid: se corta; el motor lo ve como un error de red y lo trata como siempre.
            lock.withLock { lastError = "\(error)" }
        }
        await stream.finished(reader: reader)
        connection.send(content: nil, isComplete: true, completion: .contentProcessed { _ in connection.cancel() })
    }

    @discardableResult
    private func send(_ connection: NWConnection, _ data: Data) async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            connection.send(content: data, completion: .contentProcessed { error in c.resume(returning: error == nil) })
        }
    }

    struct Request: Equatable { var method: String; var path: String; var range: String? }

    static func parse(_ head: String) -> Request? {
        let lines = head.components(separatedBy: "\r\n")
        let first = lines.first?.split(separator: " ") ?? []
        guard first.count >= 2 else { return nil }
        let range = lines.dropFirst().first { $0.lowercased().hasPrefix("range:") }
            .map { String($0.dropFirst("range:".count)).trimmingCharacters(in: .whitespaces) }
        return Request(method: String(first[0]).uppercased(), path: String(first[1]), range: range)
    }

    /// «bytes=a-b», «bytes=a-» o «bytes=-n» (los últimos n) dentro de `total`; sin `Range`, todo.
    static func byteRange(_ header: String?, total: Int) -> ClosedRange<Int>? {
        guard total > 0 else { return nil }
        guard let header else { return 0...(total - 1) }
        guard header.lowercased().hasPrefix("bytes="), let spec = header.dropFirst(6).split(separator: ",").first else { return nil }
        let parts = spec.split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2 else { return nil }
        if parts[0].isEmpty, let n = Int(parts[1]), n > 0 { return max(0, total - n)...(total - 1) }
        guard let start = Int(parts[0]), start < total else { return nil }
        let end = Int(parts[1]).map { min($0, total - 1) } ?? (total - 1)
        return start <= end ? start...end : nil
    }
}

extension ParallelStream {
    /// Lo de verdad: cada pedazo con `URLSession` y su `Range` (tiene que contestar 206, si no el origen no deja saltar y se
    /// lee directo). Los mismos encabezados que el reproductor mandaría.
    /// `meter`: cuenta lo que llega conforme llega (SL-1).
    public static func urlSessionFetch(headers: [String: String], session: URLSession = ParallelStream.session, meter: ByteMeter? = nil) -> Fetch {
        { url, range in
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
            request.setValue("bytes=\(range.lowerBound)-\(range.upperBound)", forHTTPHeaderField: "Range")
            let probe = meter?.probe()
            defer { if let probe { meter?.finish(probe) } }
            let (data, response) = try await session.data(for: request, delegate: probe)
            guard let http = response as? HTTPURLResponse else { throw Failure.empty }
            guard http.statusCode == 206 else { throw Failure.refused(http.statusCode) }
            let total = (http.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last).flatMap { Int($0) }
            return Piece(data: data, total: total, finalURL: http.url)
        }
    }

    public static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.httpMaximumConnectionsPerHost = 8
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()
}
