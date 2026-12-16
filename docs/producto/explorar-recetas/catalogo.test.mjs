import test from 'node:test'
import assert from 'node:assert/strict'
import {sellos,servicios,obras} from './catalogo.mjs'

test('Las dos recetas conservan los accesos y cada uno tiene arte y obras identificables',()=>{
  assert.equal(sellos.length,11)
  assert.equal(servicios.length,7)
  const ids=new Set()
  for(const [nombre,arte,tono,motivo,...titulos] of [...sellos,...servicios]){
    assert(nombre && arte && motivo && !ids.has(arte))
    ids.add(arte)
    assert.match(tono,/^#[0-9a-f]{6}$/)
    assert(titulos.length>=2)
    assert.equal(new Set(titulos).size,titulos.length)
    for(const id of titulos){
      assert.match(id,/^\d{7,8}$/)
      assert(obras[id][0] && Number.isInteger(obras[id][1]))
    }
  }
})
