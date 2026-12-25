import 'dart:ui';

import 'package:vie_app/app_brand.dart';
import 'package:vie_app/services/playback.dart';

/// UI copy for the app. Document content (Vietnamese sample text) is not here.
class AppStrings {
  AppStrings(Locale locale) : _vi = locale.languageCode == 'vi';

  final bool _vi;
  String _t(String key) => (_vi ? _viStrings : _enStrings)[key] ?? key;

  String get tabLibrary => _t('tabLibrary');
  String get tabComics => _t('tabComics');
  String get comicsFailed => _t('comicsFailed');
  String get comicsEmpty => _t('comicsEmpty');
  String get comicSiteChanged => _t('comicSiteChanged');
  String get comicRead => _t('comicRead');
  String get comicContinue => _t('comicContinue');
  String get comicLastRead => _t('comicLastRead');
  String get comicListen => _t('comicListen');
  String get comicNext => _t('comicNext');
  String get comicEnd => _t('comicEnd');
  String comicChapters(int count) {
    if (_vi) return '$count chương';
    return count == 1 ? '1 chapter' : '$count chapters';
  }

  String comicPage(int page, int count) =>
      _vi ? 'Trang $page trên $count' : 'Page $page of $count';
  String get tabSearch => _t('tabSearch');
  String get onlineLoadFailed => _t('onlineLoadFailed');
  String get onlineRetry => _t('onlineRetry');
  String get onlineEmpty => _t('onlineEmpty');
  String get onlineSections => _t('onlineSections');
  String get onlineDownload => _t('onlineDownload');
  String get onlineDownloaded => _t('onlineDownloaded');
  String get onlineNext => _t('onlineNext');
  String get onlineNoAudio => _t('onlineNoAudio');
  String get onlineDownloadFailed => _t('onlineDownloadFailed');
  String get onlineGrid => _t('onlineGrid');
  String get onlineList => _t('onlineList');
  String get addDocument => _t('addDocument');
  String get add => _t('add');
  String get closePlayer => _t('closePlayer');
  String get previousSentence => _t('previousSentence');
  String get nextSentence => _t('nextSentence');
  String get readingDisplay => _t('readingDisplay');
  String get pageColor => _t('pageColor');
  String get pageWhite => _t('pageWhite');
  String get pagePaper => _t('pagePaper');
  String get pageDark => _t('pageDark');
  String get textSize => _t('textSize');
  String get sleepTimer => _t('sleepTimer');
  String get sleepOff => _t('sleepOff');
  String sleepMinutes(int minutes) =>
      _t('sleepMinutes').replaceAll('{n}', '$minutes');
  String get sleepChapterEnd => _t('sleepChapterEnd');
  String get sleepPageEnd => _t('sleepPageEnd');
  String get moreActions => _t('moreActions');
  String get newDocument => _t('newDocument');
  String get documentChapters => _vi ? 'Chương' : 'Chapters';
  String get documentPages => _vi ? 'Trang' : 'Pages';
  String get previousDocumentPage => _vi ? 'Trang trước' : 'Previous page';
  String get previousDocumentChapter => _vi ? 'Chương trước' : 'Previous chapter';
  String get documentJumpToPage => _vi ? 'Số trang' : 'Page number';
  String get documentGoToPage => _vi ? 'Đến trang' : 'Go to page';
  String get documentPageUnavailable =>
      _vi ? 'Nhập số trang có văn bản.' : 'Enter a page with readable text.';
  String get nextDocumentPage => _vi ? 'Trang tiếp theo' : 'Next page';
  String get nextDocumentChapter => _vi ? 'Chương tiếp theo' : 'Next chapter';
  String get fullDocument => _vi ? 'Toàn bộ tài liệu' : 'Full document';
  String documentPartNumber(int number, {required bool isPdf}) {
    final label = isPdf ? (_vi ? 'Trang' : 'Page') : (_vi ? 'Chương' : 'Chapter');
    return '$label $number';
  }

  String numberedDocumentTitle(int number) =>
      '${_t('numberedDocument')} $number';

  static final _numberedDocument = RegExp(
    '^(${_enStrings['numberedDocument']}|${_viStrings['numberedDocument']}) ([1-9][0-9]*)\$',
    caseSensitive: false,
  );

  static int? documentNumber(String title) =>
      int.tryParse(_numberedDocument.firstMatch(title)?.group(2) ?? '');
  String get editDocument => _t('editDocument');
  String get playDocument => _t('playDocument');
  String get pauseDocument => _t('pauseDocument');
  String get tabSettings => _t('tabSettings');
  String get searchHint => _t('searchHint');
  String get settingsTitle => _t('settingsTitle');
  String get themeLight => _t('themeLight');
  String get themeDark => _t('themeDark');
  String get themeAuto => _t('themeAuto');
  String get languageVi => _t('languageVi');
  String get languageEn => _t('languageEn');
  String get libraryTitle => _t('libraryTitle');
  String get readerTitle => _t('readerTitle');
  String get nowPlaying => _t('nowPlaying');
  String get playbackBufferingShort => _t('playbackBufferingShort');
  String bufferingProgress(int ready, int target) =>
      _t('bufferingAudio')
          .replaceAll('{ready}', '$ready')
          .replaceAll('{target}', '$target');
  String get stopPlayback => _t('stopPlayback');
  String get playbackPaused => _t('playbackPaused');
  String get playbackFinished => _t('playbackFinished');
  String get noPlaybackAudio => _t('noPlaybackAudio');
  String get noReadingTitle => _t('noReadingTitle');
  String get preparingAudio => _t('preparingAudio');
  String get playbackBuffer => _t('playbackBuffer');
  String get playbackBufferSubtitle => _t('playbackBufferSubtitle');
  String get sectionPending => _t('sectionPending');
  String get sectionGenerating => _t('sectionGenerating');
  String get sectionGenerated => _t('sectionGenerated');
  String get sectionFailed => _t('sectionFailed');
  String get replayAudio => _t('replayAudio');
  String get recentSearches => _t('recentSearches');
  String get appearanceLanguage => _t('appearanceLanguage');
  String get voicesSpeech => _t('voicesSpeech');
  String get voiceStudio => _t('voiceStudio');
  String get reading => _t('reading');
  String get audioExport => _t('audioExport');
  String get syncBackup => _t('syncBackup');
  String get privacy => _t('privacy');
  String get privacyPolicy => _t('privacyPolicy');
  List<(String, String)> get privacySections => [
    for (final section in ['Offline', 'Local', 'Network', 'Sharing', 'Deletion', 'Contact'])
      (_t('privacy${section}Title'), _t('privacy$section')),
  ];
  String get privacyEngineDownloads => _t('privacyEngineDownloads');
  String get privacyEngineCatalog => _t('privacyEngineCatalog');
  String get privacyLinkFailed => _t('privacyLinkFailed');
  String get openSourceCredits => _t('openSourceCredits');
  String get engineCredits => _t('engineCredits');
  String get thirdPartyNotices => _t('thirdPartyNotices');
  String get softwareLicenses => _t('softwareLicenses');
  String get noticeOpenFailed => _t('noticeOpenFailed');
  String get filterAll => _t('filterAll');
  String get filterReading => _t('filterReading');
  String get filterFavorites => _t('filterFavorites');
  String get addFavorite => _vi ? 'Thêm vào yêu thích' : 'Add to favorites';
  String get removeFavorite => _vi ? 'Bỏ yêu thích' : 'Remove from favorites';
  String get filterCompleted => _t('filterCompleted');
  String get filterOffline => _t('filterOffline');
  String get quickPaste => _t('quickPaste');
  String get quickScan => _t('quickScan');
  String get quickImport => _t('quickImport');
  String get categoryAll => _t('categoryAll');
  String get categoryAudiobooks => _t('categoryAudiobooks');
  String get categorySaved => _t('categorySaved');
  String get categoryVoices => _t('categoryVoices');
  String get categoryNews => _t('categoryNews');
  String get clearAll => _t('clearAll');
  String get done => _t('done');
  String get exportAudio => _t('exportAudio');
  String get exportFullAudio => _t('exportFullAudio');
  String get exportParagraphs => _t('exportParagraphs');
  String get exportFiles => _t('exportFiles');
  String get exportLibrary => _t('exportLibrary');
  String get exportComplete => _t('exportComplete');
  String get exportFailed => _t('exportFailed');
  String get share => _t('share');
  String get characters => _t('characters');
  String get speed => _t('speed');
  String get paragraphPause => _t('paragraphPause');
  String get settingsParagraphPause => _t('settingsParagraphPause');
  String get voiceHint => _t('voiceHint');
  String get librarySearchHint => _t('librarySearchHint');
  String get librarySearchLabel => _t('librarySearchLabel');
  String get libraryNoFavorites => _t('libraryNoFavorites');
  String get libraryClearFilters => _t('libraryClearFilters');

