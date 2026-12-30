#!/bin/sh
# Package the Linux desktop build as an AppImage.
#
#   ./package-appimage.sh [output.AppImage]
#
# Needs build/waverace (run ./build.sh first, or let this build it). The game image
# itself is not included: put it next to the AppImage, in rom/ beside it, or pass it
# when running.
set -eu
cd "$(dirname "$0")"
ROOT=$(pwd)
OUT=${1:-"$ROOT/WaveRace-BlueStorm-x86_64.AppImage"}

if [ ! -x build/waverace ]; then
  ./build.sh
fi

APPIMAGE_TOOL_DIR="$ROOT/build/appimage-tools"
APPIMAGE_TOOL="$APPIMAGE_TOOL_DIR/appimagetool-x86_64.AppImage"
if [ ! -x "$APPIMAGE_TOOL" ]; then
  mkdir -p "$APPIMAGE_TOOL_DIR"
  echo "Downloading appimagetool..."
  url="https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
  if command -v curl >/dev/null 2>&1; then
    curl -L --fail --silent --show-error -o "$APPIMAGE_TOOL" "$url"
  else
    wget -q -O "$APPIMAGE_TOOL" "$url"
  fi
  chmod +x "$APPIMAGE_TOOL"
fi

APPDIR="$ROOT/build/AppDir"
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/lib" \
         "$APPDIR/usr/share/applications" \
         "$APPDIR/usr/share/icons/hicolor/256x256/apps" \
         "$APPDIR/usr/share/metainfo"

cp build/waverace "$APPDIR/usr/bin/waverace"
strip --strip-debug "$APPDIR/usr/bin/waverace" 2>/dev/null || true
cp packaging/waverace.png "$APPDIR/waverace.png"
cp packaging/waverace.png "$APPDIR/.DirIcon"
cp packaging/waverace.png "$APPDIR/usr/share/icons/hicolor/256x256/apps/waverace.png"
cp packaging/waverace.desktop "$APPDIR/waverace.desktop"
cp packaging/waverace.desktop "$APPDIR/usr/share/applications/waverace.desktop"

# Bundle the libraries that are not part of the base system: SDL2 and the C++ runtime.
# GL, X11/Wayland and audio backends stay the host's, so the app uses its own drivers.
ldd build/waverace | while read -r soname arrow path rest; do
  [ "$arrow" = "=>" ] || continue
  case "$path" in
    /*) ;;
    *) continue ;;
  esac
  case "$soname" in
    libc.so.*|libm.so.*|libpthread.so.*|libdl.so.*|librt.so.*|libresolv.so.*|\
    libutil.so.*|libnsl.so.*|libanl.so.*|libcrypt.so.*|ld-linux*) continue ;;
    libGL.so.*|libGLX.so.*|libOpenGL.so.*|libGLdispatch.so.*|libEGL.so.*|\
    libdrm.so.*|libX11.so.*|libXext.so.*|libXau.so.*|libXdmcp.so.*|libxcb.so.*|\
    libwayland-*.so.*) continue ;;
  esac
  [ -f "$path" ] || continue
  cp -L "$path" "$APPDIR/usr/lib/$soname"
done

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
set -eu
APPDIR=$(dirname "$(readlink -f "$0")")
export LD_LIBRARY_PATH="$APPDIR/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# An argument that is not an option is the disc image the user chose.
have_image=0
for arg in "$@"; do
  case "$arg" in
    -*) ;;
    *) have_image=1 ;;
  esac
done

find_image() {
  for dir in "$@"; do
    [ -d "$dir" ] || continue
    for f in "$dir"/*.iso "$dir"/*.ISO "$dir"/*.ciso "$dir"/*.CISO; do
      if [ -f "$f" ]; then
        printf '%s\n' "$f"
        return 0
      fi
    done
  done
  return 1
}

if [ "$have_image" -eq 0 ]; then
  image=""
  if [ -n "${APPIMAGE:-}" ]; then
    adir=$(dirname "$(readlink -f "$APPIMAGE")")
    image=$(find_image "$PWD" "$PWD/rom" "$adir" "$adir/rom" "$adir/.." "$adir/../rom") || image=""
  else
    image=$(find_image "$PWD" "$PWD/rom") || image=""
  fi
  if [ -n "$image" ]; then
    exec "$APPDIR/usr/bin/waverace" "$@" "$image"
  fi
fi
exec "$APPDIR/usr/bin/waverace" "$@"
EOF
chmod +x "$APPDIR/AppRun"

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
ARCH=x86_64 "$APPIMAGE_TOOL" --appimage-extract-and-run --no-appstream "$APPDIR" "$OUT"
chmod +x "$OUT"
echo "Created $OUT"
