// El «núcleo» del arnés de la piel de DukeX: la piel le manda a la Xbox lo que aprietas con
// `xemu_ios_set_touch_controller_state` (lo busca en Frameworks/libxemu-ios-core.dylib). Aquí solo se guarda, para que el
// arnés muestre qué llegó con cada toque.
#include <stdint.h>
static int32_t estado[8];
void xemu_ios_set_touch_controller_state(int activo, uint32_t botones, int16_t lt, int16_t rt, int16_t lx, int16_t ly,
                                         int16_t rx, int16_t ry) {
  estado[0] = activo; estado[1] = (int32_t)botones; estado[2] = lt; estado[3] = rt;
  estado[4] = lx; estado[5] = ly; estado[6] = rx; estado[7] = ry;
}
const int32_t *arnes_estado(void) { return estado; }
