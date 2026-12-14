/** Íconos SVG estáticos (contenido de confianza; se montan con dom.svg). */
export const ICONS = {
  steam: '<svg viewBox="0 0 48 48"><circle cx="24" cy="24" r="17"/><circle cx="30" cy="19" r="5"/><circle cx="17" cy="31" r="3.5"/><path d="M19.5 29.5l6.5-6.5"/></svg>',
  switch: '<svg viewBox="0 0 48 48"><rect x="8" y="10" width="10" height="28" rx="5"/><rect x="30" y="10" width="10" height="28" rx="5"/><rect x="18" y="12" width="12" height="24"/></svg>',
  gamecube: '<svg viewBox="0 0 48 48"><path d="M24 6l15 8.5v17L24 40 9 31.5v-17z"/><path d="M24 23l15-8.5M24 23L9 14.5M24 23v17"/></svg>',
  wii: '<svg viewBox="0 0 48 48"><rect x="18" y="6" width="12" height="36" rx="6"/><circle cx="24" cy="15" r="2.5"/></svg>',
  gba: '<svg viewBox="0 0 48 48"><rect x="4" y="14" width="40" height="22" rx="10"/><rect x="15" y="18" width="18" height="14" rx="2"/></svg>',
  xbox: '<svg viewBox="0 0 48 48"><circle cx="24" cy="24" r="16"/><path d="M14 14c6 3 14 12 20 22M34 14c-6 3-14 12-20 22"/></svg>',
  ps4: '<svg viewBox="0 0 48 48"><path d="M5 30l7-14h29l2 8-7 14H7z"/><path d="M12 16l5 22"/></svg>',
  psp: '<svg viewBox="0 0 48 48"><rect x="3" y="15" width="42" height="18" rx="9"/><rect x="14" y="18" width="20" height="12" rx="1.5"/></svg>',
  media: '<svg viewBox="0 0 48 48"><path d="M24 6l18 18-18 18L6 24z"/><path d="M20 17l9 7-9 7z"/></svg>',
  apps: '<svg viewBox="0 0 48 48"><rect x="8" y="8" width="13" height="13" rx="3"/><rect x="27" y="8" width="13" height="13" rx="3"/><rect x="8" y="27" width="13" height="13" rx="3"/><rect x="27" y="27" width="13" height="13" rx="3"/></svg>',
  wifi: '<svg class="wifi" viewBox="0 0 24 20" aria-hidden="true"><path class="wifi__arc wifi__arc--3" d="M2 7a15 15 0 0 1 20 0"/><path class="wifi__arc wifi__arc--2" d="M5.5 10.5a10 10 0 0 1 13 0"/><path class="wifi__arc wifi__arc--1" d="M9 14a5 5 0 0 1 6 0"/><circle class="wifi__dot" cx="12" cy="17.5" r="1.2"/></svg>',
  // Marca: un planeta con su órbita inclinada.
  // La marca (la misma del ícono): un planeta, dos órbitas que se cruzan y un satélite.
  // La marca (la pulida del 1 nov 2026, la misma del ícono: scripts/make_icon.py): el planeta de contorno y el anillo como
  // pincelada que engorda al pasar por delante y termina en punta, con su hueco limpio en el planeta. Al arrancar, el anillo
  // se dibuja: lo descubre la máscara `mark__ring` (status-bar.css, boot.css).
  mark: '<svg class="mark" viewBox="0 0 32 32" aria-hidden="true"><defs><mask id="mark-gap" maskUnits="userSpaceOnUse" x="0" y="0" width="32" height="32"><rect width="32" height="32" fill="white"/><path transform="translate(16 16) rotate(-18.8)" d="M-14.51 0C-7.98 6.61 7.98 6.61 14.51 0C7.98 3.12 -7.98 3.12 -14.51 0Z" stroke="black" stroke-width="1.8" stroke-linejoin="round"/></mask><mask id="mark-draw" maskUnits="userSpaceOnUse" x="-16" y="-16" width="32" height="32"><path class="mark__ring" pathLength="1" d="M-14.51 0C-7.98 4.87 7.98 4.87 14.51 0" fill="none" stroke="white" stroke-width="5" stroke-linecap="round"/></mask></defs><circle class="mark__planet" cx="16" cy="16" r="7.2" fill="none" stroke="currentColor" stroke-width="2.8" mask="url(#mark-gap)"/><path transform="translate(16 16) rotate(-18.8)" d="M-14.51 0C-7.98 6.61 7.98 6.61 14.51 0C7.98 3.12 -7.98 3.12 -14.51 0Z" fill="currentColor" mask="url(#mark-draw)"/></svg>',
  // Íconos propios de los menús: cada opción con el suyo (antes se repetían el rayo, el ojo y el play).
  camera: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 8h3l1.6-2.5h5.8L16.5 8h3a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1z"/><circle cx="12" cy="13" r="3.3"/></svg>',
  memory: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="6" y="6" width="12" height="12" rx="2"/><rect x="9.5" y="9.5" width="5" height="5" rx=".8"/><path d="M9.5 3.5V6M14.5 3.5V6M9.5 18v2.5M14.5 18v2.5M3.5 9.5H6M3.5 14.5H6M18 9.5h2.5M18 14.5h2.5"/></svg>',
  energy: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="7" width="16" height="10" rx="2.2"/><path d="M21 10.5v3"/><path d="M11.6 9 9 12.6h3.4L10.6 15"/></svg>',
  display: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="4.5" width="18" height="12" rx="2"/><path d="M9 20h6M12 16.5V20"/></svg>',
  download: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4v10.5M7.5 10.5 12 15l4.5-4.5M5 19.5h14"/></svg>',
  phone: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="7" y="2.5" width="10" height="19" rx="2.5"/><path d="M11 18.5h2"/></svg>',
  phoneDownload: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="2.5" width="10" height="19" rx="2.5"/><path d="M9 18.5h2M19 8v8M16.5 13.5 19 16l2.5-2.5"/></svg>',
  phoneSend: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="7" y="2.5" width="10" height="19" rx="2.5"/><path d="M11 18.5h2"/><path d="M10.6 8.6v5.2l4.2-2.6z"/></svg>',
  account: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="8.5" r="3.8"/><path d="M4.5 20c1-3.6 4-5.5 7.5-5.5s6.5 1.9 7.5 5.5"/></svg>',
  // La campana de una serie (seguirla: sale en tus estrenos), como el bell del iPhone; tachada, la dejaste de seguir.
  bell: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 2h-14zM10 20.5a2 2 0 0 0 4 0"/></svg>',
  bellOff: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 2h-14zM10 20.5a2 2 0 0 0 4 0M4 4l16 16"/></svg>',
  // Cuántos juegan (los datos de un juego): dos personas, del mismo trazo que «account».
  players: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="9" cy="8.5" r="3.2"/><path d="M3.25 19.5c.7-3.2 2.9-5 5.75-5s5.05 1.8 5.75 5"/><circle cx="16.75" cy="9.25" r="2.5"/><path d="M15.9 14.55c2.5-.2 4.3 1.4 4.85 4.45"/></svg>',
  wrench: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M14.6 3.8a4.8 4.8 0 0 0-5.3 6.3L3.9 15.5a1.9 1.9 0 0 0 2.7 2.7l5.4-5.4a4.8 4.8 0 0 0 6.3-5.3l-2.9 2.9-2.4-.4-.4-2.4z"/></svg>',
  pulse: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M3 12h4l2.2-5 4 10 2.4-5H21"/></svg>',
  // Ajustes: un engrane (antes usaba la marca, que es el menú de Orbital).
  settings: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M10.3 3.5h3.4l.5 2.4 1.6.9 2.3-.8 1.7 2.9-1.8 1.6v1.9l1.8 1.6-1.7 2.9-2.3-.8-1.6.9-.5 2.4h-3.4l-.5-2.4-1.6-.9-2.3.8-1.7-2.9 1.8-1.6v-1.9L4.2 8.9l1.7-2.9 2.3.8 1.6-.9z"/><circle cx="12" cy="12" r="3"/></svg>',
  // Interfaz: trazo uniforme (1,75 en retícula de 24), puntas redondeadas. Clase "icon".
  bolt: '<svg class="icon icon--fill" viewBox="0 0 24 24" aria-hidden="true"><path d="M13 2.5 5 13.5h6l-1 8 8-11h-6z"/></svg>',
  play: '<svg class="icon icon--fill" viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.2v13.6a.8.8 0 0 0 1.2.7l10.6-6.8a.8.8 0 0 0 0-1.4L9.2 4.5A.8.8 0 0 0 8 5.2z"/></svg>',
  swap: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 8h14m0 0-3.5-3.5M18 8l-3.5 3.5M20 16H6m0 0 3.5-3.5M6 16l3.5 3.5"/></svg>',
  check: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="m5 12.5 4.5 4.5L19 7.5"/></svg>',
  star: '<svg class="icon icon--fill" viewBox="0 0 24 24" aria-hidden="true"><path d="m12 3.2 2.6 5.5 6 .7-4.4 4.1 1.2 5.9L12 16.4l-5.4 3 1.2-5.9-4.4-4.1 6-.7z"/></svg>',
  // ★ es calificar (tus estrellas, la calificación de un filtro); los favoritos son el corazón (como el iPhone, DS.Favorites) y
  // Premium, el diamante.
  premium: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M7.25 4.5h9.5L20.5 9 12 20 3.5 9z"/><path d="M3.5 9h17M9.75 4.5 8.5 9 12 20l3.5-11-1.25-4.5"/></svg>',
  "star-off": '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="m12 3.2 2.6 5.5 6 .7-4.4 4.1 1.2 5.9L12 16.4l-5.4 3 1.2-5.9-4.4-4.1 6-.7z"/></svg>',
  hide: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M3 3l18 18M10.6 5.1A10 10 0 0 1 12 5c5 0 8.5 4.5 9.5 7a13 13 0 0 1-2.8 3.9M6.3 6.4A13 13 0 0 0 2.5 12c1 2.5 4.5 7 9.5 7a9.8 9.8 0 0 0 4.7-1.2M9.9 9.9a3 3 0 0 0 4.2 4.2"/></svg>',
  show: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M2.5 12C3.5 9.5 7 5 12 5s8.5 4.5 9.5 7c-1 2.5-4.5 7-9.5 7s-8.5-4.5-9.5-7z"/><circle cx="12" cy="12" r="3"/></svg>',
  close: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6 6 18"/></svg>',
  // OT-5 (20 nov 2026): un ícono, una idea (tests/web/icon-meaning.test.mjs). ↻ es hacerlo otra vez (actualizar, buscar de
  // nuevo, reintentar); deshacer, volver al principio y reiniciar tienen el suyo.
  refresh: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M20 11a8 8 0 1 0-2.3 5.7M20 4.5V11h-6.5"/></svg>',
  undo: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 5.5 4.5 10 9 14.5"/><path d="M4.5 10h9.5a5.25 5.25 0 0 1 0 10.5H11"/></svg>',
  fromStart: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 5.5v13"/><path d="M18 6.3v11.4L9.75 12z"/></svg>',
  restart: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.5v6.5"/><path d="M16.8 6.3a7.5 7.5 0 1 1-9.6 0"/><path d="M16.8 2.8v3.5h3.5"/></svg>',
  sound: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4zM15.5 9a4 4 0 0 1 0 6M18.3 6.3a8 8 0 0 1 0 11.4"/></svg>',
  stop: '<svg class="icon icon--fill" viewBox="0 0 24 24" aria-hidden="true"><rect x="6" y="6" width="12" height="12" rx="2"/></svg>',
  windows: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="5" width="13" height="10" rx="1.5"/><path d="M7.5 19h12a1 1 0 0 0 1-1V9"/></svg>',
  power: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.5v8M7.2 6.3a7.5 7.5 0 1 0 9.6 0"/></svg>',
  moon: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M19.5 14.5A8 8 0 0 1 9.5 4.5a8 8 0 1 0 10 10z"/></svg>',
  sliders: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/></svg>',
  search: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="10.5" cy="10.5" r="6.5"/><path d="m15.5 15.5 4.5 4.5"/></svg>',
  back: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M14.5 5.5 8 12l6.5 6.5"/></svg>',
  chevron: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M9.5 5.5 16 12l-6.5 6.5"/></svg>',
  trailer: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="5.5" width="17" height="13" rx="2.5"/><path d="m10.2 9.4 4.6 2.6-4.6 2.6z"/></svg>',
  info: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8.5"/><path d="M12 11v5.2M12 7.9v.1"/></svg>',
  warning: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M10.3 4.6 3.4 17a2 2 0 0 0 1.7 3h13.8a2 2 0 0 0 1.7-3L13.7 4.6a2 2 0 0 0-3.4 0z"/><path d="M12 9.5v4.2M12 16.8v.1"/></svg>',
  gamepad: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M7.5 7h9a4.5 4.5 0 0 1 4.3 5.8l-1.2 4a2.3 2.3 0 0 1-3.9.8L13.8 15h-3.6l-1.9 2.6a2.3 2.3 0 0 1-3.9-.8l-1.2-4A4.5 4.5 0 0 1 7.5 7z"/><path d="M8 10v3M6.5 11.5h3M15.5 11h.1M17.5 12.5h.1"/></svg>',
  folder: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M3.5 7.5a2 2 0 0 1 2-2h4l2 2h7a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/></svg>',
  sun: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="4"/><path d="M12 2.5v2.5M12 19v2.5M2.5 12H5M19 12h2.5M5.3 5.3l1.8 1.8M16.9 16.9l1.8 1.8M5.3 18.7l1.8-1.8M16.9 7.1l1.8-1.8"/></svg>',
  captions: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M7 12.5h4M13.5 12.5H17M7 15.5h7"/></svg>',
  text: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M3.5 6h10M8.5 6v12M14.5 11h6M17.5 11v7"/></svg>',
  // B12 (ronda 3): Ajustes, un ícono por renglón: tus idiomas (el globo; antes la bocina de «Sonido»), buscar subtítulos (con su
  // lupa; antes el mismo que «Subtítulos») y el tamaño de los subtítulos (dos letras dentro; antes la «Tt» del texto).
  globe: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c2.4 2.6 3.6 5.4 3.6 8.5s-1.2 5.9-3.6 8.5c-2.4-2.6-3.6-5.4-3.6-8.5S9.6 6.1 12 3.5z"/></svg>',
  captionsSearch: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M11.5 19h-6A2.5 2.5 0 0 1 3 16.5v-9A2.5 2.5 0 0 1 5.5 5h13A2.5 2.5 0 0 1 21 7.5V11"/><path d="M7 11.5h4.5M7 14.5h3"/><circle cx="16.5" cy="16" r="2.8"/><path d="m18.6 18.1 2.1 2.1"/></svg>',
  captionsSize: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="m6.5 15.5 1.8-4.5 1.8 4.5M7 14.2h2.6M12.5 15.5l2.6-7 2.6 7M13.3 13.3h3.6"/></svg>',
  hd: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="2.5" y="5" width="19" height="14" rx="2.5"/><path d="M7 9v6M10.5 9v6M7 12h3.5M14 9v6h1.2a3 3 0 0 0 0-6Z"/></svg>',
  plus: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>',
  minus: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12h14"/></svg>',
  more: '<svg class="icon icon--fill" viewBox="0 0 24 24" aria-hidden="true"><circle cx="5.5" cy="12" r="1.9"/><circle cx="12" cy="12" r="1.9"/><circle cx="18.5" cy="12" r="1.9"/></svg>',
  cover: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="6.5" y="3" width="11" height="18" rx="2"/></svg>',
  wide: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="2.5" y="6" width="19" height="12" rx="2"/></svg>',
  assistant: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.5a8 8 0 1 1-4.3 14.75L4 19.5l1.25-3.7A8 8 0 0 1 12 3.5z"/></svg>',
  mic: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="9" y="3.5" width="6" height="11" rx="3"/><path d="M5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v2.5"/></svg>',
  exit: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M14 4.5h4.5a1.5 1.5 0 0 1 1.5 1.5v12a1.5 1.5 0 0 1-1.5 1.5H14M10 16l4-4-4-4M14 12H4"/></svg>',
  // «Para ti»: qué es (serie: una tele; película: claqueta) y cada lista. Los de las listas son un juego propio, el mismo
  // en el iPhone (scripts/list_icons.mjs los copia a su catálogo): trazo de Orbital y, como firma, la luna de la marca, un
  // punto que dice algo (dónde vas en «Seguir viendo», la punta de «En tendencia», el día de «Próximos», lo más alto del
  // Top 10). Cada lista: spark recomendadas · watching seguir viendo · library Mi lista · bookmark watchlist · heart tus
  // favoritos de Trakt (la luna, al centro del corazón) · series tus series · calendar próximos · list tus listas · addon de un complemento · trend tendencia · flame popular · chart Top 10
  // y plataformas · fresh novedades · trophy mejor calificados.
  series: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 3l3 3 3-3"/><rect x="3.5" y="6" width="17" height="12.5" rx="2"/><path d="M9 21h6"/><circle cx="16.5" cy="10" r="1.6" fill="currentColor" stroke="none"/></svg>',
  movie: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="10" width="17" height="10.2" rx="2"/><path d="M3.9 9.2 18.6 5.4a1 1 0 0 1 1.2.7l.5 1.9-16 4.1-.5-1.8a1 1 0 0 1 .1-1.1z"/><path d="m8.4 8 2.3 2.2M12.9 6.9l2.3 2.2"/></svg>',
  cloud: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 18.5h10.5a4 4 0 0 0 .6-7.95A6 6 0 0 0 6.5 9.6 4.5 4.5 0 0 0 7 18.5z"/></svg>',
  // PT5 y PT10 (Fernando, 4 nov), los del iPhone: la nube con flecha es todo lo de Real-Debrid (pedir, bajando, tus pedidos);
  // la flecha sola queda solo para «Descargar». Y un ícono por estado o acción de un pedido.
  cloudDownload: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M7.5 17.5H7a4.5 4.5 0 0 1-.5-8.98A6 6 0 0 1 18.1 9.55 4 4 0 0 1 17.5 17.5h-.5"/><path d="M12 11.5v8M9 16.5l3 3 3-3"/></svg>',
  xCircle: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8.5"/><path d="m9 9 6 6M15 9l-6 6"/></svg>',
  trash: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 6.5h15M9.5 6.5V4.8a.8.8 0 0 1 .8-.8h3.4a.8.8 0 0 1 .8.8v1.7M6.5 6.5l.9 12.1a1.5 1.5 0 0 0 1.5 1.4h6.2a1.5 1.5 0 0 0 1.5-1.4l.9-12.1M10.25 10.5v6M13.75 10.5v6"/></svg>',
  clock: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/></svg>',
  playersOff: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="9" cy="8.5" r="3.2"/><path d="M3.25 19.5c.7-3.2 2.9-5 5.75-5s5.05 1.8 5.75 5"/><circle cx="16.75" cy="9.25" r="2.5"/><path d="M15.9 14.55c2.5-.2 4.3 1.4 4.85 4.45M3.5 3.5l17 17"/></svg>',
  // Las pestañas de «Decide por mí», como el iPhone (DS.Symbol.decideTrio · decideDeck, 16 nov 2026): tres que caben
  // (rectangle.split.3x1) y una por una (rectangle.portrait.on.rectangle.portrait.angled).
  decideTrio: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="2.5" y="6" width="19" height="12" rx="2.5"/><path d="M8.83 6v12M15.17 6v12"/></svg>',
  decideDeck: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="9" y="4" width="10.5" height="16" rx="2"/><path d="M9 4.8 2.6 6.4a1.6 1.6 0 0 0-1.2 1.9l3.3 13.2a1.6 1.6 0 0 0 1.9 1.2L13 21"/></svg>',
  stack: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="m12 3.5 8.5 4.5-8.5 4.5L3.5 8z"/><path d="m3.5 12 8.5 4.5 8.5-4.5M3.5 16l8.5 4.5 8.5-4.5"/></svg>',
  checkCircle: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8.5"/><path d="m8.25 12.25 2.5 2.5 5-5.25"/></svg>',
  // «¿Qué es Real-Debrid?» (los del iPhone: creditcard.fill y key.fill).
  card: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="5.5" width="18" height="13" rx="2.5"/><path d="M3 10h18M7 15h3"/></svg>',
  key: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="8" cy="15" r="4"/><path d="M10.9 12.1 19 4M16 7l2.5 2.5M14 9l2 2"/></svg>',
  // PT12: «Tú lo pides» (la mano del iPhone, hand.tap).
  hand: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M18 11V10a2 2 0 0 0-4 0M14 10V9a2 2 0 0 0-4 0v1M10 9.5V4a2 2 0 0 0-4 0v10M18 11a2 2 0 1 1 4 0v3a8 8 0 0 1-8 8h-2c-2.8 0-4.5-.86-6-2.34l-3.6-3.6a2 2 0 0 1 2.83-2.82L7 15"/></svg>',
  spark: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M10.5 5.5c.7 4.6 2.4 6.3 7 7-4.6.7-6.3 2.4-7 7-.7-4.6-2.4-6.3-7-7 4.6-.7 6.3-2.4 7-7z"/><circle cx="18.5" cy="5.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  // Un ícono, un significado (20 nov 2026): el destello es Explorar (y sus listas) y la versión recomendada (VR-A).
  // Trakt es una cuenta enlazada (la cadena), «Decide por mí» es el dado (DS.Symbol.decide del iPhone) y un género, su
  // etiqueta. tests/web/icon-meaning.test.mjs lo cuida.
  link: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M10 14a4.25 4.25 0 0 0 6 0l3-3a4.25 4.25 0 0 0-6-6l-1.25 1.25"/><path d="M14 10a4.25 4.25 0 0 0-6 0l-3 3a4.25 4.25 0 0 0 6 6l1.25-1.25"/></svg>',
  dice: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="4" y="4" width="16" height="16" rx="3.5"/><circle cx="8.75" cy="8.75" r="1.4" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.4" fill="currentColor" stroke="none"/><circle cx="15.25" cy="15.25" r="1.4" fill="currentColor" stroke="none"/></svg>',
  tag: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M3.75 12.1V5.05a1.3 1.3 0 0 1 1.3-1.3h7.05l8.2 8.2a1.5 1.5 0 0 1 0 2.12l-6.48 6.48a1.5 1.5 0 0 1-2.12 0z"/><circle cx="8.5" cy="8.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  watching: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.75a8.25 8.25 0 1 1-8.25 8.25"/><path d="M10.4 9.1v5.8l4.7-2.9z"/><circle cx="6.17" cy="6.17" r="1.6" fill="currentColor" stroke="none"/></svg>',
  heart: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 19.5c-4.6-3-7.75-5.9-7.75-9.4a4.1 4.1 0 0 1 7.75-2.1 4.1 4.1 0 0 1 7.75 2.1c0 3.5-3.15 6.4-7.75 9.4z"/><circle cx="12" cy="12" r="1.6" fill="currentColor" stroke="none"/></svg>',
  heartFill: '<svg class="icon icon--fill" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 19.5c-4.6-3-7.75-5.9-7.75-9.4a4.1 4.1 0 0 1 7.75-2.1 4.1 4.1 0 0 1 7.75 2.1c0 3.5-3.15 6.4-7.75 9.4z"/></svg>',
  heartOff: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 19.5c-4.6-3-7.75-5.9-7.75-9.4a4.1 4.1 0 0 1 7.75-2.1 4.1 4.1 0 0 1 7.75 2.1c0 3.5-3.15 6.4-7.75 9.4z"/><path d="M4 4l16 16"/></svg>',
  // «Para hoy» (el mazo): la tachuela que la pone primero en Mi lista hoy.
  pin: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 3.5h6l-1 6 3.5 3.5h-11L10 9.5z"/><path d="M12 13v7.5"/></svg>',
  bookmark: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 3.5h10a1 1 0 0 1 1 1V20l-6-3.8L6 20V4.5a1 1 0 0 1 1-1z"/><circle cx="12" cy="9.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  // «En Mi lista» en el botón de estado de la ficha (G1-A), como bookmark.fill del iPhone.
  bookmarkFill: '<svg class="icon icon--fill" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 3.5h10a1 1 0 0 1 1 1V20l-6-3.8L6 20V4.5a1 1 0 0 1 1-1z"/></svg>',
  calendar: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="5" width="17" height="15" rx="2.5"/><path d="M3.5 10h17M8 3v4M16 3v4"/><circle cx="15.5" cy="15" r="1.6" fill="currentColor" stroke="none"/></svg>',
  menu: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 7h15M4.5 12h15M4.5 17h15"/></svg>',
  list: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M10 6.5h9.5M10 12h9.5M10 17.5h5.5M4.75 6.5h.01M4.75 12h.01M4.75 17.5h.01"/><circle cx="19.25" cy="17.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  trend: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M3.5 17.5l5.5-5.5 4 4 5.25-5.25"/><circle cx="20" cy="8.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  fresh: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="5" width="17" height="15" rx="2.5"/><path d="M3.5 10h17M8 3v4M16 3v4M12 12.75v4.5M9.75 15h4.5"/></svg>',
  flame: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 21c-3.7 0-6.5-2.5-6.5-6.1 0-3.4 2.3-5.4 3.7-7.2.4 1.9 1.4 3 2.5 3.4-.3-3.4 1.2-6.3 3.5-8.1.3 3 1.7 4.8 3 6.5 1.1 1.5 2.3 3.2 2.3 5.4 0 3.6-2.8 6.1-8.5 6.1z"/><circle cx="12" cy="16.25" r="1.6" fill="currentColor" stroke="none"/></svg>',
  library: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M8.5 3.5h9a1.5 1.5 0 0 1 1.5 1.5v11.5"/><rect x="5" y="6.5" width="11" height="14" rx="1.5"/><circle cx="10.5" cy="13.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  chart: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 20.5v-5M10.5 20.5V11M16 20.5V8.5"/><circle cx="16" cy="4.25" r="1.6" fill="currentColor" stroke="none"/></svg>',
  addon: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M5.4 7.6h3.25a2.25 2.25 0 1 1 4.5 0h3.25v3.25a2.25 2.25 0 1 1 0 4.5v3.25H5.4z"/></svg>',
  // De qué complemento viene una versión (AddonMark, como t.circle y c.circle del iPhone): Ⓣ Torrentio y Ⓒ Comet.
  addonTorrentio: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M8.5 8h7M12 8v8.5"/></svg>',
  addonComet: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M15.2 9.1a4.2 4.2 0 1 0 0 5.8"/></svg>',
  // TV en vivo: una pantalla con su antena.
  home: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 10.5 12 4l8 6.5V19a1.5 1.5 0 0 1-1.5 1.5H15v-6H9v6H5.5A1.5 1.5 0 0 1 4 19z"/></svg>',
  grid: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="4" y="4" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.6"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.6"/></svg>',
  // Categorías de TV en vivo (core/tv.js · categoryIcon): el trazo de las listas, con la luna como punto.
  catGeneral: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="2.2"/><path d="M7.4 7.4a6.5 6.5 0 0 0 0 9.2M16.6 7.4a6.5 6.5 0 0 1 0 9.2M4.6 4.6a10.4 10.4 0 0 0 0 14.8"/><circle cx="19.4" cy="4.6" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catNews: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="9" y="3.5" width="6" height="10.5" rx="3"/><path d="M5.5 11.5a6.5 6.5 0 0 0 13 0M12 18v2.5M8.5 20.5h7"/><circle cx="19.5" cy="5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catEntertainment: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 8.5V6.5a1 1 0 0 1 1-1h14a1 1 0 0 1 1 1v2a2.5 2.5 0 0 0 0 5v2a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1v-2a2.5 2.5 0 0 0 0-5zM14.5 5.5v11"/><circle cx="9.25" cy="11" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catSports: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8.25"/><path d="M12 7.5l3.4 2.5-1.3 4h-4.2l-1.3-4zM12 3.75v3.75M15.4 10l3.9-1.6M14.1 14l2.4 3.4M9.9 14l-2.4 3.4M8.6 10l-3.9-1.6"/><circle cx="19.75" cy="19.75" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catKids: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3.5l6.5 6.5-6.5 6.5-6.5-6.5zM12 16.5c0 2-1.5 3-3 4M8.5 18l1 1.3M10.6 19.8l-.3-1.6"/><circle cx="12" cy="10" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catAnimation: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8.25"/><path d="M8.5 14.25a4.5 4.5 0 0 0 7 0M9 9.5h.01M15 9.5h.01"/><circle cx="18.5" cy="5.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catMusic: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 18V6l10-2v12"/><circle cx="6.75" cy="18" r="2.25"/><circle cx="16.75" cy="16" r="2.25"/><circle cx="9" cy="9.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catCulture: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M3.5 9.5 12 4l8.5 5.5zM5.5 10v7.5M10 10v7.5M14 10v7.5M18.5 10v7.5M3.5 20.5h17"/><circle cx="12" cy="7.4" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catEducation: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M2.75 9 12 4.75 21.25 9 12 13.25zM6.5 11v4.5c1.5 1.5 3.5 2.25 5.5 2.25s4-.75 5.5-2.25V11M21.25 9v5"/><circle cx="21.25" cy="16.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catDocumentary: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8.25"/><path d="M3.75 12h16.5M12 3.75c2.3 2.4 3.4 5.1 3.4 8.25s-1.1 5.85-3.4 8.25c-2.3-2.4-3.4-5.1-3.4-8.25S9.7 6.15 12 3.75z"/><circle cx="18" cy="6" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catLegislative: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M8 10.5a4 4 0 0 1 8 0M4.5 10.5h15M6 10.5v7M10 10.5v7M14 10.5v7M18 10.5v7M3.5 20.5h17M12 3.5v3"/><circle cx="12" cy="3.5" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catReligion: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M9.5 10.5h5v10h-5zM12 3.5c1.4 1.6 2 2.8 2 3.9a2 2 0 0 1-4 0c0-1.1.6-2.3 2-3.9z"/><circle cx="12" cy="7.6" r="1.6" fill="currentColor" stroke="none"/></svg>',
  catOther: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6h.01M12 6h.01M18 6h.01M6 12h.01M12 12h.01M6 18h.01M12 18h.01"/><circle cx="18" cy="18" r="1.6" fill="currentColor" stroke="none"/></svg>',
  tv: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="7.5" width="18" height="11" rx="2.2"/><path d="M8.5 3.5 12 7l3.5-3.5M8.5 21.5h7"/></svg>',
  trophy: '<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M8 4h8v5a4 4 0 0 1-8 0z"/><path d="M8 6H5.2a3 3 0 0 0 3 4M16 6h2.8a3 3 0 0 1-3 4M12 13v4M8.5 20.5h7M10 17h4"/><circle cx="12" cy="8" r="1.6" fill="currentColor" stroke="none"/></svg>',
};

