# Flat Android app for phones and tablets

The Quest app is an immersive OpenXR app and cannot run on an ordinary phone. The flat app is a
second NativeActivity library, `libwaverace_flat.so`, built from `gcn-recomp/android/flat_main.cpp`
with its own manifest (`gcn-recomp/android/AndroidManifest.flat.xml.in`). It uses the same runtime,
renderer, audio and game code as the headset app, with an EGL window surface instead of OpenXR and
touch/gamepad input instead of controllers. Keeping it a separate library and package leaves the
Quest app (`libwaverace.so`, `AndroidManifest.xml.in`) untouched; the flat manifest appends `.flat`
to the package (`com.ethannicholas.waverace.flat`), so both APKs can be installed side by side.

## Building and packaging

On Linux/macOS, `build-android.sh` is the counterpart of `build-android.ps1`: it configures the
NDK build with `GCN_BENCH_ONLY=ON` and builds the benchmark, the EGL harness, the Quest library and
the flat library. It configures on every run so changing `GAME_ISO` or the image in `rom/` does not
leave a stale cache. `package-apk.sh` wraps `gcn-recomp/tools/package-apk.sh --app flat`;
`--vr` packages the headset app instead and `--install` installs the APK and pushes the image
with `adb`. There is no Gradle: the script runs `aapt2`, adds the `.so` with `zip`, aligns with
`zipalign` and signs with `apksigner` using a debug key created per output directory. The package
name is read from the manifest CMake generated (`build-android/AndroidManifest.flat.xml`).

The APK contains no game data. The app reads `game.iso` or `game.ciso` from its external files
directory (`/sdcard/Android/data/com.ethannicholas.waverace.flat/files/`, which needs no runtime
permission) and also accepts `Download/game.iso` there. `memcard_a.raw`, `shaders.bin` and
`inputs/` are written to the same directory, so reinstalling preserves saves and the shader cache.
`gcn_env.txt`, `gcn_input.txt`, `GCN_REPLAY` and `GCN_NO_INPUT_LOG` work there as in
[diagnostics.md](diagnostics.md), with the flat package path.

If the image is missing, the app now brings up EGL and shows a readable "NO GAME IMAGE" screen
until Back closes it; the first version checked the image before creating the surface and just
exited, which looked like a crash on a phone with no log attached.

## Rendering and controls

The renderer presents the game at 4:3 in the middle of the window, leaving pillarboxes. The
touch overlay is drawn with its own shader/VAO/VBO after the renderer presents and before
`eglSwapBuffers`; the renderer invalidates its GL state cache after each present, so the overlay
does not leak state into the next frame.

On a Pixel 4a (20:9, Android 13) the NativeActivity window is 2204x1080 and begins 136 px from
the left edge of the 2340x1080 display because of the camera cutout; the 4:3 game occupies
1440x1080 in the centre and each pillarbox is 382 px (0.354U, where `U = min(width, height)`).
The first overlay layout used positions spread across the whole right side; B, Z and L sat over
the game rather than in the right bar. The buttons are now packed into the right bar with A large,
B/X/Y around it and Z/L/R higher up, with spacing checked against the 12% touch hit slop. On a
16:9 phone the pillarbox is only 0.222U wide, so some buttons necessarily overlap the game edge;
the controls still work because the game renders underneath them. START sits at the top left,
clear of the cutout, and the joystick idles in the lower-left bar, floating to wherever a finger
first touches the left side.

Touches are tracked by pointer ID so lifting one finger does not lose another. A down and up
that both happen between two game polls used to be missed; button presses (and L/R trigger
levels) are now latched until the next presented frame. Saves, menus and mode changes that could
be tested with `adb shell input tap`/`swipe` worked, including the floating stick.

A physical gamepad is read from key and motion events: A (south) maps to GameCube A, X (west) to
B, B (east) to X and Y (north) to Y, matching the desktop mapping; right shoulder is Z, triggers
and shoulder buttons give L/R, Start and D-pad work, left/right sticks map to stick/C-stick, and
hover-only axes (Z/RZ, gas/brake) are fallbacks for pads that expose them. The mapping is
implemented; synthesized button key events (`adb shell input keyevent 108` for Start and 96 for
A) were accepted and logged as `gamepad+touch`, but axes and a real Bluetooth/USB controller have
not been checked yet.

## Lifecycle

Home or Back delivers `APP_CMD_LOST_FOCUS`/`APP_CMD_PAUSE` and then `APP_CMD_TERM_WINDOW`; the app
clears input state on focus loss and exits cleanly on window loss. Relaunching starts a new
process and reloads the memory card and shader cache. This is deliberate: the runtime has no
"pause" (pacing scale 0 means unpaced, not paused) and the game process is one launch per process.
Verified on the Pixel 4a: Home removed the process (`pidof` empty), and starting the activity
again created a new process (`window created`, shaders loaded from cache, `game started`).

## On-device measurements (Pixel 4a)

- `waverace_bench --seconds=30` reaches about 39.95 fps steady state, ~133% of the game's 30 fps,
  so the guest CPU has headroom and the flat app's frame limiter is rendering/display pacing.
- With the default `GCN_SCALE=1` the title and menus present around 55-60 fps, and gameplay holds
  the game's 30 fps pace. `GCN_SCALE=2` (the desktop default, clamped to 2 in the app) renders at
  roughly 10 fps in a race on the Adreno 618 and is not usable there; the flat app therefore
  defaults to scale 1. `GCN_SCALE` in `gcn_env.txt` remains available for testing on faster
  phones.
- The first launch compiled and cached 95 shader programs (`shaders.bin` grew to ~640 KB) and
  showed the deferred-build progress screen; later launches loaded all programs from the cache in
  about 0.2 s.
- Audio opens through AAudio at 48000 Hz stereo low-latency, and input logging creates
  `inputs/<timestamp>/` with the memory card snapshot as on the Quest.

## Manual verification recipe

```sh
./build-android.sh
./package-apk.sh --install
adb shell am start -n com.ethannicholas.waverace.flat/android.app.NativeActivity
adb logcat -s waverace:*
```

Tap START at the top-left (`adb shell input tap 244 130` on the Pixel 4a) to advance the title,
then use the right-hand buttons or a scripted route from `gcn_input.txt` to move through the
menus. Check the log for `GL OpenGL ES 3.2 ... / Adreno`, `shaders: N / N loaded`,
`audio: 48000 Hz stereo`, and `[pace] 30 fps`. Remove `gcn_input.txt` before manual touch tests
or the script will compete with them.
