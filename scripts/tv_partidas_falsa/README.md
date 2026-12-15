# TV de partidas de mentira

Una TV de partidas en memoria para probar en el simulador lo que el iPhone junta con la TV (Partidas, «Traer de Archivos»)
sin tocar la TV de verdad. Contesta lo justo de `orbital/api/saves.py` y en `GET /control` dice qué le llegó.

```bash
python3 scripts/tv_partidas_falsa/tv_partidas_falsa.py 8791 [partida.sav] [nombre-en-la-tv]
```

La app se abre con `-demo -demo-partidas-tv http://127.0.0.1:8791`. La usa `PartidasKirbyUITests` (caso 3 de Kirby), que
se salta si `/control` no contesta. Solo necesita Python 3; nada de secretos ni de red fuera de la Mac.