/** La marca real de su plataforma (a color, la misma en todas las pantallas): los logos de Steam y GeForce NOW, y la foto de la consola para un juego retro. null: va el ícono de líneas. */
/**
 * ¿Es una película o una serie (no un juego ni una app)? Su origen no se marca (P4, Fernando, 10 nov 2026; desde el 3 dic
 * 2026 la TV ya no usa Stremio): «Serie · T2 E3» va solo con su texto.
 */
export const isTitleItem = (item) => !!item
  && (["stremio", "cinemeta", "trakt", "tmdb", "onedrive"].includes(item.source) || ["media", "continue", "cloud"].includes(item.category));

export function platformMark(item) {
  if (!item) return null;
  const file = (name) => `img/consoles/${name}`;
  if (isTitleItem(item)) return null; // una película o serie no lleva sello de origen (P4)
  if (item.source === "geforcenow" || item.category === "geforcenow") return file("geforcenow.svg");
  if (item.category === "steam" || item.source === "steam") return file("steam.svg");
  const text = `${item.source} ${item.subtitle} ${item.system ?? ""}`.toLowerCase();
  const marks = [["switch", "switch.webp"], ["gamecube", "gc.webp"], ["wii", "wii.webp"], ["gba", "gba.webp"], ["nintendo ds", "nds.webp"], ["game boy", "gba.webp"],
    ["xbox 360", "xbox360.webp"], ["xbox360", "xbox360.webp"], ["xbox", "xbox.webp"], ["psp", "psp.webp"], ["ps4", "ps4.webp"],
    ["playstation 4", "ps4.webp"], ["ps3", "ps3.webp"], ["playstation 3", "ps3.webp"]];
  const found = marks.find(([key]) => text.includes(key)) ?? (/\bgc\b/.test(text) ? ["gc", "gc.webp"] : /\bnds\b/.test(text) ? ["nds", "nds.webp"] : null);
  return found ? file(found[1]) : null;
}

/** Ícono del sistema de un elemento de la biblioteca. */
export function systemIconName(item) {
  if (!item) return "apps";
  if (item.source === "search") return "search";
  if (["stremio", "cinemeta"].includes(item.source) || item.category === "media") return "media";
  const text = `${item.source} ${item.subtitle}`.toLowerCase();
  if (item.category === "steam" || item.source === "steam") return "steam";
  if (text.includes("switch")) return "switch";
  if (text.includes("gamecube") || /\bgc\b/.test(text)) return "gamecube";
  if (text.includes("wii")) return "wii";
  if (text.includes("gba") || text.includes("game boy")) return "gba";
  if (text.includes("xbox")) return "xbox";
  if (text.includes("psp")) return "psp";
  if (text.includes("ps4") || text.includes("playstation 4")) return "ps4";
  if (text.includes("ps3") || text.includes("playstation 3")) return "ps4"; // la misma silueta de consola PlayStation
  if (item.category === "media") return "media";
  return "apps";
}
