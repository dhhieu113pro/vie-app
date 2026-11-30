# Vie Android release review

## Play Console

- Upload the verified, upload-key-signed ARM64 app bundle to Internal testing.
  Test a fresh installation, a model download, offline playback, and an app
  update that keeps the downloaded model and the reading library.
- Publish the privacy policy at a public HTTPS URL and enter it in App content.
  Settings in the app has a bilingual copy. Confirm the listing's developer
  identity and privacy contact before publishing the website copy.
- Complete Data safety for closed, open, or production release. Vie's reader
  and document import process content on the device. Audit SDK behavior, model
  download hosts and request logs, and the opt-in catalog before making any
  no-collection declaration. Document user-initiated audio sharing separately.
- Confirm the content rating, target audience, developer verification and app
  registration in the account. If this personal account is subject to
  production-access testing, complete its closed test and apply for access.
- Under App content, declare the two foreground service uses and provide a
  demonstration video for each.

## Foreground service declarations

- **Media playback.** The user presses Play to listen to a document. Playback
  continues while using other apps or with the screen off. Deferral or
  interruption stops the listening session. The app and Android media controls
  let the user pause or stop. Show playback, backgrounding, and the notification
  Stop control in the video.
- **Data sync.** The user chooses and downloads an offline engine. The transfer
  continues in the background and can display progress after the user grants
  notifications. Deferral delays offline reading. An interruption leaves the
  download unfinished, and the user can pause and resume it. Show the setup
  download, background progress, and Pause control in the video.

## Store credits and production review

For the store listing, credit VieNeu by Phạm Nguyễn Ngọc Bảo and
contributors, Kokoro by hexgrad and ONNX Community, and Supertonic by Supertone.
See Settings, then Open source licenses and credits.

Confirm the distribution rights for the exact enhanced VieNeu Turbo export and
the bundled preset-voice artwork. The current upstream notice lists no license
declaration for the pinned enhanced export. Supertonic 3 weights carry the
Open RAIL-M license. Review its downstream terms and implement any required
user-use provisions before distributing the engine. The model credit in Vie
identifies sources and terms for review.

Android disables custom voice cloning and excludes microphone access. Before
re-enabling cloning, address Google Play's reporting and content safeguards for
AI-generated real-person voices. The absence of cloning does not settle Play's
classification of the remaining synthesis features.

- [Google Play Data safety](https://support.google.com/googleplay/android-developer/answer/10787469)
- [Foreground service declarations](https://support.google.com/googleplay/android-developer/answer/13392821)
- [AI-generated content policy](https://support.google.com/googleplay/android-developer/answer/13985936)
- [Personal account testing requirements](https://support.google.com/googleplay/android-developer/answer/14151465)
- [Public Vie third-party notices](https://github.com/dhhieu113pro/vie/blob/main/NOTICE.md)
