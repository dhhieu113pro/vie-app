# Named voice preview implementation

1. Build the preview text from the catalog name and a sentence chosen by voice ID.
2. Use the existing on-disk synthesis cache. Verify that a fresh synthesis client replays the cached preview.
3. Select voices by tapping the row. Keep the preview icon and add a close icon to the missing-model message.
4. Run Flutter analysis and tests, build and install the Android APK, and ship the scoped PR.
