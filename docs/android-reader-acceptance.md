# Android reader emulator acceptance

Run **Vie Android emulator acceptance** manually in GitHub Actions once the workflow is on the default branch. Select the app branch or tag under **Run workflow**. The workflow builds that exact app revision and its pinned Vie core from source. It only uses debug APKs on fresh hosted x86_64 emulators and does not upload builds, model files, or screenshots.

- **Replay (API 35):** Install Kokoro through onboarding; turn off connectivity; import a synthetic two-chapter EPUB. Generate and play to Chapter 2. Force-stop only the test app, restart it, then reopen Chapter 1 while still offline. Assert the player advances and the original cache WAVs and metadata retain their hashes, inodes, and modification times.
- **Notification (API 29 and API 35, reported separately):** Play the same fixture offline, minimize the full player, and swipe the app from Recents. Tap the actual SystemUI media title. Assert that Chapter 2 is visible, the process and media session did not change, and playback advances without restarting. A missing SystemUI title is a failure of the smoke test, not a passing result or proof that Vie failed to reopen.

The earlier scratch test passed playback and cache reuse on API 35 and real notification reopen on API 29. API 35 notification selection remained inconclusive. The new workflow builds a different app checkout and must be run again before claiming those results for it. A headless emulator checks app and system states, not audible audio, a physical device, or a Store package.

For an isolated local rerun after building an x86_64 debug APK, start a freshly wiped emulator and run:

```sh
python3 scripts/android-reader-acceptance.py replay --apk build/app/outputs/flutter-apk/app-debug.apk
```

Substitute `notification` for the tap scenario. Python 3, ADB and Tesseract must be on PATH. The script changes emulator display/network settings, installs the app, and writes a synthetic document; **do not use it on a real or existing device**. The emulator must begin online so setup can download Kokoro.