  String documentUpdatedAt(DateTime date, {DateTime? now}) {
    if (date.millisecondsSinceEpoch <= 0) return _t('documentUpdateUnknown');
    final age = (now ?? DateTime.now()).difference(date);
    if (age.inMinutes < 1) return _t('documentUpdatedJustNow');
    final (count, enUnit, viUnit) = switch (age.inDays) {
      >= 365 => (age.inDays ~/ 365, 'year', 'năm'),
      >= 30 => (age.inDays ~/ 30, 'month', 'tháng'),
      >= 1 => (age.inDays, 'day', 'ngày'),
      _ when age.inHours >= 1 => (age.inHours, 'hour', 'giờ'),
      _ => (age.inMinutes, 'minute', 'phút'),
    };
    final suffix = count == 1 ? '' : 's';
    return _vi ? '$count $viUnit trước' : '$count $enUnit$suffix ago';
  }

  String get documentCategory => _t('documentCategory');
  String get generalCategory => _t('generalCategory');
  String get libraryAllCategories => _t('libraryAllCategories');
  String get libraryFilterByCategory => _t('libraryFilterByCategory');
  String get libraryClearSearch => _t('libraryClearSearch');
  String get newCategory => _t('newCategory');
  String get libraryList => _t('libraryList');
  String get libraryGrid => _t('libraryGrid');
  String get audioQueued => _t('audioQueued');
  String get audioGenerating => _t('audioGenerating');
  String get audioReady => _t('audioReady');
  String get audioPartiallyGenerated => _t('audioPartiallyGenerated');
  String documentAudioProgress(int finished, int total) => finished == total
      ? _t('audioFullyGenerated')
      : _t('audioSectionsFinished').replaceAll('{count}', '$finished/$total');
  String get audioNotGenerated => _t('audioNotGenerated');
  String get noMatchingDocuments => _t('noMatchingDocuments');
  String get librarySelect => _t('librarySelect');
  String get libraryNoText => _t('libraryNoText');
  String get libraryImportError => _t('libraryImportError');
  String get libraryEmpty => _t('libraryEmpty');
  String deleteDocumentTitle(String title) =>
      _t('deleteDocumentTitle').replaceAll('{title}', title);
  String get libraryDelete => _t('libraryDelete');
  String get libraryOpen => _t('libraryOpen');
  String get libraryChars => _t('libraryChars');
  String get searchSubtitle => _t('searchSubtitle');
  String get searchFieldHint => _t('searchFieldHint');
  String get readerLanguageChip => _t('readerLanguageChip');
  String engineWithLanguage(ReaderEngine engine) {
    final language = switch (engine) {
      ReaderEngine.vieneu || ReaderEngine.nano => languageVi,
      ReaderEngine.kokoro => languageEn,
      ReaderEngine.supertonic => '$languageEn / $languageVi',
    };
    return '$language · ${engine.label}';
  }

  String engineUsage(ReaderEngine engine) => switch (engine) {
    ReaderEngine.vieneu || ReaderEngine.nano =>
      _vi ? 'Phù hợp cho tiếng Việt' : 'Recommended for Vietnamese',
    ReaderEngine.kokoro =>
      _vi ? 'Phù hợp cho tiếng Anh' : 'Recommended for English',
    ReaderEngine.supertonic =>
      _vi ? 'Tốt nhất cho tiếng Anh, có hỗ trợ tiếng Việt' :
        'Best for English. Also reads Vietnamese.',
  };

