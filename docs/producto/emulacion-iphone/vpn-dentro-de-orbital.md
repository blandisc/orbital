# La VPN local dentro de Orbital (investigación, 7 dic 2026)

Pedido: que Orbital Ultra no necesite la app LocalDevVPN para el modo rápido (JIT). Hoy Fer tiene que abrirla y
prenderla antes de jugar Xbox o GameCube.

## Para Fer, en corto

- **Se puede, y es chico.** LocalDevVPN no es una VPN de verdad. No manda nada a internet. Es un «espejo» de ~100 líneas:
  cada paquete que Orbital manda a la dirección falsa `10.7.0.1` se le regresa al mismo iPhone con el remitente y el
  destino volteados. Así Orbital le habla al servicio de depuración del propio iPhone como si fuera una computadora.
  Lo escribimos de cero dentro de Orbital Ultra.
- **Qué ves tú:** la primera vez, un aviso de iOS «Orbital quiere agregar configuraciones de VPN», con el código o Face ID.
  Después, nada: Orbital la prende sola al tocar «Jugar» y la apaga al terminar. Arriba aparece el ícono «VPN» unos
  segundos.
- **Tailscale (la tele):** iOS deja **una sola VPN prendida a la vez**. Si Orbital prende la suya, **Tailscale se apaga**
  mientras dura el arranque del juego, y viceversa. Por eso la de Orbital debe vivir solo los ~5–20 s que tarda el modo
  rápido y apagarse sola; después hay que volver a prender Tailscale. Esto **ya pasa hoy** con LocalDevVPN (es el mismo
  límite de iOS), así que no empeora. Mejora posible (paso 4): Orbital recuerda si Tailscale estaba prendido y lo vuelve
  a prender con el atajo de Siri de Tailscale, o le avisa a Fer.
- **Recomendación: VP-A**, construirla (unos 3–4 días con la prueba en el iPhone), detrás de la prueba mínima de abajo.

## Cómo lo hacen otros (comprobado en el código, 7 dic)

| Proyecto | Cómo | Licencia | ¿Se usa? |
| --- | --- | --- | --- |
| LocalDevVPN (`jkcoxson/LocalDevVPN`, antes StosVPN de SideStore) | `TunnelProv/PacketTunnelProvider.swift`: interfaz `10.7.0.0/24`, ruta solo a `10.7.0.1/32`, `excludedRoutes = [.default()]`; lee paquetes IPv4 y voltea los 4 bytes de origen y destino (offset 12 y 16), los vuelve a escribir. | «StosVPN License»: MIT + atribución obligatoria + no clonar el proyecto entero con su marca. La versión vieja (`LICENSE-old`) era MIT pura. | Escribimos de cero (la idea no tiene dueño y son 40 líneas); si se copia algo, atribución en el README. |
| StikDebug | Antes traía VPN propia (em_proxy, WireGuard falso); hoy manda al usuario a LocalDevVPN. | AGPL | No. |
| SideStore `em_proxy` / `minimuxer` | em_proxy: túnel tipo WireGuard en Rust que hace el mismo volteo; minimuxer: usbmuxd falso. | AGPL / mezcla | No (AGPL). |
| Jitterbug | Usaba VPN de WireGuard externa + libimobiledevice. | GPL/LGPL | No. |
| idevice (`jkcoxson/idevice`) | Solo el cliente; asume que el túnel ya existe. Ya lo tenemos en `libidevice_ffi.a`. | MIT | Ya está. |

Nota: los checksums IP/TCP no cambian al voltear origen y destino (la suma es la misma), por eso basta con el volteo.

## Parte técnica

### Piezas

1. **Extensión `OrbitalVPN`** (`<bundle ultra>.VPN`, `com.apple.networkextension.packet-tunnel`), solo Ultra, solo iPhone,
   como el paso de motores de `project.yml`. Clase `NEPacketTunnelProvider` con:
   - `NEIPv4Settings(addresses: ["10.7.0.0"], subnetMasks: ["255.255.255.0"])`, `includedRoutes` = `10.7.0.1/32`,
     `excludedRoutes = [.default()]`. Nada de DNS, nada de IPv6: el resto del tráfico sigue por wifi normal.
   - El bucle `readPackets` → voltear → `writePackets`.
   - Memoria: el límite de una extensión de túnel en iOS es ~50 MB; esta usa 2–4 MB (sin librerías). No meter idevice
     aquí.
2. **Entitlements** en la app y en la extensión: `com.apple.developer.networking.networkextension = [packet-tunnel-provider]`.
   La cuenta de paga (equipo B7KRCF776Z) puede firmarlo: la capacidad «Network Extensions» está abierta a cualquier
   cuenta de pago para packet tunnel (las cuentas gratuitas no). Hay que prenderla en el App ID de Ultra y de la
   extensión y regenerar los perfiles. **No hace falta App Group ni llavero compartido**: la extensión no sabe nada del
   emparejamiento; la dirección va fija o en `providerConfiguration`.
