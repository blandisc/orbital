import OrbitalCore

extension ParaTiModel {
    /// Ninguna fuente dio estantes: el feed cae a lo que está en tendencia y a la invitación a conectar fuentes.
    /// Vacío de verdad: ya terminó una carga y no hay nada. Antes de la primera carga no está vacío, está por llegar (revisión 2 del
    /// 11 nov: Explorar se veía en blanco o invitaba a sumar fuentes un instante antes de que llegara lo primero).
    public var feedIsEmpty: Bool { hasLoaded && !isLoading && visibleShelves.isEmpty }
    /// Lo que se ve antes de que llegue algo: el esqueleto desde el primer cuadro, no un hueco.
    public var showsFirstSkeleton: Bool { !hasLoaded || isLoading }
    /// Mostrar «Conecta Trakt o tu Orbital»: no hay ninguna fuente tuya (solo lo que está en tendencia).
    public var needsSources: Bool { feedIsEmpty || isGeneric }
    /// «Series · Películas» solo tiene sentido si algún estante lo respeta.
    public var hasKindSplit: Bool { shelves.contains(where: \.splitsKinds) }
}
