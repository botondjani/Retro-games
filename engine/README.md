# Javított Godot motor (Android, arm64)

`godot_android.patch` két változtatás a Godot 4.8-stable (6b1d9928d) forráson:

1. **GLES3 NULL-leképezés** (godotengine/godot#124947, #122724): a 2D-rajzoló a `glMapBufferRange`
   eredményét ellenőrzés nélkül írta; egyes telefonos meghajtók NULL-t adnak, ami véletlenszerű
   leállást okoz. NULL esetén most `glBufferSubData` útra vált.
2. **Összeomlás-napló**: natív összeomláskor (SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT) a jelet, a szál
   nevét és a hívási láncot (frame pointer lánc, könyvtár + eltolás) a `user://crash.txt` fájlba írja.
   A játék a következő indításkor a Hibajelentésben mutatja (`scripts/core/router.gd`).

Fájlok:

- `libgodot_android.template_debug.arm64.so.xz`: a lefordított motor. A `scripts/build_apk.sh`
  építéskor ezt teszi a hivatalos sablon helyére.
- `libgodot_android.template_debug.arm64.syms.xz`: függvénycímek a hibajelentés eltolásaihoz.
  Soronként: `cím méret objektum függvény`. Egy eltolás az a sor, amelyre `cím <= eltolás < cím + méret`.
  A nevet a `llvm-cxxfilt` alakítja olvashatóvá.

Újrafordítás:

```
git clone --depth 1 -b 4.8-stable https://github.com/godotengine/godot.git && cd godot
git apply ../engine/godot_android.patch
python3 misc/scripts/install_swappy_android.py
ANDROID_HOME=/opt/android-sdk scons platform=android target=template_debug arch=arm64 production=yes lto=none \
  linkflags="-Wl,-Map=godot_arm64.map"
xz -9 -c platform/android/java/lib/libs/debug/arm64-v8a/libgodot_android.so > libgodot_android.template_debug.arm64.so.xz
```

Szükséges: NDK 29.0.14206865, valamint `pip install scons zstandard`. A szimbólumtábla a `godot_arm64.map`
`.text` soraiból készül.
