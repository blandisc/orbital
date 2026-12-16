import {test} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {gunzipSync} from 'node:zlib'
import {archivo,galas} from './premios.mjs'
const datos = JSON.parse(gunzipSync(readFileSync(new URL('premios.json.gz',import.meta.url))))
test('Se mantienen las seis colecciones y los filtros funcionan en ambos sentidos',()=>{
  for(const id of Object.keys(galas)){
    const p=archivo(datos,id)
    assert(p.ramas.length>1 && p.fechas.length>1)
    const rama=galas[id][1]
    const lista=archivo(datos,id,'',rama)
    assert(lista.obras.length>0)
    const fecha=lista.obras[0].fecha
    const cruce=archivo(datos,id,fecha,rama)
    assert(cruce.obras.length>0 && cruce.obras.every(o=>o.fecha===fecha && o.category===rama))
    assert(datos[id].every(f=>f[0]<=2026 && f[2]))
  }
})
test('El Óscar conserva las dos ediciones de 1930, categorías históricas, empates y créditos',()=>{
  const p=archivo(datos,'oscar')
  assert.equal(p.fechas.length,98)
  assert.equal(p.ramas.length,66)
  assert.equal(p.fechas.filter(e=>e.startsWith('1930')).length,2)
  assert.equal(archivo(datos,'oscar','2026 · 98.ª','Cortometraje de ficción').obras.length,2)
  assert.equal(archivo(datos,'oscar','1998 · 70.ª','Casting').obras.length,0)
  assert.equal(archivo(datos,'oscar','2026 · 98.ª','Casting').obras[0].imdb,'tt30144839')
  assert.equal(archivo(datos,'oscar','2017 · 89.ª','Edición de sonido').obras[0].imdb,'tt2543164')
})
test('El Ariel agrupa las personas de una película sin perder créditos',()=>{
  const a=archivo(datos,'ariel','2024','Película')
  assert.equal(a.obras.length,1)
  assert(a.obras[0].creditos.has('Paloma Productions'))
})
