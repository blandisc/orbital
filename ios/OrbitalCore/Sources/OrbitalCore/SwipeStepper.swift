import Foundation

/// El pad táctil del control (gesto → flechas), sin SwiftUI: así se prueba. Con fricción (Fernando, 8 dic 2026: «muy
/// sensible»): una zona muerta antes de decidir, el eje fijo todo el gesto, un umbral por paso según el tamaño del pad,
/// los pasos después del primero más caros y un tope de pasos por gesto. Los valores llegan de `DS.Remote` (la app).
public struct SwipeStepper: Sendable {
    public enum Direction: Sendable, Equatable { case up, down, left, right }
    public enum Axis: Sendable, Equatable { case horizontal, vertical }

    public struct Config: Sendable, Equatable {
        /// Lo que se mueve el dedo antes de decidir el eje (pt).
        public var deadZone: Double
        /// Cuánto debe ganar un eje al otro para fijarse (1,5 = 50 % más).
        public var axisDominance: Double
        /// El umbral de un paso: esta parte de la dimensión del pad en ese eje…
        public var stepShare: Double
        /// …y nunca menos de esto (pt)…
        public var minStep: Double
        /// …ni más que esto (pt): en un pad muy ancho (el Duo abierto, de pie) un tercio pedía cruzar media pantalla para una
        /// flecha (Fer, 11 dic 2026: «tienes que mover el dedo demasiado a la derecha»). El paso es del dedo, no del pad.
        public var maxStep: Double
        /// Cuánto más cuesta cada paso después del primero.
        public var repeatCost: Double
        /// Cuántos pasos manda un gesto como máximo.
        public var maxSteps: Int
        /// Lo que se puede mover el dedo y seguir siendo toque (pt)…
        public var tapSlop: Double
        /// …y lo que puede durar (s).
        public var tapDuration: Double

        public init(deadZone: Double, axisDominance: Double, stepShare: Double, minStep: Double, repeatCost: Double,
                    maxSteps: Int, tapSlop: Double, tapDuration: Double, maxStep: Double = .infinity) {
            self.deadZone = deadZone; self.axisDominance = axisDominance; self.stepShare = stepShare
            self.minStep = minStep; self.maxStep = max(minStep, maxStep); self.repeatCost = repeatCost; self.maxSteps = maxSteps
            self.tapSlop = tapSlop; self.tapDuration = tapDuration
        }
    }

    /// Lo que devuelve cada movimiento: las flechas nuevas y si con ellas se llegó al tope.
    public struct Output: Sendable, Equatable {
        public var steps: [Direction]
        public var reachedCap: Bool
        public init(steps: [Direction] = [], reachedCap: Bool = false) { self.steps = steps; self.reachedCap = reachedCap }
    }

    public let config: Config
    public let padWidth: Double
    public let padHeight: Double
    public private(set) var axis: Axis?
    public private(set) var stepCount = 0
    private let startX: Double
    private let startY: Double
    private let startTime: Double
    /// Desde dónde cuenta el paso siguiente, en el eje fijo (relativo al inicio).
    private var anchor = 0.0
    private var maxTravel = 0.0

    public init(padWidth: Double, padHeight: Double, startX: Double, startY: Double, startTime: Double, config: Config) {
        self.padWidth = padWidth; self.padHeight = padHeight; self.config = config
        self.startX = startX; self.startY = startY; self.startTime = startTime
    }

    /// El umbral del primer paso en un eje (los siguientes cuestan `repeatCost` veces esto).
    public func stepThreshold(_ axis: Axis) -> Double {
        min(config.maxStep, max(config.minStep, (axis == .horizontal ? padWidth : padHeight) * config.stepShare))
    }

    /// El dedo está en (x, y): las flechas que tocan ahora.
    public mutating func move(x: Double, y: Double) -> Output {
        let dx = x - startX, dy = y - startY
        maxTravel = max(maxTravel, hypot(dx, dy))
        if axis == nil {
            guard hypot(dx, dy) >= config.deadZone else { return Output() }
            if abs(dx) >= config.axisDominance * abs(dy) {
                axis = .horizontal
            } else if abs(dy) >= config.axisDominance * abs(dx) {
                axis = .vertical
            } else {
                return Output()   // en diagonal: sigue esperando
            }
        }
        guard let axis else { return Output() }
        let pos = axis == .horizontal ? dx : dy
        var out = Output()
        while stepCount < config.maxSteps {
            let cost = stepThreshold(axis) * (stepCount == 0 ? 1 : config.repeatCost)
            let delta = pos - anchor
            guard abs(delta) >= cost else { break }
            anchor += delta > 0 ? cost : -cost
            stepCount += 1
            switch axis {
            case .horizontal: out.steps.append(delta > 0 ? .right : .left)
            case .vertical: out.steps.append(delta > 0 ? .down : .up)
            }
            if stepCount == config.maxSteps { out.reachedCap = true }
        }
        return out
    }

    /// Al soltar en (x, y) a los `time` s: ¿fue un toque (la A)?
    public mutating func end(x: Double, y: Double, time: Double) -> Bool {
        maxTravel = max(maxTravel, hypot(x - startX, y - startY))
        return stepCount == 0 && maxTravel < config.tapSlop && time - startTime < config.tapDuration
    }
}
