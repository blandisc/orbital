#!/bin/zsh
# uso: barrido.sh <postura> [solo,estas]   — toma una captura por pantalla en la postura actual
U=BE0421AA-CB71-48D3-9AF5-B2503DA0A086; P=$1; OUT=/tmp/duo-barrido/$P; mkdir -p $OUT
B=(-demo -demo-no-idle -demo-mute -demo-free-tabs); [[ $P == M ]] && B+=(-demo-duo-half)
typeset -A S
S=(
 inicio "-demo-tab 0" explorar "-demo-tab 1" buscar "-demo-tab 2" buscar-dune "-demo-tab 2 -demo-search dune"
 buscar-nada "-demo-tab 2 -demo-search zzzqqq" biblioteca "-demo-tab 3 -demo-trakt" ficha-peli "-demo-title movie:tt1160419"
 ficha-serie "-demo-tmdb -demo-title series:tt0386676" reproductor "-demo-title series:tt0386676 -demo-open play"
 control "-demo-tv-now -demo-open remote-full" ajustes "-demo-open settings" version "-demo-title series:tt0386676 -demo-open sources"
 decide "-demo-tab 1 -demo-open decide" filtro "-demo-tab 2 -demo-open filter-genre" juegos "-demo-games -demo-tab 4"
 juegos-consola "-demo-games -demo-tab 4 -demo-games-console switch" juegos-ficha "-demo-games -demo-tab 4 -demo-game lm3"
 listas "-demo-tmdb -demo-tab 1 -demo-mode lists" coleccion "-demo-tmdb -demo-tab 1 -demo-collection genre:accion"
 descargas "-demo-tab 3 -demo-downloads -demo-open download" historial "-demo-trakt -demo-open history" vistas "-demo-trakt -demo-open vistas"
 aprende "-demo-lesson tv" bienvenida "-demo-first-run" vacio "-demo-empty" sin-internet "-demo-offline" sin-tv "-demo-no-tv"
)
IN=$(xcrun simctl io $U enumerate | awk '/UUID:/{u=$2} /Default width: 2007/{print u}'); [[ $P == C* ]] && DSP=(--display=1) || DSP=(--display=$IN)
for k in ${(k)S}; do
  [[ -n $2 && ",$2," != *",$k,"* ]] && continue
  xcrun simctl launch --terminate-running-process $U mx.iracheta.orbital ${B[@]} ${=S[$k]} >/dev/null 2>&1
  sleep ${3:-7}
  xcrun simctl io $U screenshot ${DSP[@]} $OUT/$k.png >/dev/null 2>&1 || true
  sips -Z 900 -s format jpeg $OUT/$k.png --out $OUT/$k.jpg >/dev/null 2>&1 && rm $OUT/$k.png
done
ls $OUT | wc -l
