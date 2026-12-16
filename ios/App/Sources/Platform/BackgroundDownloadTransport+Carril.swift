import CryptoKit
import Foundation
import OrbitalCore

/// El avance, el carril rápido, el fin de cada pedazo y el armado del archivo final de `BackgroundDownloadTransport` (separado del
/// arranque y la pausa el 7 dic 2026 para que ningún archivo pase su tope; el comportamiento es el mismo).
extension BackgroundDownloadTransport {
    // MARK: avance
    func written(_ id: String, _ context: Context) -> Int64 {
        guard let parts = context.parts else { return 0 }
        let live = lock.withLock { partWritten[id] ?? [:] }
        let inPlace = context.layout == Self.inPlace
        var sum: Int64 = 0, i = 0
        while i < parts.count {
            let part = parts[i]
            if part.done { sum += part.size; i += 1; continue }
            // Una tarea de segundo plano que cubre varios pedazos: lo que lleva cuenta desde el inicio del primero.
            if inPlace, let through = part.through, through > i, through < parts.count, let run = live[i] {
                sum += min(run, parts[through].end - part.start + 1); i = through + 1; continue
            }
            sum += min(part.size, live[i] ?? (inPlace ? part.got ?? 0 : got(id, i))); i += 1
        }
        return sum
    }

    /// El avance de todo el archivo por pedazos, como mucho cada medio segundo (contarlo lee el tamaño de los pedazos).
    func reportParts(_ id: String, _ context: Context) {
        let now = Date()
        let due = lock.withLock { () -> Bool in
            if let last = lastProgress[id], now.timeIntervalSince(last) < 0.5 { return false }
            lastProgress[id] = now; return true
        }
        if due { continuation.yield(.progress(id: id, written: written(id, context), total: context.total)) }
        // Formato nuevo: cada ~2 s se anota cuánto lleva cada pedazo del carril rápido (al relanzar, se sigue desde ahí).
        if due, context.layout == Self.inPlace {
            lock.withLock {
                if let last = lastSaved[id], now.timeIntervalSince(last) < 2 { return }
                lastSaved[id] = now
                for (i, stream) in streams[id] ?? [:] where i >= 0 { contexts[id]?.parts?[i].got = stream.got }
                saveContexts()
            }
        }
    }

    func report(_ id: String, written: Int64, total: Int64?) {
        let now = Date()
        let due = lock.withLock { () -> Bool in
            if let last = lastProgress[id], now.timeIntervalSince(last) < 0.5 { return false }
            lastProgress[id] = now; return true
        }
        if due { continuation.yield(.progress(id: id, written: written, total: total)) }
    }

