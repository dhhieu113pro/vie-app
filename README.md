<p align="center">
  <img src="assets/brand/vie-logo.png" width="112" height="112" alt="Vie logo">
</p>

# Vie app

The standalone Flutter app for Vie. It uses the
[Vie core](https://github.com/dhhieu113pro/vie) through the
`libvieffi` reader ABI. Install Flutter 3.50.1 and run
`flutter pub get --enforce-lockfile` from this repository.

The Flutter app and Vie core are public. Flutter analysis and tests can run
without the core; the standard test run skips the native replay ABI test.
Android and iOS builds need the pinned native runtime. To use a local core
checkout, set `VIE_CORE_SOURCE` to a checkout at the exact revision printed
by `bash scripts/prepare-vie.sh --revision`.

## Screenshots

| Home | Playing | Voice list |
| :---: | :---: | :---: |
| <img src="assets/launch/screenshots/01-read.png" width="220" alt="Vie home screen with reading controls"> | <img src="assets/launch/screenshots/18-player-playing.png" width="220" alt="Vie playing the welcome sample"> | <img src="assets/launch/screenshots/03-voices.png" width="220" alt="Vie voice list showing available voices"> |

## Android

For a source build, use Linux x64 with the Android SDK and NDK
28.2.13676358, Rust with the `aarch64-linux-android` target, CMake and
libclang. Set `ANDROID_NDK_HOME` to the NDK directory.

```sh
scripts/prepare-vie.sh android
flutter build apk --debug --target-platform android-arm64
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

On Termux or another Flutter host, you can stage the
matching prebuilt ARM64 runtime. Use the source build if it has expired.
To verify the artifact digest, compare the SHA-256 of its downloaded ZIP
with the digest shown for that artifact on the [core run](https://github.com/dhhieu113pro/vie/actions/runs/47470981099), before extraction.

```sh
native="$(mktemp -d)"
core_run=47470981099
test "$(gh run view "$core_run" -R dhhieu113pro/vie --json headSha --jq .headSha)" = "$(bash scripts/prepare-vie.sh --revision)" &&
gh run download "$core_run" -R dhhieu113pro/vie -n vie-aarch64-linux-android -D "$native" &&
readelf --dyn-syms --wide "$native/libvieffi.so" | grep -w vieneu_reader_replay_key_v1 &&
scripts/prepare-vie.sh android "$native" &&
flutter build apk --debug --target-platform android-arm64
```

### Google Play bundle

Build the native runtime from source with the NDK version above. Use the
prebuilt Android option above for debug builds. To sign with your
Play upload key, create the ignored file `android/key.properties`:

```properties
storeFile=/absolute/path/to/upload-keystore.jks
storePassword=your-store-password
keyAlias=your-upload-key-alias
keyPassword=your-key-password
```

```sh
scripts/prepare-vie.sh android
flutter build appbundle --release --target-platform android-arm64
bundle=build/app/outputs/bundle/release/app-release.aab
bash scripts/check-android-bundle.sh "$bundle"
jarsigner -verify "$bundle"
```

The bundle check requires `unzip` and `readelf`. Confirm that `jarsigner` reports
the bundle as verified before uploading it to Play Console. Release bundles
are unsigned when `android/key.properties` is absent, including in CI.

## iOS

On iPhone, Vie can transfer an engine’s model and voices while the screen is
locked or another app is open. Reopen Vie to see current progress and finish
verifying and installing the engine. If you force-quit Vie, iOS stops background
transfers; reopen Vie and use Resume. If the hosted archive catalog is
unavailable, the individual-file fallback still runs in the foreground only.

Use macOS with Xcode, Flutter, Rust, and CMake. An Apple Silicon Mac can
build and run the ARM64 iPhone simulator. The setup script fetches a pinned
Vie checkout and uses its build script to stage two items in
`ios/Runner/Frameworks`:

- `iphoneos/libvieffi.a` for a physical device, or
  `iphonesimulator/libvieffi.a` for the ARM64 simulator.
- `onnxruntime.xcframework`, provided by the pinned ONNX Runtime 1.24.3
  package. Xcode embeds the slice for the selected target.

### Simulator

```sh
rustup target add aarch64-apple-ios-sim
scripts/prepare-vie.sh ios-simulator
flutter build ios --simulator --debug
open -a Simulator
flutter devices
```

Run `flutter run -d '<simulator-id>'` using the simulator ID listed by Flutter.

### Device

```sh
rustup target add aarch64-apple-ios
scripts/prepare-vie.sh ios-device
flutter build ios --release --no-codesign
```

For installation on an iPhone, select a development team in Runner’s Signing &
Capabilities in Xcode, then run `flutter run -d '<device-id>'`.

### Use prebuilt iOS runtime files

The [Vie core workflow](https://github.com/dhhieu113pro/vie/actions/workflows/core.yml)
publishes the archive and XCFramework together. The run below packages
the pinned Vie runtime used by this app. If the artifact has expired, build
from source using the commands above.

```sh
native="$(mktemp -d)"
artifact=vie-ios-simulator-runtime
core_run=47470981099
test "$(gh run view "$core_run" -R dhhieu113pro/vie --json headSha --jq .headSha)" = "$(bash scripts/prepare-vie.sh --revision)" &&
gh run download "$core_run" -R dhhieu113pro/vie -n "$artifact" -D "$native" &&
tar -xzf "$native/$artifact.tar.gz" -C "$native" &&
xcrun nm -gU "$native/libvieffi.a" | grep -w _vieneu_reader_replay_key_v1 &&
scripts/prepare-vie.sh ios-simulator "$native"
```

For an iPhone build, choose `vie-ios-device-runtime` and `ios-device`.
The explicit native-directory option stages files; it does not prove what
revision produced them. Don't substitute older iOS archives for this pin.
An older Android runtime may load without supporting persistent replay.
Open Vie and install an engine through its setup screen to generate speech.
Android packages with ID `com.dhhieu113pro.vie_app` have their own app data.

## Community tab

The online catalog is hidden by default. Pass
`--dart-define=VIE_ENABLE_ONLINE_TAB=true` to `flutter run` or
`flutter build` to enable the Community tab.

## Checks

```sh
flutter analyze
flutter test
```

The Flutter sources come from `vieneu-rs` at
`8bb5181da54bcf1aa1253ad453c5ddbdec7c72dd`. The app displays the existing
Vie catalog and installs model packs at runtime.
