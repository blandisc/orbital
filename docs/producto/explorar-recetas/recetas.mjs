// Biblioteca de la maqueta. Los datos son ejemplos, sin disponibilidad comercial implícita.
// El orden y la pertenencia vienen de la fuente. El diseño no inventa títulos para llenar huecos.
export const familias = {
  Plataformas: ['marca', '#a5e1ff', 'Selección de ejemplo'],
  Géneros: ['escena', '#cdb7ff', 'Elige el tono'],
  Estudios: ['archivo', '#f2c38e', 'Archivo de cine'],
  Premios: ['palmarés', '#ffdb86', 'Obras premiadas'],
  Años: ['anuario', '#ffd6a0', 'Año de estreno'],
  Temporadas: ['postal', '#ffb698', 'Especial de temporada'],
  Colecciones: ['álbum', '#92ebd5', 'Tu avance']
}

// Cada entrada opcional sustituye solo el motivo y el acento de su familia.
export const ediciones = {
  Netflix: ['Secretos que cambian lo que creías saber', '#ff9b93'],
  'Disney+': ['Todo depende del equipo', '#8ae9f4'],
  'HBO Max': ['La realidad tiene grietas', '#c5b0ff'],
  'Apple TV': ['Hay algo al otro lado del muro', '#d4e4ec'],
  'Ciencia ficción': ['Lo imposible empieza con una pregunta', '#98ddff'],
  Comedia: ['Hoy se rompe la rutina', '#ffcf86'],
  Romance: ['Dos personas y una ciudad', '#ffb7cc'],
  Drama: ['Todo está a punto de cambiar', '#cfb6ff'],
  Paramount: ['Del paseo por Roma al primer contacto'],
  'Warner Bros.': ['Otra oportunidad para cambiar el final'],
  Universal: ['Una comedia de confusiones'],
  Óscar: ['Escuchar, escribir, interpretar'],
  'Globos de Oro': ['Vidas bajo la mirada de otros'],
  Emmy: ['Historias contadas por capítulos'],
  Navidad: ['Una Navidad fuera de lo común', '#a8e0bf'],
  Halloween: ['Después de medianoche', '#ffb279'],
  Verano: ['Días que querrías repetir', '#ffc485'],
  1998: ['Una vida bajo cámaras. Otra, patas arriba.', '#ffe18a'],
  1995: ['Antes de que salga el sol', '#ffb598'],
  2016: ['El lenguaje de lo desconocido', '#acf0e6'],
  2022: ['La presión de vivir entre dos mundos', '#c5c2ff']
}

export const ciclos = {
  'En una noche': ['Tres historias antes del amanecer', ['tt0112471','tt6803046','tt0046250']],
  'El tiempo se repite': ['Tres maneras de romper un bucle', ['tt0107048','tt9484998','tt1631867']],
  'La vida bajo control': ['¿Quién decide por ti?', ['tt0120382','tt11280740','tt0088846']]
}

export function pagina(familia, nombre, obras, vistas = new Set()) {
  const [estilo, base, contexto] = familias[familia]
  const esFecha = Number.isInteger(Number(nombre))
  const [motivo, color] = (esFecha === (familia === 'Años') ? ediciones[nombre] : null) || []
  const ciclo = familia === 'Colecciones' ? ciclos[nombre]?.[0] : null
  const ids = new Set()
  const items = obras.filter(o => {
    if (!o?.key || ids.has(o.key)) return false
    if (familia === 'Años' && o.year !== Number(nombre)) return false
    ids.add(o.key)
    return true
  })
  const pendientes = items.filter(o => !vistas.has(o.key))
  const anuario = familia === 'Años'
  const [era, acento] = anuario ? epoca(Number(nombre)) : ['', base]
  const portada = (familia === 'Colecciones' || anuario ? pendientes[0] : null) || items[0]
  return {
    nombre, estilo, contexto, motivo: ciclo || motivo || portada?.title || '',
    color: color || acento, epoca: era,
    items, pendientes, portada, avance: items.length - pendientes.length
  }
}

export function decadas(obras) {
  const grupos = new Map()
  for (const {year} of obras) {
    if (!Number.isInteger(year) || year < 1) continue
    const d = Math.floor(year / 10) * 10
    if (!grupos.has(d)) grupos.set(d, new Set())
    grupos.get(d).add(year)
  }
  return [...grupos].sort(([a], [b]) => a - b)
    .map(([d, years]) => [d, [...years].sort((a, b) => b - a)])
}

// Tipografía y acento por época. Una edición concreta puede cambiar el acento.
function epoca(year) {
  if (year < 1970) return ['clásica', '#ffe5bd']
  if (year < 1990) return ['neón', '#ffb7eb']
  if (year < 2000) return ['noventa', '#ffcc86']
  if (year < 2010) return ['milenio', '#cee9ff']
  return ['actual', '#9df1e1']
}

// Solo para las cadenas locales y los recursos de la maqueta.
export function crearPortada({imagen, boton, trofeo, progreso}) {
  return function folio(p, corta = false) {
    if (!p.portada) return ''
    const {n, title} = p.portada
    const album = p.estilo === 'álbum'
    const etiqueta = album ? (p.pendientes.length ? 'Siguiente pendiente' : 'Completada') : p.contexto
    const visual = imagen(n, 1) + (p.estilo === 'palmarés' && p.nombre === 'Óscar' ? trofeo : '')
    const contenido = visual + '<span class="label">' + etiqueta + '</span>' +
      '<strong class="' + (p.epoca ? 'foil' : '') + '">' + p.nombre + '</strong>' +
      (album && corta ? progreso(p) : '<span class="lead">' + p.motivo + '</span>') +
      (corta || p.motivo === title ? '' : '<em>' + title + ' ›</em>')
    return boton(corta ? p.nombre : '@' + n, contenido,
      ['folio', p.estilo, p.epoca, corta ? 'short' : ''].join(' '), 'style="--ink:' + p.color + '"')
  }
}
