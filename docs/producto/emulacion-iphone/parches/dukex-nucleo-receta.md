# Receta: rearmar libxemu-ios-core.dylib (DukeX, iOS arm64)

Probada el 15 dic 2026 en la Mac (Xcode SDK iphoneos 27.2, vcpkg 2026-11-30, MoltenVK 1.4.2).
Herramientas de Homebrew: cmake, ninja, meson, pkg-config, python3.

## 1. vcpkg (en /var/tmp/vcpkg-ios)

```sh
cd /var/tmp && git clone --depth 1 https://github.com/microsoft/vcpkg.git vcpkg-ios
cd vcpkg-ios && ./bootstrap-vcpkg.sh -disableMetrics
```

Triplet propio `/var/tmp/vcpkg-ios-overlay/triplets/arm64-ios.cmake`:

```cmake
set(VCPKG_TARGET_ARCHITECTURE arm64)
set(VCPKG_CRT_LINKAGE dynamic)
set(VCPKG_LIBRARY_LINKAGE static)
set(VCPKG_CMAKE_SYSTEM_NAME iOS)
set(VCPKG_OSX_DEPLOYMENT_TARGET 16.0)
set(VCPKG_BUILD_TYPE release)
set(VCPKG_LINKER_FLAGS "-framework CoreFoundation")
if(PORT STREQUAL "libslirp")
  set(VCPKG_LIBRARY_LINKAGE dynamic)
endif()
```

Puertos sobrepuestos (copias de `ports/` con un cambio cada uno) en `/var/tmp/vcpkg-ios-overlay/ports`:

```sh
cd /var/tmp/vcpkg-ios-overlay && mkdir -p ports
cp -R /var/tmp/vcpkg-ios/ports/libepoxy /var/tmp/vcpkg-ios/ports/libpcap ports/
# libepoxy sin EGL ni X11 en iOS
sed -i '' 's/if (VCPKG_TARGET_IS_WINDOWS OR VCPKG_TARGET_IS_OSX)/if (VCPKG_TARGET_IS_WINDOWS OR VCPKG_TARGET_IS_OSX OR VCPKG_TARGET_IS_IOS)/' ports/libepoxy/portfile.cmake
sed -i '' 's/"platform": "!osx & !windows"/"platform": "!osx \& !windows \& !ios"/' ports/libepoxy/vcpkg.json
# libpcap de tipo null en iOS
sed -i '' 's/if(VCPKG_TARGET_IS_WINDOWS AND NOT VCPKG_CMAKE_CONFIGURE_OPTIONS MATCHES "Packet_ROOT")/if((VCPKG_TARGET_IS_WINDOWS AND NOT VCPKG_CMAKE_CONFIGURE_OPTIONS MATCHES "Packet_ROOT") OR VCPKG_TARGET_IS_IOS)/' ports/libpcap/portfile.cmake
```

Paquetes (unos 7 min):

```sh
cd /var/tmp/vcpkg-ios
VCPKG_MAX_CONCURRENCY=4 ./vcpkg install --triplet arm64-ios \
  --overlay-triplets=/var/tmp/vcpkg-ios-overlay/triplets \
  --overlay-ports=/var/tmp/vcpkg-ios-overlay/ports \
  glib pixman libepoxy libpcap libsamplerate zlib glslang libslirp sdl3
```

(curl, xxhash, tomlplusplus, volk, SPIRV-Reflect: meson los baja como subproyectos.)

Ojo: sdl3 tiene que venir de vcpkg. Si no, meson encuentra por cmake el SDL3 de Homebrew (macOS) y el enlace falla con «building for iOS, but linking in dylib built for macOS». El núcleo viejo también traía el SDL3 completo (renderer, cámara, háptica).

Después:

```sh
P=/var/tmp/vcpkg-ios/installed/arm64-ios
install_name_tool -id @rpath/libslirp.0.dylib $P/lib/libslirp.0.dylib && codesign -f -s - $P/lib/libslirp.0.dylib
# glslang de vcpkg no trae .pc; meson lo busca solo por pkg-config
cat > $P/lib/pkgconfig/glslang.pc <<PC
prefix=$P
libdir=\${prefix}/lib
includedir=\${prefix}/include
Name: glslang
Description: Khronos glslang (vcpkg arm64-ios, static)
Version: 16.7.0
Libs: -L\${libdir} -lglslang -lMachineIndependent -lGenericCodeGen -lOSDependent -lSPIRV -lglslang-default-resource-limits
Cflags: -I\${includedir}
PC
```

## 2. MoltenVK 1.4.2 (en /var/tmp/moltenvk-ios)

```sh
curl -L -o /tmp/MoltenVK-ios.tar https://github.com/KhronosGroup/MoltenVK/releases/download/v1.4.2/MoltenVK-ios.tar
tar -xf /tmp/MoltenVK-ios.tar -C /tmp && mv /tmp/MoltenVK/MoltenVK /var/tmp/moltenvk-ios
```

## 3. El núcleo

```sh
cd /var/tmp/orbital-motores/dukex
XEMU_IOS_VCPKG_PREFIX=/var/tmp/vcpkg-ios/installed/arm64-ios \
MOLTENVK_ROOT=/var/tmp/moltenvk-ios \
XEMU_IOS_CONFIGURE_ARGS="--disable-libusb" \
ios/scripts/build-core-ios.sh -j4
# la primera vez falla por pyyaml (gen_config.py); se instala en el venv de la compilación y se sigue:
build-ios-arm64/pyvenv/bin/python3 -m pip install pyyaml
ninja -C build-ios-arm64 -j4 qemu-system-i386 libxemu-ios-core.dylib
```

Salida: `build-ios-arm64/libxemu-ios-core.dylib`; libslirp: `$P/lib/libslirp.0.dylib`.