    // MARK: carril rápido (URLSessionDataDelegate)
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let (id, part, context) = current(dataTask), let part else { return completionHandler(.cancel) }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if part == -1 {   // de una pieza: sin `Range`, la respuesta buena es un 200
            if (200..<300).contains(status) { return completionHandler(.allow) }
            completionHandler(.cancel)
            dropStream(id, part: part, task: dataTask)
            continuation.yield(.failed(id: id, status: status, message: DownloadMessages.forStatus(status))); return
        }
        if status == 206 { return completionHandler(.allow) }
        completionHandler(.cancel)
        dropStream(id, part: part, task: dataTask)
        if status == 429 || status == 503 { return retryPart(id, part: part, token: context.token) }
        failParts(id, token: context.token, status: status, message: DownloadMessages.forStatus(status))
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let (id, part, context) = current(dataTask), let part,
              let stream = lock.withLock({ streams[id]?[part] }), stream.task === dataTask else { return }
        do { try stream.handle.write(contentsOf: data) } catch {
            // Lo soltamos justo mientras escribía (pausa o cambio de carril): no es una falla.
            guard lock.withLock({ streams[id]?[part] === stream }) else { return }
            dropStream(id, part: part, task: dataTask)
            return failParts(id, token: context.token, status: nil, message: "No pude guardar el archivo: \(error.localizedDescription)")
        }
        let dripping = lock.withLock { () -> Bool in
            stream.got += Int64(data.count); partWritten[id, default: [:]][part] = stream.got
            let elapsed = Date().timeIntervalSince(stream.windowStart)
            guard part >= 0, elapsed >= DownloadPlan.slowWindow else { return false }
            let rate = Double(stream.got - stream.windowGot) / elapsed
            let now = Date()
            stream.windowStart = now; stream.windowGot = stream.got
            stream.lastRate = rate; stream.rateAt = now
            let peak = max(peakRate[id] ?? 0, rate)
            peakRate[id] = peak
            // Los compañeros que bajan ahora (medidos hace poco); los que acaban de empezar todavía no cuentan.
            let siblings = (streams[id] ?? [:]).compactMap { key, other -> Double? in
                guard key != part, key >= 0, now.timeIntervalSince(other.rateAt) < DownloadPlan.slowWindow else { return nil }
                return other.lastRate
            }
            let peers = max(0, (streams[id]?.count ?? 1) - 1)
            guard DownloadPlan.isDripping(rate: rate, siblings: siblings, peak: peak, peers: peers) else { return false }
            // No reiniciar todas las conexiones al caer juntas en una sola ventana.
            if let latest = lastRescue[id]?.values.max(), now.timeIntervalSince(latest) < DownloadPlan.slowWindow { return false }
            // Si no mejora, no sacrificar la misma conexión en cada ventana.
            if let last = lastRescue[id]?[part], now.timeIntervalSince(last) < DownloadPlan.slowWindow * 3 { return false }
            lastRescue[id, default: [:]][part] = now
            return true
        }
        if dripping { return restartDripping(id, part: part, task: dataTask, context: context) }
        if part == -1 {
            let expected = dataTask.response?.expectedContentLength ?? -1
            return report(id, written: stream.got, total: expected > 0 ? expected : nil)
        }
        reportParts(id, context)
    }

    /// Se acabó la tarea de un pedazo del carril rápido: completo, se anota; cortado, la cola reintenta desde lo que hay.
    func finishStream(_ task: URLSessionTask, error: Error?) {
        if let (id, part, context) = current(task), part == -1 { return finishSingle(task, id: id, context: context, error: error) }
        guard let (id, part, context) = current(task), let part, let parts = context.parts, part < parts.count else { return }
        guard let stream = dropStream(id, part: part, task: task) else { return }   // lo soltamos nosotros (pausa, cambio de carril)
        defer { refill() }   // se soltó una conexión: la toma quien se quedó con menos
        if let error, (error as NSError).code == NSURLErrorCancelled { return }
        if stream.got >= parts[part].size {
            if stream.lastRate == nil, let rate = DownloadPlan.completedRangeRate(
                bytes: stream.got - stream.windowGot, elapsed: Date().timeIntervalSince(stream.windowStart)
            ) {
                lock.withLock {
                    guard contexts[id]?.token == context.token, inForeground else { return }
                    peakRate[id] = max(peakRate[id] ?? 0, rate)
                }
            }
            return markPartsDone(id, parts: part...part, fromStream: true)
        }
        if let error, Self.offlineCodes.contains((error as NSError).code) { return waitForNetwork(id, context) }
        // Un pedazo que se quedó sin datos `DownloadPlan.stallSeconds` (el último, casi siempre): se vuelve a pedir solo ese, desde lo que ya trae, como
        // un «espera» del servidor. Antes se tiraban todos y la cola esperaba para reintentar: la descarga se quedaba «trabada en
        // los últimos segundos» y iOS daba por fallida su tarea (15 dic 2026).
        if let error, (error as NSError).code == NSURLErrorTimedOut {
            return retryPart(id, part: part, token: context.token, message: DownloadMessages.stalled, now: true)
        }
        let status = (task.response as? HTTPURLResponse)?.statusCode
        failParts(id, token: context.token, status: status, message: error?.localizedDescription ?? "El servidor cortó el pedazo")
    }

    /// Un pedazo que gotea se suelta y se vuelve a pedir ya, desde lo que trae, en una conexión nueva (no cuenta como intento:
    /// el servidor responde, solo que esa conexión se quedó lenta).
    func restartDripping(_ id: String, part: Int, task: URLSessionDataTask, context: Context) {
        rescueLock.lock()
        defer { rescueLock.unlock() }
        guard lock.withLock({ inForeground }), dropStream(id, part: part, task: task) != nil else { return }
        task.cancel()
        let slots = streamSlots(id)
        let next = lock.withLock { () -> Context? in
            guard var current = contexts[id], current.token == context.token,
                  inForeground, streams[id]?[part] == nil else { return nil }
            if streams[id]?.isEmpty != false, PartedDownload.redistributeTail(&current, index: part, slots: slots) {
                contexts[id] = current
                partWritten[id] = nil
                saveContexts()
            }
            return current
        }
        guard let next else { return }
        DownloadTimeline.event("pedazo \(part) de \(id): goteaba, se vuelve a pedir · rangos pendientes: \(next.parts?.filter { !$0.done }.count ?? 0)")
        startParts(id: id, context: next, live: [], refill: true)
    }

    /// Terminó la de una pieza rápida: completa, se renombra al video; sin red, sigue por la sesión de segundo plano.
    func finishSingle(_ task: URLSessionTask, id: String, context: Context, error: Error?) {
        guard dropStream(id, part: -1, task: task) != nil else { return }
        if let error {
            let code = (error as NSError).code
            if code == NSURLErrorCancelled { return }
            if Self.offlineCodes.contains(code) { fallBackSingle(id, context); continuation.yield(.waiting(id: id)); return }
            continuation.yield(.failed(id: id, status: (task.response as? HTTPURLResponse)?.statusCode, message: error.localizedDescription)); return
        }
        let destination = absolute(context.file)
        do {
            FileManager.default.discard(destination)
            try FileManager.default.moveItem(at: partial(context), to: destination)
            excludeFromBackup(destination)
            lock.withLock { contexts[id] = nil; saveContexts() }
            continuation.yield(.finished(id: id))
        } catch {
            continuation.yield(.failed(id: id, status: nil, message: "No pude guardar el archivo: \(error.localizedDescription)"))
        }
    }

    /// Sin red (o sin la que permites): no cuenta como intento. El carril rápido no espera a la red, así que una grande se
    /// gastaba sus reintentos en segundos y quedaba «Falló» para siempre al salir del Wi‑Fi; ahora sigue por el de segundo
    /// plano, que espera la red y continúa desde lo que hay (revisión del 27 nov 2026).
    static let offlineCodes: Set<Int> = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed,
                                         NSURLErrorInternationalRoamingOff]
    func waitForNetwork(_ id: String, _ context: Context) {
        DownloadTimeline.event("\(id): espera red")
        guard let token = context.token, lock.withLock({ failedTokens.insert(token).inserted }) else { return }   // una vez por archivo
        stopStreams(id)
        startParts(id: id, context: context, live: [], background: true)
        continuation.yield(.waiting(id: id))
    }

    /// Quita un pedazo del carril rápido (si sigue siendo esa tarea) y cierra su archivo.
    @discardableResult private func dropStream(_ id: String, part: Int, task: URLSessionTask) -> Stream? {
        let stream = lock.withLock { () -> Stream? in
            guard let stream = streams[id]?[part], stream.task === task else { return nil }
            streams[id]?[part] = nil
            if part >= 0, contexts[id]?.layout == Self.inPlace, contexts[id]?.parts?[part].done == false {
                contexts[id]?.parts?[part].got = stream.got; saveContexts()
            }
            return stream
        }
        try? stream?.handle.close()
        return stream
    }

    /// Junta los pedazos en el video, en orden. Se anota cada pedazo ya puesto: si la app se cierra a media unión, se sigue
    /// desde ahí (el archivo se recorta al inicio del pedazo que faltaba antes de agregarlo otra vez).
    func assemble(_ id: String) {
        guard let context = lock.withLock({ contexts[id] }), context.parts != nil else { return }
        let destination = absolute(context.file)
        if context.layout == Self.inPlace { return finalize(id, context: context, destination: destination) }
        do {
            try PartedDownload.join(context, partFile: { partFile(id, $0) }, destination: destination) { i in
                lock.withLock { contexts[id]?.assembled = i; saveContexts() }
            }
            FileManager.default.discard(partFolder(id))
            excludeFromBackup(destination)
            lock.withLock { contexts[id] = nil; peakRate[id] = nil; lastRescue[id] = nil; partWritten[id] = nil; backgroundBase[id] = nil; saveContexts() }
            continuation.yield(.finished(id: id))
        } catch {
            continuation.yield(.failed(id: id, status: nil, message: "No pude guardar el archivo: \(error.localizedDescription)"))
        }
    }

    /// Formato nuevo: todo ya está en su lugar; solo se renombra (si la app se cerró justo después, el video ya está).
    func finalize(_ id: String, context: Context, destination: URL) {
        let source = partial(context)
        do {
            try PartedDownload.finalize(partial: source, destination: destination)
            excludeFromBackup(destination)
            removeResumeFiles(id, count: context.parts?.count ?? 0)
            FileManager.default.discard(partFolder(id))
            lock.withLock { contexts[id] = nil; peakRate[id] = nil; lastRescue[id] = nil; partWritten[id] = nil; backgroundBase[id] = nil; lastSaved[id] = nil; saveContexts() }
            continuation.yield(.finished(id: id))
        } catch {
            continuation.yield(.failed(id: id, status: nil, message: "No pude guardar el archivo: \(error.localizedDescription)"))
        }
        refill()
    }

    /// Copia lo que bajó una tarea de segundo plano a su lugar del archivo (fuera de la cola del carril rápido).
    func write(_ source: URL, into destination: URL, at offset: Int64) throws { try PartedDownload.write(source, into: destination, at: offset) }

    func append(_ source: URL, to destination: URL) throws { try PartedDownload.append(source, to: destination) }

    func excludeFromBackup(_ file: URL) {
        var excluded = URLResourceValues(); excluded.isExcludedFromBackup = true
        var mutable = file; try? mutable.setResourceValues(excluded)
    }

    /// Un pedazo falló: se detienen los demás (guardando lo que llevan) y se avisa una sola vez; la cola reintenta y los pedazos
    /// siguen donde iban.
    func failParts(_ id: String, token: String?, status: Int?, message: String) {
        guard let token, lock.withLock({ failedTokens.insert(token).inserted }) else { return }
        DownloadTimeline.event("\(id): falló (\(status.map(String.init) ?? "sin código"), \(message))")
        Task {
            await cancel(id: id)
            continuation.yield(.failed(id: id, status: status, message: message))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if session === foregroundSession { return finishStream(task, error: error) }
        guard let (id, part, context) = current(task) else { return }   // una tarea vieja: ni borra el contexto de la nueva ni la marca fallida
        guard let error else {
            if context.parts == nil { lock.withLock { contexts[id] = nil; saveContexts() } }
            return
        }
        let nsError = error as NSError
        // Un corte (sin red, tiempo agotado) trae datos para continuar: se guardan.
        if let data = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data { try? data.write(to: resumeFile(id, part: part), options: .atomic) }
        if nsError.code == NSURLErrorCancelled { return }   // lo cancelamos nosotros (pausa, borrar u otro pedazo falló)
        let status = (task.response as? HTTPURLResponse)?.statusCode
        if context.parts != nil { return failParts(id, token: context.token, status: status, message: error.localizedDescription) }
        continuation.yield(.failed(id: id, status: status, message: error.localizedDescription))
    }

    /// Sin la red que pide (con «Solo con Wi‑Fi», sin Wi‑Fi): se dice «Esperando Wi‑Fi» en vez de parecer que baja.
    func urlSession(_ session: URLSession, taskIsWaitingForConnectivity task: URLSessionTask) {
        guard let (id, _, _) = current(task) else { return }
        continuation.yield(.waiting(id: id))
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async { [weak self] in self?.backgroundCompletion?(); self?.backgroundCompletion = nil }
    }
}