  String get readerEnginePicker => _t('readerEnginePicker');
  String get switchingEngine => _t('switchingEngine');
  String get activeEngine => _t('activeEngine');
  String get engineSwitchFailed => _t('engineSwitchFailed');
  String get engineMissing => _t('engineMissing');
  String get engineOffline => _t('engineOffline');
  String get startEngine => _t('startEngine');
  String get welcomeTitle => _t('welcomeTitle');
  String get welcomeContinue => _t('welcomeContinue');
  String get welcomeNext => _t('welcomeNext');
  String get welcomeBack => _t('welcomeBack');
  String get welcomeStartDownload => _t('welcomeStartDownload');
  String get welcomeOfflineTitle => _t('welcomeOfflineTitle');
  String get welcomeOfflineBody => _t('welcomeOfflineBody');
  String get welcomeVoiceTitle => _t('welcomeVoiceTitle');
  String get welcomeVoiceBody => _t('welcomeVoiceBody');
  String get welcomePresetVoicesTitle => _t('welcomePresetVoicesTitle');
  String get welcomePresetVoicesBody => _t('welcomePresetVoicesBody');
  String get welcomeLibraryTitle => _t('welcomeLibraryTitle');
  String get welcomeLibraryBody => _t('welcomeLibraryBody');
  String get welcomePlayerTitle => _t('welcomePlayerTitle');
  String get welcomePlayerBody => _t('welcomePlayerBody');
  String get chooseDownloadEngine => _t('chooseDownloadEngine');
  String get cancelDownload => _t('cancelDownload');
  String get downloadConnecting => _t('downloadConnecting');
  String get downloadInProgress => _t('downloadInProgress');
  String get downloadVoices => _t('downloadVoices');
  String get downloadResuming => _t('downloadResuming');
  String get downloadVerifying => _t('downloadVerifying');
  String get downloadAwaitingInstall => _t('downloadAwaitingInstall');
  String get downloadExtracting => _t('downloadExtracting');
  String get downloadReady => _t('downloadReady');
  String get downloadInterrupted => _t('downloadInterrupted');
  String get downloadResume => _t('downloadResume');
  String get downloadBackground => _t('downloadBackground');
  String get downloadPause => _t('downloadPause');
  String get downloadDetails => _t('downloadDetails');
  String get downloadStorageSize => _t('downloadStorageSize');
  String get downloadModel => _t('downloadModel');
  String get readerBreakLabel => _t('readerBreakLabel');
  String get readerExamples => _t('readerExamples');
  String get readerHint => _t('readerHint');
  String get documentTitle => _t('documentTitle');
  String get documentText => _t('documentText');
  String get clearDocument => _t('clearDocument');
  String get pasteDocument => _t('pasteDocument');
  String get copyDocument => _t('copyDocument');
  String get untitledDocument => _t('untitledDocument');
  String get continueListening => _t('continueListening');
  String get importFile => _t('importFile');
  String get importFileHint => _t('importFileHint');
  String get pasteTextHint => _t('pasteTextHint');
  String get writeText => _t('writeText');
  String get writeTextHint => _t('writeTextHint');
  String get nothingToPaste => _t('nothingToPaste');
  String get moreVoices => _t('moreVoices');
  String get pasteText => _t('pasteText');
  String get saveAndPlay => _t('saveAndPlay');
  String get discardChanges => _t('discardChanges');
  String get discard => _t('discard');
  String get keepEditing => _t('keepEditing');
  String get saveDocument => _t('saveDocument');
  String get cancelEdit => _t('cancelEdit');
  String get documentSaveFailed => _t('documentSaveFailed');
  String get quickPasteTitle => _t('quickPasteTitle');
  String get quickPasteSubtitle => _t('quickPasteSubtitle');
  String get quickScanTitle => _t('quickScanTitle');
  String get quickScanSubtitle => _t('quickScanSubtitle');
  String get quickImportTitle => _t('quickImportTitle');
  String get voiceStudioSubtitle => _t('voiceStudioSubtitle');
  String get voiceVi => _t('voiceVi');
  String get voiceViDesc => _t('voiceViDesc');
  String get voiceEn => _t('voiceEn');
  String get voiceEnDesc => _t('voiceEnDesc');
  String get myVoices => _t('myVoices');
  String get myVoicesSubtitle => _t('myVoicesSubtitle');
  String get createVoiceTitle => _t('createVoiceTitle');
  String get cloneVoiceName => _t('cloneVoiceName');
  String get cloneVoiceNameRequired => _t('cloneVoiceNameRequired');
  String get cloneVoiceConsent => _t('cloneVoiceConsent');
  String get cloneVoiceConsentRequired => _t('cloneVoiceConsentRequired');
  String get cloneVoiceSample => _t('cloneVoiceSample');
  String get cloneRecordSample => _t('cloneRecordSample');
  String get cloneRecordHint => _t('cloneRecordHint');
  String get cloneChooseWav => _t('cloneChooseWav');
  String get cloneWavLimit => _t('cloneWavLimit');
  String get cloneProcessing => _t('cloneProcessing');
  String get cloneCreateFailed => _t('cloneCreateFailed');
  String get recordVoiceTitle => _t('recordVoiceTitle');
  String get recordChangePrompt => _t('recordChangePrompt');
  String get recordReady => _t('recordReady');
  String get recordOpeningMic => _t('recordOpeningMic');
  String get recordStart => _t('recordStart');
  String get recordStop => _t('recordStop');
  String get recordAgain => _t('recordAgain');
  String get recordListen => _t('recordListen');
  String get recordUseSample => _t('recordUseSample');
  String get recordMicDenied => _t('recordMicDenied');
  String get recordOpenSettings => _t('recordOpenSettings');
  String get recordMicFailed => _t('recordMicFailed');
  String get recordSaveFailed => _t('recordSaveFailed');
  String get recordPlaybackFailed => _t('recordPlaybackFailed');
  String get recordSampleReady => _t('recordSampleReady');
  String recordProgress(int elapsed, int limit) => _vi
      ? 'Đang thu · $elapsed / $limit giây'
      : 'Recording · $elapsed / $limit s';
  String get voiceAndReader => _t('voiceAndReader');
  String get voicePicker => _t('voicePicker');
  String get tabVoices => _t('tabVoices');
  String get voiceBrowseTab => _t('voiceBrowseTab');
  String get voiceSearchTab => _t('voiceSearchTab');
  String get voiceFiltersTab => _t('voiceFiltersTab');
  String get voicePreview => _t('voicePreview');
  String get voiceStopPreview => _t('voiceStopPreview');
  String get voiceLoadingPreview => _t('voiceLoadingPreview');
  String get voicePreviewFailed => _t('voicePreviewFailed');
  String get voiceFilterAll => _t('voiceFilterAll');
  String get voiceFilterFemale => _t('voiceFilterFemale');
  String get voiceFilterMale => _t('voiceFilterMale');
  String get searchVoices => _t('searchVoices');
  String get clearVoiceSearch => _t('clearVoiceSearch');
  String get voiceLoadFailed => _t('voiceLoadFailed');
  String get voiceRetry => _t('voiceRetry');
  String get noVoices => _t('noVoices');
  String get noMatchingVoices => _t('noMatchingVoices');
  String get selectedVoice => _t('selectedVoice');
  String installedVoices(int count) {
    if (_vi) return '$count giọng đã cài đặt';
    return count == 1 ? '1 installed voice' : '$count installed voices';
  }

  String get generalSettings => _t('generalSettings');
  String get languageGroup => _t('languageGroup');
  String get appearanceGroup => _t('appearanceGroup');
  String get engineList => _t('engineList');
  String get engineListFailed => _t('engineListFailed');
  String get engineInstalled => _t('engineInstalled');
  String get engineNotInstalled => _t('engineNotInstalled');
  String get engineUnavailable => _t('engineUnavailable');
  String get storageTitle => _t('storageTitle');
  String get engineStorage => _t('engineStorage');
  String get deleteEngine => _t('deleteEngine');
  String deleteEngineTitle(String name) => _t('deleteEngineTitle').replaceAll('{engine}', name);
  String get deleteEngineConfirm => _t('deleteEngineConfirm');
  String get deleteEngineFailed => _t('deleteEngineFailed');
  String get deleteEngineDownloading => _t('deleteEngineDownloading');
  String get generatedAudioStorage => _t('generatedAudioStorage');
  String get clearGeneratedAudio => _t('clearGeneratedAudio');
  String get clearGeneratedAudioConfirm => _t('clearGeneratedAudioConfirm');
  String get clearGeneratedAudioFailed => _t('clearGeneratedAudioFailed');
  String get storageReadFailed => _t('storageReadFailed');
  String get refreshStorage => _t('refreshStorage');
  String get settingsOpenFailed => _t('settingsOpenFailed');
  String get notificationSettings => _t('notificationSettings');
  String get permissionsTitle => _t('permissionsTitle');
  String get notificationChecking => _t('notificationChecking');
  String get notificationAllowed => _t('notificationAllowed');
  String get notificationNotAllowed => _t('notificationNotAllowed');
  String get notificationBlocked => _t('notificationBlocked');
  String get notificationUnavailable => _t('notificationUnavailable');
  String get notificationAllow => _t('notificationAllow');
  String get openNotificationSettings => _t('openNotificationSettings');
  String get storagePermissionDescription => _t('storagePermissionDescription');
  String get setupTitle => _t('setupTitle');
  String get setupSubtitle => _t('setupSubtitle');
}

