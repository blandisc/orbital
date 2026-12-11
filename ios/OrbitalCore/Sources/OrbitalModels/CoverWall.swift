import Foundation

/// El orden del muro de pósters de la portada de Para ti (la vista `MosaicCover` solo lo pinta). Los primeros pesan más
/// (los del mosaico). Con los mismos pósters (al volver del mosaico o de otra pestaña), el mismo muro. Si llegaron más
/// distintos, otro con todos (antes solo se cambiaban los repetidos de arriba y abajo quedaban franjas de los mismos:
/// auditoría del 31 oct 2026). Si son pocos, se repiten en tandas revueltas, sin dos iguales juntos al unir tandas.
public struct CoverWall: Equatable, Sendable {
    /// De qué pósters salió y en qué orden quedó.
    public var source: [String] = []
    public var order: [String] = []
    public init(source: [String] = [], order: [String] = []) { self.source = source; self.order = order }

    public func next(for posters: [String], size: Int, shuffle: ([String]) -> [String] = { $0.shuffled() }) -> CoverWall {
        let now = Set(posters)
        // El muro solo enseña pósters que siguen ahí: al jalar hacia el mosaico, éste arranca con los pósters del muro en su
        // lugar, y uno que ya no está en el mosaico (de una carga anterior) no se podía sembrar (Fer, 11 dic 2026: «que sean
        // exactamente los mismos pósters»).
        if !order.isEmpty, Set(order).isSubset(of: now), now.isSubset(of: Set(source)) || Set(order).count >= min(now.count, size) { return self }
        // Menos de los mismos (quitaste uno con «No me interesa»): el mismo muro, y solo el hueco de los que se fueron se llena.
        if !order.isEmpty, now.isSubset(of: Set(source)), !now.isEmpty { return CoverWall(source: posters, order: patched(keeping: posters)) }
        var seen = Set<String>()
        let distinct = Array(posters.filter { seen.insert($0).inserted }.prefix(size))
        var wall: [String] = []
        while !distinct.isEmpty, wall.count < size {
            var batch = shuffle(distinct)
            if let last = wall.last, batch.first == last, batch.count > 1 { batch.swapAt(0, batch.count - 1) }
            wall += batch
        }
        return CoverWall(source: posters, order: Array(wall.prefix(size)))
    }

    /// El orden de siempre, con los que ya no están cambiados por los que siguen (primero los que el muro no tenía), sin
    /// dos iguales juntos cuando se puede.
    private func patched(keeping posters: [String]) -> [String] {
        let now = Set(posters)
        var spare = posters.filter { !Set(order).contains($0) }
        var cycle = 0
        var out: [String] = []
        for p in order {
            if now.contains(p) { out.append(p); continue }
            var pick: String
            if !spare.isEmpty { pick = spare.removeFirst() } else { pick = posters[cycle % posters.count]; cycle += 1 }
            if pick == out.last, posters.count > 1 { pick = posters[(cycle) % posters.count]; cycle += 1 }
            out.append(pick)
        }
        return out
    }
}

/// El muro de la última vez: vive en `ParaTiModel` (antes era una variable global de la vista) y sobrevive a que la
/// pantalla se vuelva a armar.
@MainActor
public final class CoverWallMemory {
    public private(set) var last = CoverWall()
    public init() {}
    public func order(for posters: [String], size: Int) -> [String] {
        last = last.next(for: posters, size: size)
        return last.order
    }
}
