#!/bin/sh
# Cross-compile for Android (arm64-v8a): the flat phone/tablet app, the Quest app and the
# benchmark/EGL harnesses. Linux/macOS counterpart of build-android.ps1.
#
# Requires the Android SDK and NDK. ANDROID_HOME defaults to ~/Android/Sdk; the newest
# NDK under $ANDROID_HOME/ndk is used. Put your image in rom/ (or set GAME_ISO=/path/to.iso)
# so CMake can extract and recompile the game.
set -e
cd "$(dirname "$0")"
[ -f gcn-recomp/CMakeLists.txt ] || git submodule update --init

: "${ANDROID_HOME:=${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
NDK=${ANDROID_NDK_HOME:-$(ls -d "$ANDROID_HOME"/ndk/* 2>/dev/null | sort -V | tail -1)}
[ -n "$NDK" ] || { echo "No Android NDK found under $ANDROID_HOME/ndk; install one with sdkmanager." >&2; exit 1; }
TOOLCHAIN="$NDK/build/cmake/android.toolchain.cmake"
[ -f "$TOOLCHAIN" ] || { echo "NDK toolchain not found: $TOOLCHAIN" >&2; exit 1; }
echo "using NDK $(basename "$NDK")"

if [ -z "$GAME_ISO" ] && [ -d rom ]; then
    GAME_ISO=$(find rom -maxdepth 1 -type f \( -name '*.iso' -o -name '*.ciso' \) | head -1)
fi

# Configure on every run so changes to GAME_ISO or the image in rom/ are picked up.
if [ -n "$GAME_ISO" ]; then
    cmake -S . -B build-android -G Ninja \
        -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" \
        -DANDROID_ABI=arm64-v8a \
        -DANDROID_PLATFORM=android-29 \
        -DANDROID_STL=c++_static \
        -DGCN_BENCH_ONLY=ON \
        -DCMAKE_BUILD_TYPE=RelWithDebInfo \
        "-DGAME_ISO=$GAME_ISO"
else
    cmake -S . -B build-android -G Ninja \
        -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" \
        -DANDROID_ABI=arm64-v8a \
        -DANDROID_PLATFORM=android-29 \
        -DANDROID_STL=c++_static \
        -DGCN_BENCH_ONLY=ON \
        -DCMAKE_BUILD_TYPE=RelWithDebInfo
fi
ninja -C build-android "$@"
for f in build-android/waverace_bench build-android/waverace_egl \
         build-android/libwaverace.so build-android/libwaverace_flat.so; do
    [ -f "$f" ] && echo "built $f ($(du -h "$f" | cut -f1))"
done