const Map<String, String> _enStrings = {
  'engineOffline': '$appName engine is offline',
  'startEngine': 'Start',
  'tabLibrary': 'Bookshelf',
  'tabComics': 'Comics',
  'comicsFailed': 'Could not load the comics. Check your internet connection and try again.',
  'comicsEmpty': 'No comics yet',
  'comicSiteChanged': 'This website has changed, so Vie cannot read it right now. Please try again later.',
  'comicRead': 'Read',
  'comicContinue': 'Continue reading',
  'comicLastRead': 'Last read',
  'comicListen': 'Listen',
  'comicNext': 'Next chapter',
  'comicEnd': 'You have reached the last chapter',
  'tabSearch': 'Community',
  'onlineLoadFailed': 'Failed to load online documents',
  'onlineRetry': 'Retry',
  'onlineEmpty': 'No online documents yet',
  'onlineSections': 'sections',
  'onlineDownload': 'Download',
  'onlineDownloaded': 'Downloaded',
  'onlineNext': 'Next',
  'onlineNoAudio': 'No audio for this document',
  'onlineDownloadFailed': 'Could not download this document',
  'onlineGrid': 'Grid view',
  'onlineList': 'List view',
  'addDocument': 'Add document',
  'add': 'Add',
  'closePlayer': 'Back',
  'previousSentence': 'Previous sentence',
  'nextSentence': 'Next sentence',
  'readingDisplay': 'Page and text',
  'pageColor': 'Page colour',
  'pageWhite': 'White',
  'pagePaper': 'Paper',
  'pageDark': 'Dark',
  'textSize': 'Text size',
  'sleepTimer': 'Sleep timer',
  'sleepOff': 'Off',
  'sleepMinutes': '{n} min',
  'sleepChapterEnd': 'End of chapter',
  'sleepPageEnd': 'End of page',
  'moreActions': 'More',
  'newDocument': 'New document',
  'numberedDocument': 'Document',
  'editDocument': 'Edit document',
  'playDocument': 'Play',
  'pauseDocument': 'Pause',
  'tabSettings': 'Settings',
  'searchHint': 'Search texts, documents and AI voices',
  'settingsTitle': 'Settings',
  'themeLight': 'Light',
  'themeDark': 'Dark',
  'themeAuto': 'Auto',
  'languageVi': 'Tiếng Việt',
  'languageEn': 'English',
  'libraryTitle': 'Bookshelf',
  'readerTitle': 'Text reader',
  'nowPlaying': 'Now playing',
  'playbackBufferingShort': 'Waiting for audio…',
  'stopPlayback': 'Stop playback',
  'playbackPaused': 'Paused',
  'playbackFinished': 'Finished',
  'noPlaybackAudio': 'No audio yet',
  'noReadingTitle': 'No reading selected',
  'preparingAudio': 'Preparing audio…',
  'bufferingAudio': 'Waiting for audio… {ready}/{target} sections ready',
  'playbackBuffer': 'Playback buffer',
  'playbackBufferSubtitle': 'Sections to prepare before playing',
  'sectionPending': 'Pending',
  'sectionGenerating': 'Generating',
  'sectionGenerated': 'Generated',
  'sectionFailed': 'Generation failed',
  'replayAudio': 'Replay audio',
  'recentSearches': 'Recent searches',
  'appearanceLanguage': 'Appearance & language',
  'voicesSpeech': 'Voices & speech',
  'voiceStudio': 'Voice studio',
  'reading': 'Reading',
  'audioExport': 'Audio & export',
  'syncBackup': 'Sync, backup & storage',
  'privacy': 'Privacy',
  'privacyPolicy': 'Privacy policy',
  'privacyOfflineTitle': 'Offline reading',
  'privacyOffline':
      'This policy covers the standard $appTitle app. After you install a reading engine, Vie can turn typed, pasted, and imported text into speech and play it without an internet connection. Document text and the audio generated from it stay on your device during synthesis. You can read and listen without creating an account.',
  'privacyLocalTitle': 'Information kept on your device',
  'privacyLocal':
      'Vie stores your library, reading progress, preferences, selected voices, installed models, and generated audio in app storage. When you import a file or paste text, Vie reads the file or text you choose. On platforms where custom voice creation is available, the samples you choose and the resulting voice profile are processed locally.',
  'privacyNetworkTitle': 'Engine downloads and asset sources',
  'privacyNetwork':
      'Downloading or resuming an engine requires internet access. Vie uses HTTPS to fetch the engine and voice files from the Vie catalog at termux.io.vn and its GitHub download links. Vie can also fetch pinned model files from Hugging Face or GitHub. These services and their delivery providers receive your IP address and ordinary request details such as the file requested and the time of the request. Their own privacy policies govern their handling of those details. Your documents, voice samples, and generated audio stay on your device during these downloads. Vie checks ZIP archives against the SHA-256 checksums listed in the catalog before installing them. Use the in-app installer to get the files for your version of Vie.',
  'privacySharingTitle': 'Sharing, exports, and backups',
  'privacySharing':
      'If you export audio or use the system share sheet, Vie sends a copy to the location or app you choose. That destination may keep or upload the copy according to its own settings and policies. Your operating system may also back up or transfer eligible app data according to your device settings.',
  'privacyDeletionTitle': 'Retention and deletion',
  'privacyDeletion':
      'Vie keeps saved documents and preferences in app storage until you delete them or clear the app’s data. Delete individual documents in the library. Remove generated audio and downloaded engines in Settings, under Storage. Clearing app data or removing the app normally removes its local data. Copies you export or back up are managed separately by their destination or backup provider.',
  'privacyContactTitle': 'Privacy questions and updates',
  'privacyContact':
      'Use the developer contact in the $appTitle listing on Google Play for questions about this policy or how Vie handles data. Review this page when you update Vie for the policy that applies to your version.',
  'privacyEngineDownloads': 'Download engine assets',
  'privacyEngineCatalog': 'Engine asset catalog',
  'privacyLinkFailed': 'Could not open the engine download link.',
  'openSourceCredits': 'Open source credits',
  'engineCredits':
      'Vie uses VieNeu by Phạm Nguyễn Ngọc Bảo and contributors, Kokoro by hexgrad and ONNX Community, and Supertonic by Supertone.',
  'thirdPartyNotices': 'Vie third-party notices',
  'softwareLicenses': 'Software licenses',
  'noticeOpenFailed': 'Could not open the notices.',
  'filterAll': 'All',
  'filterReading': 'Reading',
  'filterFavorites': 'Favorites',
  'filterCompleted': 'Completed',
  'filterOffline': 'Offline',
  'quickPaste': 'Paste\nFrom clipboard',
  'quickScan': 'Scan OCR\nCapture & read',
  'quickImport': 'Import file\nPDF, TXT, EPUB',
  'categoryAll': 'All',
  'categoryAudiobooks': 'Audiobooks',
  'categorySaved': 'Saved text',
  'categoryVoices': 'AI voices',
  'categoryNews': 'News',
  'clearAll': 'Clear all',
  'done': 'Done',
  'exportAudio': 'Export audio',
  'exportFullAudio': 'Full audio',
  'exportParagraphs': 'One file per paragraph',
  'exportFiles': 'Save to Files',
  'exportLibrary': 'Save to audio library',
  'exportComplete': 'Audio saved',
  'exportFailed': 'Could not export audio',
  'share': 'Share',
  'characters': 'characters',
  'speed': 'Speed',
  'paragraphPause': 'Paragraph pause',
  'settingsParagraphPause': 'Pause between paragraphs',
  'voiceHint': 'Ngọc Huyền (Female South Vietnam)',
  'librarySearchHint': 'Title, author, category, or text',
  'librarySearchLabel': 'Search documents',
  'libraryNoFavorites': 'No favorites yet',
  'libraryClearFilters': 'Clear filters',
  'documentUpdatedJustNow': 'Just now',
  'documentUpdateUnknown': 'Update date unavailable',
  'documentCategory': 'Category',
  'generalCategory': 'General',
  'libraryAllCategories': 'All categories',
  'libraryFilterByCategory': 'Filter by category',
  'libraryClearSearch': 'Clear search',
  'newCategory': 'New category',
  'libraryList': 'List view',
  'libraryGrid': 'Grid view',
  'audioQueued': 'Audio queued',
  'audioGenerating': 'Generating audio…',
  'audioReady': 'Ready to play',
  'audioFullyGenerated': 'Fully generated',
  'audioPartiallyGenerated': 'Partially generated',
  'audioSectionsFinished': '{count} finished',
  'audioNotGenerated': 'Audio not generated',
  'noMatchingDocuments': 'No matching documents',
  'librarySelect': 'Select',
  'libraryNoText': 'No text found in this file',
  'libraryImportError': 'Could not import this file',
  'libraryEmpty': 'No documents yet',
  'deleteDocumentTitle': 'Delete “{title}”?',
  'libraryDelete': 'Delete',
  'libraryOpen': 'Open',
  'libraryChars': 'characters',
  'searchSubtitle': 'Kho văn bản, tài liệu và giọng đọc AI',
  'searchFieldHint': 'Tìm văn bản, sách nói, giọng đọc...',
  'readerLanguageChip': 'Tiếng Việt',
  'readerEnginePicker': 'Reading language and engine',
  'switchingEngine': 'Switching engine…',
  'activeEngine': 'Active engine',
  'engineSwitchFailed': 'Could not switch the reading engine.',
  'engineMissing': 'Model files are required for',
  'welcomeTitle': 'Welcome to $appTitle',
  'welcomeContinue': 'Let’s get started',
  'welcomeNext': 'Next',
  'welcomeBack': 'Back',
  'welcomeStartDownload': 'Download and continue',
  'welcomeOfflineTitle': 'Read offline',
  'welcomeOfflineBody': 'Once your engine is installed, it can read without an internet connection. Manage models and generated audio in Settings.',
  'welcomePresetVoicesTitle': 'Choose a voice',
  'welcomePresetVoicesBody':
      'Choose from the preset voices supported by your installed engine.',
  'welcomeVoiceTitle': 'Clone a voice',
  'welcomeVoiceBody': 'Record or import a WAV sample for a supported VieNeu engine. Only clone a voice with the speaker’s consent.',
  'welcomeLibraryTitle': 'Organize your documents',
  'welcomeLibraryBody': 'Import PDF, EPUB, or TXT files and organize them by category. Find saved documents in Library or Search.',
  'welcomePlayerTitle': 'Listen your way',
  'welcomePlayerBody': 'Change the reading speed, jump between sections, or minimize the player to keep listening while you browse.',
  'chooseDownloadEngine': 'Choose a voice engine for offline reading. You can explore the tour while it downloads.',
  'cancelDownload': 'Cancel download',
  'downloadConnecting': 'Connecting…',
  'downloadInProgress': 'Downloading engine',
  'downloadVoices': 'Downloading voices',
  'downloadResuming': 'Resuming from saved progress',
  'downloadVerifying': 'Verifying download…',
  'downloadAwaitingInstall': 'Downloaded. Waiting to install…',
  'downloadExtracting': 'Extracting and installing…',
  'downloadReady': 'Engine installed',
  'downloadInterrupted': 'Download paused',
  'downloadResume': 'Resume download',
  'downloadBackground': 'Continue in background',
  'downloadPause': 'Pause download',
  'downloadDetails': 'Error details',
  'downloadStorageSize': 'Sizes show how much data will be downloaded.',
  'downloadModel': 'Download model',
  'readerBreakLabel': 'Ngắt:',
  'readerExamples': 'Examples',
  'readerHint': 'Paste or type the text you want to hear…',
  'documentTitle': 'Document title',
  'documentText': 'Document text',
  'clearDocument': 'Clear document text',
  'pasteDocument': 'Paste into document',
  'copyDocument': 'Copy document text',
  'untitledDocument': 'Untitled document',
  'continueListening': 'Continue listening',
  'importFile': 'Open a file',
  'importFileHint': 'PDF, EPUB or TXT from your phone',
  'pasteTextHint': 'Text you copied from another app',
  'writeText': 'Write your own',
  'writeTextHint': 'Start with an empty page',
  'nothingToPaste': 'Copy some text first, then paste it here',
  'moreVoices': 'Other engines',
  'pasteText': 'Paste text',
  'saveAndPlay': 'Save and play',
  'discardChanges': 'Discard unsaved changes?',
  'discard': 'Discard',
  'keepEditing': 'Keep editing',
  'saveDocument': 'Save',
  'cancelEdit': 'Cancel',
  'documentSaveFailed': 'Could not save the document. Please try again.',
  'quickPasteTitle': 'Dán tạm',
  'quickPasteSubtitle': 'Từ Clipboard',
  'quickScanTitle': 'Quét OCR',
  'quickScanSubtitle': 'Chụp & đọc',
  'quickImportTitle': 'Nhập tệp',
  'voiceStudioSubtitle':
      'Create a voice from your own recording and listen to books in it.',
  'voiceVi': 'Ngọc Huyền (Nữ Miền Nam)',
  'voiceViDesc': 'Truyền cảm • Tin tức',
  'voiceEn': 'Alex (Native)',
  'voiceEnDesc': 'Natural narration',
  'myVoices': 'My voices',
  'myVoicesSubtitle': 'Create and manage cloned voices from your recordings',
  'createVoiceTitle': 'Create a voice',
  'cloneVoiceName': 'Voice name',
  'cloneVoiceNameRequired': 'Enter a voice name.',
  'cloneVoiceConsent': 'I have the speaker’s consent.',
  'cloneVoiceConsentRequired': 'Confirm the speaker’s consent to continue.',
  'cloneVoiceSample': 'Voice sample',
  'cloneRecordSample': 'Record a sample',
  'cloneRecordHint': 'Read aloud for 5–8 seconds in a quiet place.',
  'cloneChooseWav': 'Choose a WAV file',
  'cloneWavLimit': 'Up to 120 seconds and 32 MB.',
  'cloneProcessing': 'Working…',
  'cloneCreateFailed': 'Could not create the voice.',
  'recordVoiceTitle': 'Record a voice sample',
  'recordChangePrompt': 'Change prompt',
  'recordReady': 'Ready to record',
  'recordOpeningMic': 'Waiting for the microphone…',
  'recordStart': 'Start recording',
  'recordStop': 'Stop recording',
  'recordAgain': 'Record again',
  'recordListen': 'Play recording',
  'recordUseSample': 'Use this recording',
  'recordMicDenied': 'Allow microphone access to record. Tap Start recording to try again or change permission in Android settings.',
  'recordOpenSettings': 'Open Android settings',
  'recordMicFailed': 'Could not open the microphone.',
  'recordSaveFailed': 'Could not save the recording. Speak for at least one second and try again.',
  'recordPlaybackFailed': 'Could not play the recording.',
  'recordSampleReady': 'Recording ready',
  'voiceAndReader': 'Voices & reader',
  'voicePicker': 'AI voices',
  'tabVoices': 'Voices',
  'voiceBrowseTab': 'Browse',
  'voiceSearchTab': 'Search',
  'voiceFiltersTab': 'Filters',
  'voicePreview': 'Play sample',
  'voiceStopPreview': 'Stop sample',
  'voiceLoadingPreview': 'Preparing sample',
  'voicePreviewFailed': 'Could not play the voice sample.',
  'voiceFilterAll': 'All voices',
  'voiceFilterFemale': 'Female',
  'voiceFilterMale': 'Male',
  'searchVoices': 'Search installed voices',
  'clearVoiceSearch': 'Clear search',
  'voiceLoadFailed': 'Could not load the engine’s voices',
  'voiceRetry': 'Try again',
  'noVoices': 'No installed voices',
  'noMatchingVoices': 'No matching voices',
  'selectedVoice': 'Selected voice',
  'generalSettings': 'General',
  'languageGroup': 'Language',
  'appearanceGroup': 'Appearance',
  'engineList': 'Speech engines',
  'engineListFailed': 'Could not load the engine list.',
  'engineInstalled': 'Installed',
  'engineNotInstalled': 'Available to download',
  'engineUnavailable': 'Unavailable',
  'storageTitle': 'Storage',
  'engineStorage': 'Engine files',
  'deleteEngine': 'Delete engine',
  'deleteEngineTitle': 'Delete {engine}?',
  'deleteEngineConfirm': 'You’ll need to download this engine again to use it. If it’s the active engine, Vie will stop playback and switch to another installed engine if available.',
  'deleteEngineFailed': 'Could not delete the engine. Try again.',
  'deleteEngineDownloading': 'Pause the engine download or wait for it to finish before deleting the files.',
  'generatedAudioStorage': 'Generated audio',
  'clearGeneratedAudio': 'Delete generated audio',
  'clearGeneratedAudioConfirm':
      'Playback will stop. Audio can be generated again from your documents. Exported files are kept.',
  'clearGeneratedAudioFailed': 'Some generated audio could not be deleted. Try again.',
  'storageReadFailed': 'Could not check storage usage.',
  'refreshStorage': 'Refresh storage usage',
  'settingsOpenFailed': 'Could not open Android settings.',
  'notificationSettings': 'Notifications',
  'permissionsTitle': 'Permissions & Notifications',
  'notificationChecking': 'Checking permission…',
  'notificationAllowed': 'Allowed',
  'notificationNotAllowed': 'Allow download progress and completion alerts.',
  'notificationBlocked': 'Notifications are blocked on this device.',
  'notificationUnavailable': 'Could not check notification permission.',
  'notificationAllow': 'Allow notifications',
  'openNotificationSettings': 'Open notification settings',
  'storagePermissionDescription': 'Vie uses private app storage. When you import a document, Vie gets access to the file you select.',
  'setupTitle': 'Welcome',
  'setupSubtitle': 'Replay first-run voice download',
};

