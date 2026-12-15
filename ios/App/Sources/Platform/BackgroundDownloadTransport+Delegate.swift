import Foundation
import UIKit
import OrbitalCore

/// Lo que `URLSession` le cuenta a la sesión de fondo: avance, archivo terminado, errores, y el carril rápido por pedazos.
extension BackgroundDownloadTransport {
    // MARK: URLSessionDownloadDelegate
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let (id, part, context) = current(downloadTask) else { return }   // una tarea vieja (cambiada o cancelada): no cuenta
        if let part, context.parts != nil {
            // Con datos de reanudación `totalBytesWritten` ya incluye lo que esa tarea había bajado; se suma a lo que ya tenía el
            // archivo del pedazo (lo del carril rápido).
            let base = lock.withLock { backgroundBase[id]?[part] } ?? got(id, part)
            lock.withLock { backgroundBase[id, default: [:]][part] = base; partWritten[id, default: [:]][part] = base + totalBytesWritten }
            return reportParts(id, context)
        }
        let response = downloadTask.response as? HTTPURLResponse
        var base: Int64 = 0
        var total: Int64? = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : nil
        if !context.usedResumeData, response?.statusCode == 206, let range = response?.value(forHTTPHeaderField: "Content-Range"),
           let parts = range.split(separator: "/").last, let full = Int64(parts) { total = full; base = full - max(totalBytesExpectedToWrite, 0) }
        report(id, written: base + totalBytesWritten, total: total)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let (id, part, context) = current(downloadTask) else {
            // Sin contexto pero sin otra tarea vigente (se perdió al cerrar la app): que la cola lo vuelva a pedir, no que se
            // quede «descargando» para siempre.
            if let id = Self.parse(downloadTask.taskDescription)?.id, lock.withLock({ contexts[id] }) == nil {
                continuation.yield(.failed(id: id, status: nil, message: "Se perdió la descarga; se vuelve a pedir"))
            }
            return
        }
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            // Demasiadas conexiones a la vez (el servidor dice «espera»): ese pedazo se pide otra vez en un rato, cuando otro
            // termine y libere lugar; los demás siguen.
            if let part, context.parts != nil, status == 429 || status == 503 { return retryPart(id, part: part, token: context.token) }
            // Un 403/404/410 no es un archivo: Real-Debrid dice que el enlace caducó.
            if context.parts != nil { return failParts(id, token: context.token, status: status, message: DownloadMessages.forStatus(status)) }
            continuation.yield(.failed(id: id, status: status, message: DownloadMessages.forStatus(status)))
            return
        }
        if let part, let parts = context.parts, part < parts.count { return finishPart(id, part: part, location: location, status: status, parts: parts) }
        let destination = absolute(context.file)
        do {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if status == 206, !context.usedResumeData {
                // Un trozo (se pidió con Range): solo sirve si el parcial está ahí; si no, se pide completo otra vez.
                guard FileManager.default.fileExists(atPath: destination.path) else {
                    continuation.yield(.failed(id: id, status: nil, message: "Falta el archivo parcial"))
                    return
                }
                try append(location, to: destination)
            } else {
                FileManager.default.discard(destination)
                try FileManager.default.moveItem(at: location, to: destination)
            }
            excludeFromBackup(destination)
            FileManager.default.discard(resumeFile(id))
            continuation.yield(.finished(id: id))
        } catch {
            continuation.yield(.failed(id: id, status: nil, message: "No pude guardar el archivo: \(error.localizedDescription)"))
        }
    }

    func retryPart(_ id: String, part: Int, token: String?, message: String = DownloadMessages.forStatus(429), now: Bool = false) {
        let key = "\(id)#\(part)"
        let attempt = lock.withLock { () -> Int in throttled[key, default: 0] += 1; return throttled[key]! }
        DownloadTimeline.event("pedazo \(part) de \(id): se vuelve a pedir (intento \(attempt), \(message))")
        guard attempt <= Self.throttleRetries else {
            return failParts(id, token: token, status: 429, message: message)
        }
        Task {
            // Un pedazo atorado se vuelve a pedir ya (el servidor no está saturado, solo dejó de mandar); un 429, con espera.
            _ = await Task.nap(nanoseconds: UInt64(now ? 1 : min(30, 2 << min(attempt, 4))) * 1_000_000_000)
            guard let context = lock.withLock({ contexts[id] }), context.token == token else { return }
            let live = await session.allTasks.filter { Self.parse($0.taskDescription)?.id == id }
            startParts(id: id, context: context, live: live)
        }
    }

    /// Un pedazo (o, en el formato nuevo, un rango de pedazos) terminó en segundo plano. Formato nuevo: se copia a su lugar
    /// del archivo `.descargando`. Viejo: se guarda aparte (si el carril rápido ya había bajado el principio, va detrás).
    func finishPart(_ id: String, part: Int, location: URL, status: Int, parts given: [Part]) {
        let size = (try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? Int64) ?? 0
        guard let context = lock.withLock({ contexts[id] }) else { return }
        let token = context.token
        // Justo al volver a la app ese pedazo ya lo baja el carril rápido: este resultado se tira (escribirían los dos el archivo).
        if lock.withLock({ streams[id]?[part] != nil }) { return }
        let parts = context.parts ?? given
        let inPlace = context.layout == Self.inPlace
        let through = inPlace ? min(parts.count - 1, max(part, parts[part].through ?? part)) : part
        let have = min(parts[part].size, got(id, part))
        let from = parts[part].start + have
        // Un 200 a una petición de pedazo trae el archivo entero (el servidor ignoró el Range): no sirve como pedazo.
        guard status == 206, size == parts[through].end - from + 1 else {
            return failParts(id, token: token, status: nil, message: "El servidor no mandó el pedazo completo")
        }
        do {
            if inPlace { try write(location, into: partial(context), at: from) }
            else {
                try FileManager.default.createDirectory(at: partFolder(id), withIntermediateDirectories: true)
                if have > 0 { try append(location, to: partFile(id, part)) }
                else {
                    FileManager.default.discard(partFile(id, part))
                    try FileManager.default.moveItem(at: location, to: partFile(id, part))
                }
            }
        } catch {
            return failParts(id, token: token, status: nil, message: "No pude guardar el archivo: \(error.localizedDescription)")
        }
        FileManager.default.discard(resumeFile(id, part: part))
        markPartsDone(id, parts: part...through)
    }

    /// Pedazos completos (por cualquier carril): se anotan y, si eran los últimos, se termina el video; si no, con la app a la
    /// vista la conexión que se soltó toma el siguiente pedazo de la fila.
    func markPartsDone(_ id: String, parts done: ClosedRange<Int>, fromStream: Bool = false) {
        let allDone = lock.withLock { () -> Bool in
            for part in done {
                throttled["\(id)#\(part)"] = nil
                contexts[id]?.parts?[part].done = true
                if contexts[id]?.layout == Self.inPlace, let size = contexts[id]?.parts?[part].size { contexts[id]?.parts?[part].got = size }
                contexts[id]?.parts?[part].through = nil
                partWritten[id]?[part] = nil
                backgroundBase[id]?[part] = nil
            }
            saveContexts()
            return contexts[id]?.parts?.allSatisfy(\.done) ?? false
        }
        if allDone { return assemble(id) }
        guard let context = lock.withLock({ contexts[id] }) else { return }
        reportParts(id, context)
        // Solo si la soltó el carril rápido: una de segundo plano (sin red) no se duplica con conexiones rápidas.
        if fromStream, lock.withLock({ inForeground }) {
            lock.withLock { _ = hungry.insert(id) }
            refill()
        }
    }
}
