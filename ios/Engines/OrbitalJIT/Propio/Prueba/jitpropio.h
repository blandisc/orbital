#include <stddef.h>
#include <stdint.h>
/// GC-B: lo que Orbital hace de su lado para usar el modo rápido (de cero con el INTEGRATION.md de StikJIT, MPL-2.0).
/// Instala la guarda de SIGTRAP: sin depurador, un `brk` devuelve 0 en vez de cerrar la app.
void orbital_jit_guarda(void);
/// Si la app ya tiene depurador (CS_DEBUGGED).
int orbital_jit_depurada(void);
/// Pide una región de `largo` bytes (dirección 0: el depurador la reserva). Devuelve su dirección o NULL.
void *orbital_jit_preparar(void *direccion, size_t largo);
/// Se suelta del depurador. Toda región se pide antes.
void orbital_jit_soltar(void);
/// Reserva una región ejecutable abajo de 64 GB para pedirla con orbital_jit_preparar.
void *orbital_jit_reservar(size_t largo);
/// La prueba: escribe `mov w0,#42; ret` por una vista de escritura de `region` y lo corre. Devuelve lo que regresó.
int orbital_jit_prueba(void *region);
/// Si la app sigue con depurador según el kernel (P_TRACED).
int orbital_jit_rastreada(void);
