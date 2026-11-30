# Hallazgos sin arreglar: Decidir, Colecciones y la guía (30 nov 2026)

Un agente revisó el código, sin cambiar nada, y dejó estos hallazgos. La sesión de pulido general se detuvo antes de
arreglarlos (Fernando pidió enfocarse en el iPhone Duo). Antes de arreglar cada uno, compruébalo en el código o en el
simulador: son la lectura de un agente.

1. **Alta. «Una por una» no ve los filtros que cambiaste en «Tres que caben».**
   - Dónde: `MatchDeckScreen.swift`, en el `onChange(of: poolKey)` que no tiene `initial:`.
   - Qué pasa: al volver a la pestaña no se recalcula el mazo.
   - Arreglo propuesto: `initial: true`, o `replacePool` al cambiar a `.deck`.
2. **Alta. El mazo se arma antes de que lleguen los datos (Letterboxd, fama, géneros) y se queda vacío.**
   - Dónde: `DecideModel+Deck.swift`.
   - Qué pasa: `deckKey` no cambia cuando llegan los datos.
   - Arreglo propuesto: un contador de datos en `deckKey`, o rearmar cuando `waitingOnData` pasa a falso.
3. **Media. `deckKey` no incluye `ratingSources`**: cambiar IMDb, Trakt o TMDB con una calificación mínima no rearma el
   mazo.
4. **Media. «Hoy no» y luego «Barajar» deja elegido un título que no se ve.**
   - Dónde: `DecideModel+Counts.swift`, en `remove()`.
   - Qué pasa: `remove()` espera la búsqueda y los pósters sin `isLoading`, así que «Barajar» sigue activo mientras tanto.
     La espera de pósters no tiene tope.
5. **Media. Repisa: «Ya la vi» se pierde al reabrir la app sin Trakt.**
   - Dónde: `RepisaModel.load` lee solo Trakt.
   - Qué pasa: con Trakt, una recarga puede borrar lo que acabas de marcar.
   - Arreglo propuesto: unir lo visto de la biblioteca local y guardar lo marcado aquí.
6. **Baja. En el modo mazo, «Ver N» de los filtros cuenta de más**: no descuenta lo visto, lo pasado, lo guardado ni Mi
   lista.
7. **Baja. En la guía de práctica, el selector de idioma no cambia el idioma de la app.**
   - Dónde: `OnboardingWelcome.swift`.
   - Qué pasa: el selector usa los ajustes de los servicios de práctica.
