#!/usr/bin/env bash
# build-virgl.sh — faithfully reproduce the startergo/kosmickrisp virglrenderer dylib from source
# (upstream 1.3.0 + the tap's 20 macOS patches), venus=false (QEMU imports only virgl_renderer_*,
# so venus/molten-vk is not needed). Lets us add tracing + a candidate fix to
# vrend_renderer_borrow_texture_for_scanout and rebuild just this one dylib.
#
# Usage: build-virgl.sh [configure|compile|all]   (default all)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/virglrenderer-1.3.0"
TAP=/opt/homebrew/Library/Taps/startergo/homebrew-virglrenderer
PATCHDIR="$HERE/nanos/patches"   # vendored in-repo; the brew tap is no longer needed
ANGLE=$(brew --prefix startergo/angle/angle)
EPOXY=$(brew --prefix startergo/libepoxy/libepoxy)
STAGE="${1:-all}"

PATCHES=(
  virglrenderer-debug-init-logging.patch
  virglrenderer-default-debug-log.patch
  virglrenderer-macos-unified.patch
  virglrenderer-venus-metal-func-ptrs.patch
  virglrenderer-gallium-endian.patch
  virglrenderer-macos-a8-swizzle.patch
  virglrenderer-corefoundation-link.patch
  virglrenderer-a8-shader-swizzle.patch
  virglrenderer-a8-shader-swizzle-texture.patch
  virglrenderer-a8-unpack-alignment.patch
  virglrenderer-bgra-upload-swizzle-core.patch
  virglrenderer-msaa-assertion-fix.patch
  virglrenderer-ignore-surface0-clear.patch
  virglrenderer-venus-errno-debug.patch
  virglrenderer-macos-profile-forcing.patch
  virglrenderer-macos-egl-profile.patch
  virglrenderer-texture-swizzle-core.patch
  virglrenderer-bgra-unified.patch
  virglrenderer-core-profile-frag-datalocation.patch
  virglrenderer-macos-core-profile-fixes.patch
)

fetch_and_patch() {
  cd "$HERE"
  if [ ! -d "$SRC" ]; then
    echo "== downloading upstream virglrenderer 1.3.0 =="
    curl -L "https://gitlab.freedesktop.org/virgl/virglrenderer/-/archive/1.3.0/virglrenderer-1.3.0.tar.gz?ref_type=tags" -o virglrenderer.tar.gz
    tar -xzf virglrenderer.tar.gz
    echo "== applying ${#PATCHES[@]} tap patches (formula order) =="
    cd "$SRC"
    for p in "${PATCHES[@]}"; do
      echo "-- $p"
      patch -p1 --batch -i "$PATCHDIR/$p" >/tmp/virgl-patch-$p.log 2>&1 || {
        echo "PATCH FAILED: $p (see /tmp/virgl-patch-$p.log)"; tail -20 /tmp/virgl-patch-$p.log; exit 1; }
    done
    echo "== all patches applied =="
  else
    echo "== source tree exists ($SRC) — skipping fetch/patch =="
  fi
}

configure() {
  cd "$SRC"
  rm -rf build
  echo "== meson setup (venus=false) =="
  meson setup build \
    --prefix="$HERE/install" --libdir=lib --buildtype=debug --wrap-mode=nofallback \
    -Dc_args="-I$ANGLE/include" -Dcpp_args="-I$ANGLE/include" \
    --pkg-config-path="$ANGLE/lib/pkgconfig:$EPOXY/lib/pkgconfig" \
    -Ddrm-renderers=[] -Dvenus=false -Dtests=false -Dvideo=false -Dtracing=none
}

compile() {
  cd "$SRC"
  echo "== meson compile =="
  meson compile -C build --verbose
  echo "== built dylib =="
  ls -la "$SRC"/build/src/*.dylib 2>/dev/null || find "$SRC/build" -name '*.dylib'
}

fetch_and_patch
case "$STAGE" in
  configure) configure ;;
  compile)   compile ;;
  all)       configure; compile ;;
esac