3. **En la app** (`RapidModeProbe` / `RapidLaunch`): `NETunnelProviderManager.loadAllFromPreferences`; si no hay, crear uno
   (`providerBundleIdentifier`, `serverAddress = "10.7.0.1"`, `localizedDescription = "Orbital modo rápido"`) y
   `saveToPreferences` (aquí sale el aviso de iOS, una sola vez). Al tocar «Jugar»: `connection.startVPNTunnel()`, esperar
   `NEVPNStatusDidChange` = `.connected` (tope 3 s), seguir con el JIT de siempre (`PuertoRemoto.ip` ya es `10.7.0.1`),
   y `stopVPNTunnel()` cuando el depurador se suelta.
   - Sin reglas «on demand»: on-demand reacciona a redes/dominios, no a «Orbital necesita JIT», y dejaría la VPN pegada
     peleándose con Tailscale. Arranque y apagado manuales desde la app es lo correcto.
   - Si LocalDevVPN ya está prendida, no prender la propia (`RapidModeProbe` ya ve la `utun` con 10.7.x).

### Riesgos

- **Tailscale**: una sola VPN a la vez; prender la nuestra desconecta Tailscale sin aviso (iOS no lo dice). Mitigación:
  sesión corta, apagar al terminar, y en la ficha del juego avisar «Tailscale se apaga mientras abre el juego». Si Fer
  necesita la tele durante el juego (bajar partidas), hay que volver a prender Tailscale.
- **Que iOS bloquee el truco**: el volteo funciona porque el tráfico al servicio local (RemoteXPC/lockdown por el túnel
  de emparejamiento) se acepta desde la interfaz `utun`. Apple podría filtrarlo en una versión futura; afectaría igual a
  LocalDevVPN y StikDebug, que hoy funcionan en iOS 27. Comprobar en la prueba.
- **Suspensión**: la extensión vive en su propio proceso, iOS no la suspende mientras la VPN está conectada; el riesgo
  sigue siendo el depurador (ya cubierto por el diseño GC-B con Orbital al frente).
- **Batería**: despreciable; solo pasan paquetes de 10.7.0.1 y unos segundos.
- **Firma**: si el perfil no trae la capacidad, `saveToPreferences` falla con «permission denied»; se nota en la prueba.
- **Mac/Catalyst**: la extensión no se copia ahí (igual que los motores).

### Plan

| Paso | Qué | Tamaño |
| --- | --- | --- |
| VP-0 | Prueba mínima (abajo) en el iPhone de Fer | ½ día |
| VP-1 | Extensión `OrbitalVPN` en `project.yml` (solo Ultra + iPhone), capacidad en el App ID, perfiles | 1 día |
| VP-2 | Prender/apagar desde `RapidLaunch`, estados en el telón (`-demo-jit sin-vpn` ya existe), prueba de UI en simulador con la VPN fingida | 1 día |
| VP-3 | Probar Battlefront II y Pikmin con LocalDevVPN desinstalada; medir segundos extra (esperado <1 s) | ½ día |
| VP-4 | Tailscale: recordar si estaba prendido y avisar o reabrirlo | ½–1 día |

### Prueba mínima (VP-0), como la «Prueba JIT»

`ios/scripts/prueba-vpn-propia.sh <udid>`: app «Prueba VPN» con la extensión de arriba y un botón. Al tocarlo:

1. Crea y guarda la configuración (debe salir el aviso de iOS).
2. `startVPNTunnel()` y espera `.connected`.
3. Con LocalDevVPN **apagada**, abre una conexión TCP a `10.7.0.1` en el puerto RSD que busca `PuertoRemoto`
   (o llama `tunnel_create_rppairing` de idevice con el emparejamiento ya guardado) y escribe «conectó / no conectó».
4. `stopVPNTunnel()`.

Pasa si conecta y Tailscale se puede volver a prender después. Si falla en el paso 1, es la firma; si falla en el 3,
es el truco del volteo en iOS 27.

## Fuentes

- https://github.com/jkcoxson/LocalDevVPN (`TunnelProv/PacketTunnelProvider.swift`, `LICENSE`, `LICENSE-old`)
- https://github.com/seomin0610/LocalDevVPN (fork)
- https://developer.apple.com/documentation/networkextension/packet-tunnel-provider
- `ios/Engines/OrbitalJIT/Sources/PuertoRemoto.swift`, `ios/App/Sources/Platform/RapidModeProbe.swift`

## Estado (7 dic 2026, tarde)

Fernando: «completa todo lo que creas necesario». Se saltó VP-0 (la prueba va directo en Orbital) y se construyeron:

- **VP-1**: extensión `ios/App/VPN/PacketTunnelProvider.swift` (target `OrbitalVPN`, `mx.iracheta.orbital.vpn`), solo la
  ruta a `10.7.0.1`; el paso «VPN local» de `project.yml` la quita fuera de Ultra en el iPhone (`VPNEditionTests`).
- **VP-2**: `Platform/LocalTunnel.swift`; `RapidLaunch.prepare` la prende si no hay VPN y la apaga al terminar.
  `RapidModeProbe` ya no pide la de StikDebug cuando la extensión está.
- **VP-4 (parte)**: si la nuestra apagó otra VPN, al volver Orbital avisa «Vuelve a prender Tailscale…» (`GameSession`).
- Compila (simulador). **Sin probar en un iPhone**: falta firmar con el permiso de VPN en los App IDs (Xcode lo agrega
  con firma automática) e instalar; VP-3 (Battlefront II y Pikmin con LocalDevVPN desinstalada) con Fer.
