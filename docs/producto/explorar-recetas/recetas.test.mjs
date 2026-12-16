import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {pagina, familias, decadas, ciclos} from './recetas.mjs'

const catalogo = JSON.parse(readFileSync(new URL('../../../tests/fixtures/motor/recorrido-piloto.json', import.meta.url)))
const a = {...catalogo[0], year: 1998}, b = {...catalogo[1], year: 1995}

test('Siete familias se resuelven con o sin contenido editorial', () => {
  assert.equal(Object.keys(familias).length, 7)
  for (const f of Object.keys(familias)) {
    assert.equal(pagina(f,'1998',[]).portada, undefined)
    assert.deepEqual(pagina(f,'1998',[a,a]).items,[a])
    assert.equal(pagina(f,'1998',[a]).color, f === 'Años' ? '#ffe18a' : familias[f][1])
  }
})
test('El anuario separa fechas, ignora datos ausentes y no rellena con otro año', () => {
  assert.deepEqual(decadas([a,b,a,{}, {year:2022}]),[[1990,[1998,1995]],[2020,[2022]]])
  assert.deepEqual(pagina('Años','1998',[a,b]).items,[a])
  assert.equal(pagina('Años','1999',[a,b]).portada,undefined)
  assert.equal(pagina('Años','2001',[{...b,year:2001}]).motivo,b.title)
})
test('La siguiente pendiente respeta la lista original y el progreso se comparte por IMDb', () => {
  for (const [nombre,[,ids]] of Object.entries(ciclos)) {
    const obras=ids.map(id=>catalogo.find(x=>x.key===id))
    assert.ok(obras.every(Boolean))
    const p=pagina('Colecciones',nombre,obras,new Set([ids[0]]))
    assert.deepEqual(p.items,obras)
    assert.equal(p.portada,obras[1])
    assert.equal(p.avance,1)
    assert.equal(pagina('Colecciones',nombre,obras,new Set(ids)).pendientes.length,0)
  }
})
test('Dos obras de un año mantienen su lugar aunque cambie la destacada', () => {
  const otra = {...b,year:1998}
  const p = pagina('Años','1998',[a,otra],new Set([a.key]))
  assert.equal(p.portada,otra)
  assert.equal(p.epoca,'noventa')
  assert.equal(pagina('Años','2022',[]).epoca,'actual')
  assert.deepEqual(p.items,[a,otra])
})