const Map<String, String> _viStrings = {
  'engineOffline': 'Bộ máy $appName đang tắt',
  'startEngine': 'Khởi động',
  'tabLibrary': 'Kệ sách',
  'tabComics': 'Truyện tranh',
  'comicsFailed': 'Không tải được truyện. Hãy kiểm tra kết nối mạng rồi thử lại.',
  'comicsEmpty': 'Chưa có truyện nào',
  'comicSiteChanged': 'Trang web này đã thay đổi nên Vie chưa đọc được. Vui lòng thử lại sau.',
  'comicRead': 'Đọc truyện',
  'comicContinue': 'Đọc tiếp',
  'comicLastRead': 'Đọc gần nhất',
  'comicListen': 'Nghe',
  'comicNext': 'Chương sau',
  'comicEnd': 'Bạn đã đọc đến chương cuối',
  'tabSearch': 'Cộng đồng',
  'onlineLoadFailed': 'Không tải được tài liệu trực tuyến',
  'onlineRetry': 'Thử lại',
  'onlineEmpty': 'Chưa có tài liệu trực tuyến',
  'onlineSections': 'phần',
  'onlineDownload': 'Tải về',
  'onlineDownloaded': 'Đã tải về',
  'onlineNext': 'Tiếp',
  'onlineNoAudio': 'Tài liệu này chưa có audio',
  'onlineDownloadFailed': 'Không tải được tài liệu này',
  'onlineGrid': 'Dạng lưới',
  'onlineList': 'Dạng danh sách',
  'addDocument': 'Thêm tài liệu',
  'add': 'Thêm',
  'closePlayer': 'Quay lại',
  'previousSentence': 'Câu trước',
  'nextSentence': 'Câu sau',
  'readingDisplay': 'Trang và chữ',
  'pageColor': 'Màu trang',
  'pageWhite': 'Trắng',
  'pagePaper': 'Giấy',
  'pageDark': 'Tối',
  'textSize': 'Cỡ chữ',
  'sleepTimer': 'Hẹn giờ ngủ',
  'sleepOff': 'Tắt',
  'sleepMinutes': '{n} phút',
  'sleepChapterEnd': 'Hết chương',
  'sleepPageEnd': 'Hết trang',
  'moreActions': 'Thêm tùy chọn',
  'newDocument': 'Tài liệu mới',
  'numberedDocument': 'Tài liệu',
  'editDocument': 'Sửa tài liệu',
  'playDocument': 'Phát',
  'pauseDocument': 'Tạm dừng',
  'tabSettings': 'Cài đặt',
  'searchHint': 'Tìm kiếm kho văn bản, tài liệu và giọng đọc AI',
  'settingsTitle': 'Cài đặt',
  'themeLight': 'Sáng',
  'themeDark': 'Tối',
  'themeAuto': 'Tự động',
  'languageVi': 'Tiếng Việt',
  'languageEn': 'English',
  'libraryTitle': 'Kệ sách',
  'readerTitle': 'Đọc văn bản',
  'nowPlaying': 'Đang phát',
  'playbackBufferingShort': 'Đang chờ âm thanh…',
  'stopPlayback': 'Dừng phát',
  'playbackPaused': 'Đã tạm dừng',
  'playbackFinished': 'Đã phát xong',
  'noPlaybackAudio': 'Chưa có âm thanh',
  'noReadingTitle': 'Chưa có bài đọc',
  'preparingAudio': 'Đang chuẩn bị âm thanh…',
  'bufferingAudio': 'Đang chờ âm thanh… {ready}/{target} đoạn đã sẵn sàng',
  'playbackBuffer': 'Bộ đệm phát',
  'playbackBufferSubtitle': 'Số đoạn chuẩn bị trước khi phát',
  'sectionPending': 'Chờ tạo',
  'sectionGenerating': 'Đang tạo',
  'sectionGenerated': 'Đã tạo',
  'sectionFailed': 'Tạo thất bại',
  'replayAudio': 'Phát lại âm thanh',
  'recentSearches': 'Tìm kiếm gần đây',
  'appearanceLanguage': 'Ngôn ngữ & giao diện',
  'voicesSpeech': 'Giọng nói & phát âm',
  'voiceStudio': 'Voice studio',
  'reading': 'Đọc',
  'audioExport': 'Âm thanh & xuất',
  'syncBackup': 'Đồng bộ, sao lưu & lưu trữ',
  'privacy': 'Quyền riêng tư',
  'privacyPolicy': 'Chính sách quyền riêng tư',
  'privacyOfflineTitle': 'Đọc ngoại tuyến',
  'privacyOffline':
      'Chính sách này áp dụng cho bản tiêu chuẩn của $appTitle. Sau khi cài đặt bộ đọc, bạn có thể dùng Vie để chuyển văn bản đã nhập, dán hoặc nhập từ tệp thành giọng nói và nghe khi không có mạng. Văn bản và âm thanh được tạo vẫn ở trên thiết bị trong quá trình tổng hợp. Bạn có thể đọc và nghe mà không cần tạo tài khoản.',
  'privacyLocalTitle': 'Thông tin lưu trên thiết bị',
  'privacyLocal':
      'Vie lưu thư viện, tiến độ đọc, tùy chọn, giọng đã chọn, mô hình đã cài đặt và âm thanh đã tạo trong bộ nhớ ứng dụng. Khi bạn nhập tệp hoặc dán văn bản, Vie đọc tệp hoặc nội dung bạn chọn. Trên các nền tảng có hỗ trợ tạo giọng riêng, mẫu giọng bạn chọn và hồ sơ giọng tạo ra được xử lý trên thiết bị.',
  'privacyNetworkTitle': 'Tải bộ đọc và nguồn tệp mô hình',
  'privacyNetwork':
      'Việc tải hoặc tiếp tục tải bộ đọc cần có Internet. Vie dùng HTTPS để tải tệp bộ đọc và giọng từ danh mục Vie trên termux.io.vn và các liên kết tải xuống trên GitHub. Vie cũng có thể tải tệp mô hình ở phiên bản cố định từ Hugging Face hoặc GitHub. Các dịch vụ này và nhà cung cấp phân phối của họ nhận địa chỉ IP cùng thông tin yêu cầu thông thường như tên tệp và thời điểm tải. Việc xử lý thông tin đó tuân theo chính sách quyền riêng tư của từng dịch vụ. Tài liệu, mẫu giọng và âm thanh đã tạo vẫn ở trên thiết bị trong quá trình tải. Trước khi cài, Vie đối chiếu mã SHA-256 của các tệp ZIP với mã trong danh mục. Hãy dùng trình tải trong ứng dụng để nhận đúng tệp cho phiên bản Vie bạn đang dùng.',
  'privacySharingTitle': 'Chia sẻ, xuất tệp và sao lưu',
  'privacySharing':
      'Khi bạn xuất âm thanh hoặc dùng tính năng chia sẻ của hệ thống, Vie gửi một bản sao đến vị trí hoặc ứng dụng bạn chọn. Nơi nhận có thể lưu hoặc tải bản sao lên mạng theo tùy chọn và chính sách của họ. Hệ điều hành cũng có thể sao lưu hoặc chuyển dữ liệu ứng dụng đủ điều kiện theo cài đặt thiết bị.',
  'privacyDeletionTitle': 'Lưu giữ và xóa dữ liệu',
  'privacyDeletion':
      'Vie giữ tài liệu đã lưu và tùy chọn trong bộ nhớ ứng dụng cho đến khi bạn xóa chúng hoặc xóa dữ liệu ứng dụng. Bạn có thể xóa từng tài liệu trong thư viện. Bạn có thể xóa âm thanh đã tạo và bộ đọc đã tải trong phần Bộ nhớ của Cài đặt. Việc xóa dữ liệu hoặc gỡ ứng dụng thường sẽ xóa dữ liệu được lưu trên thiết bị. Bản sao đã xuất hoặc sao lưu do nơi lưu hoặc dịch vụ sao lưu quản lý riêng.',
  'privacyContactTitle': 'Liên hệ và cập nhật chính sách',
  'privacyContact':
      'Nếu có câu hỏi về chính sách hoặc cách Vie xử lý dữ liệu, hãy dùng thông tin liên hệ của nhà phát triển trong trang $appTitle trên Google Play. Khi cập nhật Vie, bạn có thể xem lại trang này để biết chính sách áp dụng cho phiên bản đang dùng.',
  'privacyEngineDownloads': 'Tải tệp bộ đọc',
  'privacyEngineCatalog': 'Danh mục tệp bộ đọc',
  'privacyLinkFailed': 'Không thể mở liên kết tải bộ đọc.',
  'openSourceCredits': 'Ghi công mã nguồn mở',
  'engineCredits':
      'Vie sử dụng VieNeu của Phạm Nguyễn Ngọc Bảo và các cộng tác viên, Kokoro của hexgrad và ONNX Community, cùng Supertonic của Supertone.',
  'thirdPartyNotices': 'Thông báo về thành phần bên thứ ba của Vie',
  'softwareLicenses': 'Giấy phép phần mềm',
  'noticeOpenFailed': 'Không thể mở trang thông báo.',
  'filterAll': 'Tất cả',
  'filterReading': 'Đang đọc',
  'filterFavorites': 'Yêu thích',
  'filterCompleted': 'Đã xong',
  'filterOffline': 'Ngoại tuyến',
  'quickPaste': 'Dán tạm\nTừ Clipboard',
  'quickScan': 'Quét OCR\nChụp & đọc',
  'quickImport': 'Nhập tệp\nPDF, TXT, EPUB',
  'categoryAll': 'Tất cả',
  'categoryAudiobooks': 'Sách nói',
  'categorySaved': 'Văn bản đã lưu',
  'categoryVoices': 'Giọng đọc AI',
  'categoryNews': 'Tin tức',
  'clearAll': 'Xóa tất cả',
  'done': 'Xong',
  'exportAudio': 'Xuất âm thanh',
  'exportFullAudio': 'Toàn bộ âm thanh',
  'exportParagraphs': 'Mỗi đoạn văn một tệp',
  'exportFiles': 'Lưu vào Tệp',
  'exportLibrary': 'Lưu vào thư viện âm thanh',
  'exportComplete': 'Đã lưu âm thanh',
  'exportFailed': 'Không thể xuất âm thanh',
  'share': 'Chia sẻ',
  'characters': 'ký tự',
  'speed': 'Tốc độ',
  'paragraphPause': 'Ngắt đoạn',
  'settingsParagraphPause': 'Thời gian ngắt giữa các đoạn',
  'voiceHint': 'Ngọc Huyền (Nữ Nam Bộ)',
  'librarySearchHint': 'Tiêu đề, tác giả, danh mục hoặc nội dung',
  'librarySearchLabel': 'Tìm tài liệu',
  'libraryNoFavorites': 'Chưa có tài liệu yêu thích',
  'libraryClearFilters': 'Xóa bộ lọc',
  'documentUpdatedJustNow': 'Vừa xong',
  'documentUpdateUnknown': 'Không rõ ngày cập nhật',
  'documentCategory': 'Danh mục',
  'generalCategory': 'Chung',
  'libraryAllCategories': 'Mọi danh mục',
  'libraryFilterByCategory': 'Lọc theo danh mục',
  'libraryClearSearch': 'Xóa tìm kiếm',
  'newCategory': 'Danh mục mới',
  'libraryList': 'Dạng danh sách',
  'libraryGrid': 'Dạng lưới',
  'audioQueued': 'Âm thanh đang chờ tạo',
  'audioGenerating': 'Đang tạo âm thanh…',
  'audioReady': 'Sẵn sàng phát',
  'audioFullyGenerated': 'Đã tạo đầy đủ',
  'audioPartiallyGenerated': 'Đã tạo một phần',
  'audioSectionsFinished': '{count} đã xong',
  'audioNotGenerated': 'Chưa tạo âm thanh',
  'noMatchingDocuments': 'Không tìm thấy tài liệu',
  'librarySelect': 'Chọn',
  'libraryNoText': 'Không tìm thấy văn bản trong tệp này',
  'libraryImportError': 'Không thể nhập tệp này',
  'libraryEmpty': 'Chưa có tài liệu',
  'deleteDocumentTitle': 'Xóa “{title}”?',
  'libraryDelete': 'Xóa',
  'libraryOpen': 'Mở',
  'libraryChars': 'ký tự',
  'searchSubtitle': 'Kho văn bản, tài liệu và giọng đọc AI',
  'searchFieldHint': 'Tìm văn bản, sách nói, giọng đọc...',
  'readerLanguageChip': 'Tiếng Việt',
  'readerEnginePicker': 'Ngôn ngữ và bộ đọc',
  'switchingEngine': 'Đang chuyển bộ đọc…',
  'activeEngine': 'Bộ đọc đang dùng',
  'engineSwitchFailed': 'Không chuyển được bộ đọc.',
  'engineMissing': 'Cần cài đặt mô hình cho',
  'welcomeTitle': 'Chào mừng bạn đến với $appTitle',
  'welcomeContinue': 'Bắt đầu',
  'welcomeNext': 'Tiếp theo',
  'welcomeBack': 'Quay lại',
  'welcomeStartDownload': 'Tải xuống và tiếp tục',
  'welcomeOfflineTitle': 'Đọc ngoại tuyến',
  'welcomeOfflineBody': 'Sau khi cài bộ đọc, bạn có thể nghe văn bản mà không cần mạng. Quản lý mô hình và âm thanh đã tạo trong Cài đặt.',
  'welcomePresetVoicesTitle': 'Chọn giọng đọc',
  'welcomePresetVoicesBody':
      'Chọn một giọng đọc có sẵn trong bộ đọc đã cài đặt.',
  'welcomeVoiceTitle': 'Nhân bản giọng nói',
  'welcomeVoiceBody': 'Thu âm hoặc nhập tệp WAV cho bộ đọc VieNeu tương thích. Chỉ nhân bản giọng nói khi người nói đã đồng ý.',
  'welcomeLibraryTitle': 'Quản lý tài liệu',
  'welcomeLibraryBody': 'Nhập tệp PDF, EPUB hoặc TXT và sắp xếp theo danh mục. Tìm tài liệu đã lưu trong Thư viện hoặc Tìm kiếm.',
  'welcomePlayerTitle': 'Nghe theo cách của bạn',
  'welcomePlayerBody': 'Đổi tốc độ đọc, chuyển giữa các đoạn hoặc thu nhỏ trình phát để tiếp tục nghe khi sử dụng ứng dụng.',
  'chooseDownloadEngine': 'Chọn bộ đọc giọng nói để đọc ngoại tuyến. Bạn có thể xem phần giới thiệu trong lúc tải.',
  'cancelDownload': 'Hủy tải xuống',
  'downloadConnecting': 'Đang kết nối…',
  'downloadInProgress': 'Đang tải bộ đọc',
  'downloadVoices': 'Đang tải giọng đọc',
  'downloadResuming': 'Đang tiếp tục từ phần đã tải',
  'downloadVerifying': 'Đang kiểm tra bản tải xuống…',
  'downloadAwaitingInstall': 'Đã tải xong. Đang chờ cài đặt…',
  'downloadExtracting': 'Đang giải nén và cài đặt…',
  'downloadReady': 'Đã cài đặt bộ đọc',
  'downloadInterrupted': 'Đã tạm dừng tải xuống',
  'downloadResume': 'Tiếp tục tải xuống',
  'downloadBackground': 'Tiếp tục trong nền',
  'downloadPause': 'Tạm dừng tải xuống',
  'downloadDetails': 'Chi tiết lỗi',
  'downloadStorageSize': 'Kích thước hiển thị là dung lượng cần tải xuống.',
  'downloadModel': 'Tải mô hình',
  'readerBreakLabel': 'Ngắt:',
  'readerExamples': 'Văn bản mẫu',
  'readerHint': 'Dán hoặc nhập văn bản bạn muốn nghe…',
  'documentTitle': 'Tiêu đề tài liệu',
  'documentText': 'Nội dung tài liệu',
  'clearDocument': 'Xóa nội dung văn bản',
  'pasteDocument': 'Dán vào văn bản',
  'copyDocument': 'Sao chép văn bản',
  'untitledDocument': 'Tài liệu không có tiêu đề',
  'continueListening': 'Nghe tiếp',
  'importFile': 'Mở tệp',
  'importFileHint': 'PDF, EPUB hoặc TXT trong máy',
  'pasteTextHint': 'Đoạn chữ bạn đã sao chép',
  'writeText': 'Tự viết',
  'writeTextHint': 'Bắt đầu với trang trống',
  'nothingToPaste': 'Hãy sao chép văn bản trước rồi dán vào đây',
  'moreVoices': 'Bộ đọc khác',
  'pasteText': 'Dán văn bản',
  'saveAndPlay': 'Lưu và phát',
  'discardChanges': 'Bỏ các thay đổi chưa lưu?',
  'discard': 'Bỏ thay đổi',
  'keepEditing': 'Tiếp tục sửa',
  'saveDocument': 'Lưu',
  'cancelEdit': 'Hủy',
  'documentSaveFailed': 'Không thể lưu tài liệu. Hãy thử lại.',
  'quickPasteTitle': 'Dán tạm',
  'quickPasteSubtitle': 'Từ Clipboard',
  'quickScanTitle': 'Quét OCR',
  'quickScanSubtitle': 'Chụp & đọc',
  'quickImportTitle': 'Nhập tệp',
  'voiceStudioSubtitle':
      'Tạo giọng đọc từ bản ghi của bạn và nghe sách bằng giọng đó.',
  'voiceVi': 'Ngọc Huyền (Nữ Miền Nam)',
  'voiceViDesc': 'Truyền cảm • Tin tức',
  'voiceEn': 'Alex (Native)',
  'voiceEnDesc': 'Giọng bản xứ tự nhiên',
  'myVoices': 'Giọng của tôi',
  'myVoicesSubtitle': 'Tạo và quản lý giọng đọc nhân bản từ giọng thu',
  'createVoiceTitle': 'Tạo giọng mới',
  'cloneVoiceName': 'Tên giọng',
  'cloneVoiceNameRequired': 'Nhập tên giọng.',
  'cloneVoiceConsent': 'Tôi có sự đồng thuận của chủ giọng nói.',
  'cloneVoiceConsentRequired':
      'Xác nhận sự đồng thuận của chủ giọng nói để tiếp tục.',
  'cloneVoiceSample': 'Mẫu giọng',
  'cloneRecordSample': 'Thu âm trực tiếp',
  'cloneRecordHint': 'Đọc rõ khoảng 5–8 giây ở nơi yên tĩnh.',
  'cloneChooseWav': 'Chọn tệp WAV',
  'cloneWavLimit': 'Tối đa 120 giây và 32 MB.',
  'cloneProcessing': 'Đang xử lý…',
  'cloneCreateFailed': 'Không thể tạo giọng.',
  'recordVoiceTitle': 'Thu âm mẫu giọng',
  'recordChangePrompt': 'Đổi câu',
  'recordReady': 'Sẵn sàng thu',
  'recordOpeningMic': 'Đang chờ micrô…',
  'recordStart': 'Bắt đầu thu',
  'recordStop': 'Dừng thu',
  'recordAgain': 'Thu lại',
  'recordListen': 'Nghe bản thu',
  'recordUseSample': 'Hoàn tất bản thu',
  'recordMicDenied': 'Cho phép sử dụng micrô để thu âm. Nhấn Bắt đầu thu để thử lại hoặc đổi quyền trong cài đặt Android.',
  'recordOpenSettings': 'Mở cài đặt Android',
  'recordMicFailed': 'Không mở được micrô.',
  'recordSaveFailed':
      'Không lưu được bản thu. Hãy nói ít nhất một giây và thử lại.',
  'recordPlaybackFailed': 'Không phát được bản thu.',
  'recordSampleReady': 'Bản thu đã sẵn sàng',
  'voiceAndReader': 'Giọng đọc & Trình đọc',
  'voicePicker': 'Giọng đọc AI',
  'tabVoices': 'Giọng đọc',
  'voiceBrowseTab': 'Duyệt',
  'voiceSearchTab': 'Tìm kiếm',
  'voiceFiltersTab': 'Bộ lọc',
  'voicePreview': 'Nghe thử',
  'voiceStopPreview': 'Dừng nghe thử',
  'voiceLoadingPreview': 'Đang tạo giọng mẫu',
  'voicePreviewFailed': 'Không phát được giọng mẫu.',
  'voiceFilterAll': 'Tất cả',
  'voiceFilterFemale': 'Nữ',
  'voiceFilterMale': 'Nam',
  'searchVoices': 'Tìm giọng đã cài đặt',
  'clearVoiceSearch': 'Xóa tìm kiếm',
  'voiceLoadFailed': 'Không tải được danh sách giọng đọc',
  'voiceRetry': 'Thử lại',
  'noVoices': 'Chưa có giọng đọc đã cài đặt',
  'noMatchingVoices': 'Không tìm thấy giọng đọc phù hợp',
  'selectedVoice': 'Giọng đang dùng',
  'generalSettings': 'Cài đặt chung',
  'languageGroup': 'Ngôn ngữ',
  'appearanceGroup': 'Giao diện',
  'engineList': 'Danh sách bộ đọc',
  'engineListFailed': 'Không tải được danh sách bộ đọc.',
  'engineInstalled': 'Đã cài đặt',
  'engineNotInstalled': 'Có thể tải xuống',
  'engineUnavailable': 'Chưa có gói tải xuống',
  'storageTitle': 'Bộ nhớ',
  'engineStorage': 'Tệp bộ máy',
  'deleteEngine': 'Xóa bộ đọc',
  'deleteEngineTitle': 'Xóa {engine}?',
  'deleteEngineConfirm': 'Bạn cần tải lại bộ đọc này để sử dụng. Nếu đây là bộ đọc đang dùng, Vie sẽ dừng phát và chuyển sang bộ đọc khác đã cài đặt nếu có.',
  'deleteEngineFailed': 'Không thể xóa bộ đọc. Vui lòng thử lại.',
  'deleteEngineDownloading': 'Hãy tạm dừng hoặc chờ tải xong bộ đọc trước khi xóa tệp.',
  'generatedAudioStorage': 'Âm thanh đã tạo',
  'clearGeneratedAudio': 'Xóa âm thanh đã tạo',
  'clearGeneratedAudioConfirm':
      'Quá trình phát sẽ dừng. Bạn có thể tạo lại âm thanh từ tài liệu. Các tệp đã xuất vẫn được giữ lại.',
  'clearGeneratedAudioFailed': 'Không thể xóa hết âm thanh đã tạo. Hãy thử lại.',
  'storageReadFailed': 'Không thể kiểm tra dung lượng đã dùng.',
  'refreshStorage': 'Cập nhật dung lượng đã dùng',
  'settingsOpenFailed': 'Không mở được cài đặt Android.',
  'notificationSettings': 'Thông báo',
  'permissionsTitle': 'Quyền và thông báo',
  'notificationChecking': 'Đang kiểm tra quyền…',
  'notificationAllowed': 'Đã cho phép',
  'notificationNotAllowed': 'Cho phép thông báo tiến trình và khi tải xong.',
  'notificationBlocked': 'Thông báo đang bị chặn trên thiết bị này.',
  'notificationUnavailable': 'Không kiểm tra được quyền thông báo.',
  'notificationAllow': 'Cho phép thông báo',
  'openNotificationSettings': 'Mở cài đặt thông báo',
  'storagePermissionDescription': 'Vie sử dụng bộ nhớ riêng. Khi bạn nhập tài liệu, Vie được cấp quyền truy cập tệp bạn chọn.',
  'setupTitle': 'Chào mừng',
  'setupSubtitle': 'Xem lại phần tải giọng lúc đầu',
};
