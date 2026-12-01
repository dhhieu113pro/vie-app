<p align="center">
  <img src="assets/brand/vie-logo.png" width="112" height="112" alt="Vie logo">
</p>

# Vie app

The standalone Flutter app for Vie. It uses the
[public Vie core](https://github.com/dhhieu113pro/vie) through the
`libvieffi` reader ABI. Install Flutter 3.50.1 and run
`flutter pub get --enforce-lockfile` from this repository.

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

On Termux or another Flutter host, stage the ARM64 runtime built by the
pinned public Vie workflow. Use the source build if the artifact has expired.

```sh
native="$(mktemp -d)"
gh run download 46381525707 -R dhhieu113pro/vie -n vie-aarch64-linux-android -D "$native"
scripts/prepare-vie.sh android "$native"
flutter build apk --debug --target-platform android-arm64
```

### Google Play bundle

Build the native runtime from source with the NDK version above. The older
prebuilt Android artifact linked above is for debug builds. To sign with your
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

### Install from Windows with WSL and xtool

#### Set up a new Windows machine

1. Install [Apple Devices](https://apps.microsoft.com/detail/9np83lwlpz9k)
   from the Microsoft Store. Connect and unlock the iPhone, accept **Trust** if
   prompted, and confirm that the iPhone appears in Apple Devices.
2. Install [WSL 2](https://learn.microsoft.com/windows/wsl/install) with Ubuntu
   24.04 or later. From Administrator PowerShell, run `wsl --install -d Ubuntu-24.04`
   if you need Ubuntu. Restart if prompted, then open Ubuntu once to create your
   Linux user.
3. From the repository root in Ubuntu on WSL, install xtool and sign in to Apple
   Developer Services when prompted. Vie comes from a macOS build, so you can
   skip the Xcode download and Darwin SDK setup.

   ```sh
   bash scripts/setup-iphone-wsl.sh
   ```

4. From the repository root in Administrator PowerShell, set up the usbmux
   relay. This uses your default WSL distribution. Add `-Distribution <name>`
   if you use a different Ubuntu distribution.

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup-iphone-windows.ps1
   ```

5. From Ubuntu on WSL, verify Apple login and device pairing.

   ```sh
   bash scripts/check-iphone-wsl.sh
   ```

#### Download and install a build

Download the `vie-app-ios-unsigned` artifact from a successful iOS job in the
[mobile workflow](https://github.com/dhhieu113pro/vie-app/actions/workflows/mobile.yml).
If using GitHub CLI, run this from the repository root in PowerShell and replace
`RUN_ID` with the run number from the Actions URL.

```powershell
gh run download RUN_ID -n vie-app-ios-unsigned -D build/iphone
```

Install the downloaded build from Ubuntu on WSL.

```sh
bash scripts/install-iphone.sh build/iphone/vie-app-ios-unsigned.zip
```

If multiple iPhones are connected, pass the target UDID as the second argument.
xtool signs the app for the selected iPhone and installs it. Enable Developer
Mode and trust the developer profile if prompted when opening Vie.

#### Troubleshoot a Windows install

| Symptom | What to check |
| --- | --- |
| No iPhone in Apple Devices | Reconnect and unlock the phone, then accept Trust. If you previously attached it with `usbipd`, run `usbipd list` to find its bus ID and detach it with `usbipd detach --busid <id>`. |
| Relay missing or `opTimeout` | Run `powershell -ExecutionPolicy Bypass -File .\scripts\setup-iphone-windows.ps1 -Check`. If the WSL gateway changed, rerun the setup from Administrator PowerShell, then rerun the WSL check. |
| WSL check cannot reach your custom relay | Set `USBMUXD_SOCKET_ADDRESS` before running the WSL commands. They use the Windows gateway on NAT or `127.0.0.1:27015` in mirrored mode. |
| Apple authentication fails | Run `PATH="$HOME/.local/bin:$PATH" xtool auth login` in WSL. For a provisioning 403, read the Apple error to see whether the team has reached a device or App ID limit. |
| Installed but Vie will not open | Check **Settings › Privacy & Security › Developer Mode** and **Settings › General › VPN & Device Management** on the iPhone. |

### Use prebuilt iOS runtime files

The public [Vie core workflow](https://github.com/dhhieu113pro/vie/actions/workflows/core.yml)
publishes the archive and XCFramework together. The run below packages
the pinned Vie runtime used by this app. If the artifact has expired, build
from source using the commands above.

```sh
native="$(mktemp -d)"
artifact=vie-ios-simulator-runtime
gh run download 46385566778 -R dhhieu113pro/vie -n "$artifact" -D "$native"
tar -xzf "$native/$artifact.tar.gz" -C "$native"
scripts/prepare-vie.sh ios-simulator "$native"
```

For an iPhone build, choose `vie-ios-device-runtime` and `ios-device`.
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
