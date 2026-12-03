# Reader replay

For installations from verified model and voice ZIPs, the reader uses the
same Rust `vie-shared` replay identity as Vie Voices desktop. It calls the
pure `vieneu_reader_replay_key_v1` entry point through `vieffi`; the key
does not require a reader handle or a model load. The mobile adapter keeps
its own audio files and player. Documents and audio are not synced to desktop.

An existing pack without a receipt continues to use its previous cache keys,
so upgrading the app does not clear earlier audio. A new file-by-file fallback
install uses a new cache namespace rather than reusing audio from the replaced
pack. A verified ZIP install records its archive digests after verification and
installation. A changed receipt also reloads the resident native engine on
the next synthesis. The cache treats a missing, truncated, or invalid-header WAV
as a miss.

Run the Flutter tests with `flutter test test/cit_playback_test.dart`.
To exercise the real ABI on Linux, build `cargo build --locked -p vieffi` in
the pinned Vie checkout, add its `target/debug` directory and native library
dependencies to `LD_LIBRARY_PATH`, and run
`VIE_TEST_REPLAY_FFI=1 flutter test test/shared_replay_ffi_test.dart`.
The ABI test does not run inference or download an engine.
