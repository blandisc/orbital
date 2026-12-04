#include "jitpropio.h"
#include <libkern/OSCacheControl.h>
#include <mach/mach.h>
#include <setjmp.h>
#include <signal.h>
#include <sys/mman.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>

extern int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);
#define ORBITAL_CS_OPS_STATUS 0
#define ORBITAL_CS_DEBUGGED 0x10000000

__attribute__((naked, noinline)) void *orbital_jit_preparar(void *direccion, size_t largo) {
    __asm__("mov x16, #1\n brk #0xf00d\n ret");
}

__attribute__((naked, noinline)) void orbital_jit_soltar(void) {
    __asm__("mov x16, #0\n brk #0xf00d\n ret");
}

static void sin_depurador(int senal, siginfo_t *info, void *contexto) {
    ucontext_t *uc = (ucontext_t *)contexto;
    uint32_t instruccion = *(uint32_t *)uc->uc_mcontext->__ss.__pc;
    if ((instruccion & 0xFFE0001F) == 0xD4200000) {   // un brk: se salta y devuelve 0
        uc->uc_mcontext->__ss.__pc += 4;
        uc->uc_mcontext->__ss.__x[0] = 0;
        return;
    }
    signal(SIGTRAP, SIG_DFL);
    raise(SIGTRAP);
}

void orbital_jit_guarda(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_sigaction = sin_depurador;
    sa.sa_flags = SA_SIGINFO;
    sigaction(SIGTRAP, &sa, NULL);
}

int orbital_jit_depurada(void) {
    uint32_t banderas = 0;
    if (csops(getpid(), ORBITAL_CS_OPS_STATUS, &banderas, sizeof banderas) != 0) return 0;
    return (banderas & ORBITAL_CS_DEBUGGED) != 0;
}

int orbital_jit_rastreada(void) {
    struct kinfo_proc info;
    size_t largo = sizeof info;
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    if (sysctl(mib, 4, &info, &largo, NULL, 0) != 0) return -1;
    return (info.kp_proc.p_flag & P_TRACED) != 0;
}

void *orbital_jit_reservar(size_t largo) {
    // Abajo de 64 GB: el depurador escribe cada dirección con 9 cifras hexadecimales (Memoria.swift).
    void *rx = mmap((void *)((uintptr_t)1 << 32), largo, PROT_READ | PROT_EXEC, MAP_PRIVATE | MAP_ANON, -1, 0);
    if (rx == MAP_FAILED || (uintptr_t)rx + largo >= ((uintptr_t)1 << 36)) return NULL;
    return rx;
}

static sigjmp_buf salto;
static void al_fallar(int senal) { siglongjmp(salto, senal); }

int orbital_jit_prueba(void *region) {
    if (!region) return -1;
    vm_address_t escritura = 0;
    vm_prot_t actual = 0, maxima = 0;
    kern_return_t kr = vm_remap(mach_task_self(), &escritura, 16384, 0, VM_FLAGS_ANYWHERE, mach_task_self(),
                                (vm_address_t)region, FALSE, &actual, &maxima, VM_INHERIT_NONE);
    if (kr != KERN_SUCCESS) return -2;
    if (vm_protect(mach_task_self(), escritura, 16384, FALSE, VM_PROT_READ | VM_PROT_WRITE) != KERN_SUCCESS) return -3;
    uint32_t codigo[2] = {0x52800540 /* mov w0, #42 */, 0xD65F03C0 /* ret */};
    memcpy((void *)escritura, codigo, sizeof codigo);
    sys_icache_invalidate(region, sizeof codigo);
    int (*funcion)(void) = (int (*)(void))region;
    struct sigaction sa, viejo_bus, viejo_segv;
    memset(&sa, 0, sizeof sa);
    sa.sa_handler = al_fallar;
    sigaction(SIGBUS, &sa, &viejo_bus);
    sigaction(SIGSEGV, &sa, &viejo_segv);
    int r;
    int senal = sigsetjmp(salto, 1);
    if (senal == 0) r = funcion(); else r = -100 - senal;   // iOS no la dejó correr: -100 menos la señal
    sigaction(SIGBUS, &viejo_bus, NULL);
    sigaction(SIGSEGV, &viejo_segv, NULL);
    vm_deallocate(mach_task_self(), escritura, 16384);
    return r;
}
