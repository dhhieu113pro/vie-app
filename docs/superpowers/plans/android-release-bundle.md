# Android release bundle plan

1. Replace debug signing for release builds with local upload-key configuration.
2. Build and validate an unsigned release bundle in mobile CI.
3. Run Flutter analysis and tests, then validate the release bundle locally.
4. Document how to produce and verify the signed Google Play bundle.
