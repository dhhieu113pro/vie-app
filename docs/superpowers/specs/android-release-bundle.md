# Android release bundle

Package the standalone Android ARM64 app for Google Play. Release builds use
the developer's upload key when configured and otherwise produce an unsigned
artifact. Build the native runtime with NDK r28 and verify 16 KB ELF segment
alignment across the bundle. Keep native library extraction because the reader
passes filesystem paths to ONNX Runtime and SEA G2P.
