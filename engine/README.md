# Javított Godot motor (Android, arm64)

A hivatalos Godot 4.8-stable Android motorban van egy ismert összeomlás
(godotengine/godot#124947, #122724): a GL Compatibility 2D-rajzoló a
`glMapBufferRange` eredményét ellenőrzés nélkül írja (`memcpy`). Egyes telefonos
grafikus meghajtók itt NULL-t adnak vissza, és a játék játék közben, véletlenszerűen leáll.

- `gles3_map_null_fallback.patch` – a javítás: NULL esetén a `glBufferSubData` útra vált
  (ezt használja a Godot webes változata is). A 4.8-stable (6b1d9928d) forrásra illeszkedik.
- `libgodot_android.template_debug.arm64.so.xz` – az ezzel lefordított motorkönyvtár.
  A `scripts/build_apk.sh` ezt teszi a hivatalos sablon helyére építéskor.

Újrafordítás (kb. 1 óra 4 magon):

```
git clone --depth 1 -b 4.8-stable https://github.com/godotengine/godot.git && cd godot
git apply ../engine/gles3_map_null_fallback.patch
python3 misc/scripts/install_swappy_android.py
ANDROID_HOME=/opt/android-sdk scons platform=android target=template_debug arch=arm64 production=yes lto=none
xz -9 -T0 -c platform/android/java/lib/libs/debug/arm64-v8a/libgodot_android.so > libgodot_android.template_debug.arm64.so.xz
```

(NDK 29.0.14206865, `pip install scons zstandard`.)
