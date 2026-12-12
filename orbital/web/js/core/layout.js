/**
 * MT-B (Fernando, 11 dic 2026): el modo de pantalla. «tv» con la tele conectada por HDMI (pósters grandes, el arte manda,
 * menos texto: la propuesta B «Protagonista»); «handheld» con la Legion Go en la mano o con el dedo (todo a la vista, como
 * siempre). En Automático lo dice la forma de la ventana de Orbital (a pantalla completa, la de la pantalla): la Legion Go es
 * 16:10 y una tele, 16:9.
 */
export const tvScreen = (width, height) => height > 0 && width / height >= 1.7;

/** El modo que toca: lo que eligió en Ajustes («tv», «handheld») o, en «auto», el de la pantalla. */
export const layoutFor = (mode, width, height) => (mode === "tv" || mode === "handheld" ? mode : tvScreen(width, height) ? "tv" : "handheld");
