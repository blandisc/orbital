// Una fila representa una concesión o crédito. La obra puede tener varias, incluso el mismo año.
export const galas = {
  oscar: ['Óscar','Mejor película','#f5cd80'],
  emmy: ['Emmy','Outstanding Drama Series','#f3c581'],
  globe: ['Globos de Oro','Best Motion Picture – Drama','#f4ae7c'],
  palm: ['Cannes',"Palme d'Or",'#e9da8d'],
  bafta: ['BAFTA','Best Film','#d9b2ff'],
  ariel: ['Ariel','Película','#85e2d5']
}

const traducciones = {
  'Outstanding Drama Series':'Serie dramática','Outstanding Comedy Series':'Serie de comedia',
  'Best Film':'Mejor película','Best Director':'Dirección','Best Actor':'Actor','Best Actress':'Actriz',
  'Best Motion Picture – Drama':'Película dramática','Best Motion Picture – Musical or Comedy':'Comedia o musical',
  'Best Animated Film':'Película animada','Best Animated Feature Film':'Película animada',
  'Best Actress in a Leading Role':'Actriz principal','Best Actor in a Leading Role':'Actor principal',
  'Best Actress in a Supporting Role':'Actriz de reparto','Best Actor in a Supporting Role':'Actor de reparto',
  'Best Screenplay':'Guion','Best Original Screenplay':'Guion original','Best Adapted Screenplay':'Guion adaptado',
  'Best Cinematography':'Fotografía','Best Costume Design':'Vestuario','Best Editing':'Montaje',
  'Best Original Score':'Música original','Best Original Song':'Canción original',
  "Palme d'Or":'Palma de Oro',"Caméra d'Or":'Cámara de Oro','Jury Prize':'Premio del jurado',
  "Short Film Palme d'Or":'Palma de Oro al cortometraje','Grand Prix':'Gran Premio'
}
export const categoria = texto => traducciones[texto] || texto
export const fecha = (id, fila) => id === 'oscar' ? fila[0] + ' · ' + fila[5] + '.ª' : String(fila[0])

export function archivo(datos, id, edicion = '', rama = '') {
  const filas = datos[id]
  const principal = galas[id][1]
  const unicas = xs => [...new Set(xs)]
  const fechas = unicas(filas.map(f => fecha(id, f)))
  const ramas = unicas(filas.map(f => f[1])).sort((a,b) =>
    a === principal ? -1 : b === principal ? 1 : categoria(a).localeCompare(categoria(b),'es'))
  const coincide = f => !edicion || fecha(id,f) === edicion
  const vigentes = new Set(filas.filter(coincide).map(f => f[1]))
  const resultados = new Map()
  for (const f of filas) {
    if (!coincide(f) || (rama && f[1] !== rama)) continue
    const [year,category,title,credit,imdb,number] = f
    const clave = JSON.stringify([year,number,category,imdb || title])
    if (!resultados.has(clave)) resultados.set(clave, {fecha:fecha(id,f),category,title,imdb,creditos:new Set()})
    if (credit) resultados.get(clave).creditos.add(credit)
  }
  const prioridad = o => o.category === principal ? 0 : 1
  const obras = [...resultados.values()]
  if (edicion) obras.sort((a,b) => prioridad(a)-prioridad(b))
  return {fechas, ramas, vigentes, obras}
}
