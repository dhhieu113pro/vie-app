import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:vie_app/app_brand.dart';
import 'package:vie_app/data/library.dart';

import 'playback_buffer.dart';
import 'voice_profiles.dart';

/// One ready-to-play section of the current document.
class SectionState {
  const SectionState({
    required this.text,
    this.paragraph = 1,
    this.line = 1,
    this.state = 'idle',
    this.audioPath = '',
    this.duration = 0,
  });

  final String text;
  final int paragraph;
  final int line;
  String get number => '$paragraph.$line';
  final String state;
  final String audioPath;
  final double duration;

  SectionState copyWith({
    String? state,
    String? audioPath,
    double? duration,
  }) =>
      SectionState(
        text: text,
        paragraph: paragraph,
        line: line,
        state: state ?? this.state,
        audioPath: audioPath ?? this.audioPath,
        duration: duration ?? this.duration,
      );
}

class AudioAsset {
  const AudioAsset({
    required this.id,
    required this.audioUrl,
    required this.localPath,
    required this.duration,
  });

  final String id;
  final String audioUrl;
  final String localPath;
  final double duration;
}

enum DocumentAudioState { idle, queued, generating, partial, ready }

typedef DocumentAudioProgress = ({int finished, int total});

extension DocumentAudioProgressState on DocumentAudioProgress {
  DocumentAudioState get state {
    if (finished == 0) return DocumentAudioState.idle;
    return finished == total ? DocumentAudioState.ready : DocumentAudioState.partial;
  }
}

class HistoryItem {
  const HistoryItem({
    required this.id,
    required this.text,
    required this.timestamp,
    required this.audioUrl,
    required this.duration,
    this.title = '',
  });

  final String id;
  final String text;
  final String title;
  final int timestamp;
  DateTime get date => DateTime.fromMillisecondsSinceEpoch(timestamp);

  final String audioUrl;
  final double duration;
}

abstract class SynthesisClient {
  Future<AudioAsset> generate(
    String text, {
    double speed = 1.0,
    String? voiceId,
    String? voiceName,
    String? language,
  });
  Future<String> fetchAudio(String audioUrl);
}

abstract interface class CachedSynthesisClient implements SynthesisClient {
  Future<AudioAsset?> lookupCached(
    String text, {
    required double speed,
    String? voiceId,
    String? voiceName,
    String? language,
  });
}

abstract interface class TurboStreamingSynthesisClient
    implements SynthesisClient {
  TurboAudioStream streamTurboSection(
    String text, {
    String? voiceId,
    String? voiceName,
  });
}

/// [live] carries the section's 48 kHz PCM16 as it is generated. Listen before
/// awaiting anything; it is empty when the section was already cached.
typedef TurboAudioStream = ({
  Stream<Uint8List> live,
  Future<AudioAsset> audio,
  void Function() cancel,
});

class PlaylistSection {
  const PlaylistSection(
    this.path,
    this.speechDuration,
    this.pauseAfter, {
    this.offset = Duration.zero,
  });

  final String path;
  final Duration speechDuration;
  final Duration pauseAfter;

  /// Above zero, this clip continues the previous section from this point.
  final Duration offset;
}

abstract class AudioSink {
  Stream<Duration> get position;
  Future<void> play(String path);
  Future<void> playPlaylist(
    List<PlaylistSection> sections, {
    required int startIndex,
    bool startPlaying = true,
  });
  Future<void> appendToPlaylist(PlaylistSection section);

  /// Saves 48 kHz PCM16 as a clip that lasts until [stop].
  Future<String> saveClip(Uint8List pcm);
  Stream<int> get playlistIndex;
  Stream<void> get completed;
  Future<void> seekInPlaylist(int index, Duration to);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> seek(Duration to);
  Future<Duration> duration();
}

abstract class HistoryStore {
  Future<List<HistoryItem>> list();
  Future<void> saveDocument({
    required String title,
    required String text,
    ({String title, String text})? previous,
  });
  Future<void> clear();
}

enum AudioExportDestination { files, library, share }

typedef AudioExportRequest = ({
  String title,
  List<List<String>> paragraphs,
  String? recording,
  double rate,
  int pauseSeconds,
  bool separate,
  AudioExportDestination destination,
});

abstract class AudioActions {
  Future<bool> export(AudioExportRequest request);
  Future<void> share(String path);
  Future<void> save(String path);
}

enum ReaderEngine {
  kokoro('kokoro', 'Kokoro', 'af_heart'),
  vieneu('vieneu-turbo', 'VieNeu Turbo', 'ngoc_huyen'),
  nano('vieneu-nano', 'VieNeu Nano', 'ngoc_huyen'),
  supertonic('supertonic-3', 'Supertonic 3', 'F1');

  const ReaderEngine(this.modelId, this.label, this.defaultVoiceId);

  final String modelId;
  final String label;
  final String defaultVoiceId;

  static ReaderEngine fromModelId(String id) => switch (id) {
    'kokoro' => kokoro,
    'vieneu-turbo' => vieneu,
    'vieneu-nano' => nano,
    _ => supertonic,
  };

  bool get isVieNeu => this == vieneu || this == nano;

  String languageFor(String voiceId) => switch (this) {
    vieneu || nano => 'vi',
    kokoro => voiceId.startsWith('bf_') || voiceId.startsWith('bm_')
        ? 'en-gb'
        : 'en-us',
    supertonic => 'en',
  };
}

/// The single source of truth for Reader, Player, MiniPlayer and History.
class PlaybackController extends ChangeNotifier {
  static const defaultParagraphPauseSeconds = 1;
  static const paragraphPauseOptions = [0, 1, 2, 3, 5];
  static const speeds = [0.75, 0.90, 1.0, 1.10, 1.25, 1.5, 1.75, 2.0];

  PlaybackController({
    required this.synthesis,
    required this.audio,
    required HistoryStore history,
    required this.actions,
    this.turboVoices = false,
    this.voiceId = '',
    this.voiceName = '',
    this.defaultVoiceId = '',
    this.setPlaybackSpeed,
    ReaderEngine? readerEngine,
    this.loadReaderEngine,
    PlaybackBuffer? bufferSettings,
  })  : bufferSettings = bufferSettings ?? (turboVoices ? PlaybackBuffer() : null),
        _readerEngine = readerEngine,
        _historyStore = history {
    this.bufferSettings?.addListener(_bufferChanged);
    _positionSub = audio.position.listen((at) {
      if (_sectionStarts.isEmpty && _standaloneTitle == null) return;
      _position = at;
      notifyListeners();
    });
    _indexSub = audio.playlistIndex.listen((index) {
      final section = _firstSection + index;
      if (index >= _sectionStarts.length || section == _activeIndex) return;
      _activeIndex = section;
      _position = Duration.zero;
      notifyListeners();
    });
    _completedSub = audio.completed.listen((_) {
      if (_sectionStarts.isEmpty) {
        if (_standaloneTitle != null) {
          _isPlaying = false;
          _position = _duration;
          unawaited(audio.pause());
          notifyListeners();
        }
        return;
      }
      if (_activeIndex == _liveIndex) {
        _waitForLiveAudio();
        return;
      }
      final next = _activeIndex + 1;
      final end = next < _loadedEnd ? _startOf(next) : _duration;
      _position = end - _startOf(_activeIndex);
      if (next < _loadedEnd ||
          (_isPreparing && next < _documentSectionCount)) {
        if (_requestedStartIndex == null) _requestStart(next);
        if (!_hasPlaybackBuffer(_requestedStartIndex!)) {
          _bufferPause ??= audio.pause();
        }
        unawaited(_startRequestedSection());
      } else {
        if (_sleepAtPartEnd && next == _documentSectionCount) {
          _sleepAtPartEnd = false;
          if (nextDocumentPart case final part?) {
            setDocument(title, text, part: part, documentParts: _documentParts);
            return;
          }
        } else if (_isPlaying &&
            next == _documentSectionCount &&
            _advanceDocumentPart()) {
          return;
        }
        _isPlaying = false;
        unawaited(audio.pause());
      }
      notifyListeners();
    });
  }

  final SynthesisClient synthesis;
  final AudioSink audio;
  final HistoryStore _historyStore;
  final AudioActions actions;
  final PlaybackBuffer? bufferSettings;
  bool get _usesTurboStream =>
      _readerEngine == ReaderEngine.vieneu &&
      synthesis is TurboStreamingSynthesisClient;
  int get _bufferSize =>
      _readerEngine == null || _readerEngine!.isVieNeu
          ? bufferSettings?.value ?? 1
          : 1;
  StreamSubscription<Duration>? _positionSub;
  late final StreamSubscription<int> _indexSub;
  late final StreamSubscription<void> _completedSub;
  // The playlist can start at any section, so its positions count from there.
  List<Duration> _sectionStarts = const [];
  int _firstSection = 0;
  // Where each section before the playlist would start, partly estimated.
  List<Duration> _skippedStarts = const [];
  Duration _skipped = Duration.zero;
  int get _loadedEnd => _firstSection + _sectionStarts.length;
  Duration _startOf(int index) => _sectionStarts[index - _firstSection];
  int _documentSectionCount = 0;
  int _playRequest = 0;
  int? _requestedStartIndex;
  Future<void>? _bufferPause;
  Duration _requestedStartOffset = Duration.zero;
  void Function()? _cancelTurboTransport;

  static const _liveBytesPerSecond = 48000 * 2;
  static const _liveClipBytes = _liveBytesPerSecond * 9 ~/ 10;
  // shortcut: a fixed refill, size it from generation speed if slow phones stutter.
  static const _liveRefill = Duration(seconds: 2);

  /// The section playing from clips while the rest of it is generated.
  int? _liveIndex;
  /// Where each of its clips ends, within the section.
  List<Duration> _liveClipEnds = const [];
  /// After running dry, playback resumes once [_duration] reaches this.
  Duration _liveResumeAt = Duration.zero;
  bool _isPreparing = false;
  bool _isClearingAudio = false;
  int _audioCacheRevision = 0;
  String? _standaloneTitle;

  @override
  void dispose() {
    bufferSettings?.removeListener(_bufferChanged);
    _sleepTimer?.cancel();
    unawaited(_cancelPlayback());
    _sections = const [];
    _positionSub?.cancel();
    _indexSub.cancel();
    _completedSub.cancel();
    super.dispose();
  }

  String title = '';
  /// The document exactly as typed, so the reader can open it for editing.
  String text = '';
  DocumentPart? _documentPart;
  List<DocumentPart> _documentParts = const [];
  DocumentPart? get documentPart => _documentPart;
  double speed = 1.0;
  int _paragraphPauseSeconds = defaultParagraphPauseSeconds;
  int get paragraphPauseSeconds => _paragraphPauseSeconds;
  final bool turboVoices;
  final Future<void> Function(double)? setPlaybackSpeed;
  String voiceId;
  String voiceName;
  File? _voiceAvatarFile;
  String? _voiceAvatarAsset;

  File? get voiceAvatarFile => _voiceAvatarFile;
  String? get voiceAvatarAsset =>
      _voiceAvatarAsset ??
      voicePortrait(_readerEngine?.modelId, selectedVoiceId)?.asset;

  final String defaultVoiceId;
  ReaderEngine? _readerEngine;
  ReaderEngine? get readerEngine => _readerEngine;
  final Future<void> Function(ReaderEngine)? loadReaderEngine;
  bool _isSwitchingEngine = false;
  bool get isSwitchingEngine => _isSwitchingEngine;

  String get selectedVoiceId =>
      voiceId.isNotEmpty ? voiceId : _readerEngine?.defaultVoiceId ?? defaultVoiceId;
  String? get _synthesisVoiceId =>
      selectedVoiceId.isEmpty || (_readerEngine == null && voiceId.isEmpty)
          ? null
          : selectedVoiceId;
  String get voiceDisplayName {
    final id = selectedVoiceId;
    if (voiceName.isNotEmpty && voiceName != id) return voiceName;
    return switch (_readerEngine) {
      ReaderEngine.kokoro => kokoroVoiceNames[id] ?? id,
      ReaderEngine.supertonic => supertonicVoiceNames[id] ?? id,
      ReaderEngine.vieneu ||
      ReaderEngine.nano when id == 'ngoc_huyen' => 'Ngọc Huyền',
      _ => id,
    };
  }

  Future<void> Function(double)? get _localSpeed =>
      _readerEngine == null || _readerEngine!.isVieNeu
          ? setPlaybackSpeed
          : null;
  double get _synthesisSpeed => _localSpeed == null ? speed : 1.0;
  // Supertonic detects the language of each section from its text.
  String? get _language => _readerEngine == ReaderEngine.supertonic
      ? null
      : _readerEngine?.languageFor(selectedVoiceId) ?? 'vi';
  List<SectionState> _sections = const [];
  List<HistoryItem> _history = const [];
  int _activeIndex = -1;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String _message = '';

  int get documentSectionCount => _documentSectionCount;
  bool get hasDocumentForPlayer =>
      _activeIndex >= 0 && _activeIndex < _documentSectionCount;
  String? get playerTitle => playbackTitle ??
      (hasDocumentForPlayer ? _mediaTitle(title, text) : null);
  List<SectionState> get sections => List.unmodifiable(_sections);
  List<HistoryItem> get history => List.unmodifiable(_history);
  int get activeIndex => _activeIndex;
  bool get isPlaying => _isPlaying;
  bool get isPreparing => _isPreparing;
  String? get playbackTitle => _standaloneTitle ??
      (_isPreparing || _sectionStarts.isNotEmpty
          ? _mediaTitle(title, _sections.first.text)
          : null);
  double get playbackRate => _localSpeed == null ? 1.0 : speed;

  static String _mediaTitle(String title, String text) {
    final label = title.trim().isEmpty ? text.trim() : title.trim();
    if (label.isEmpty) return appName;
    return String.fromCharCodes(label.runes.take(120));
  }
  bool get isBuffering =>
      _isPreparing &&
      _isPlaying &&
      _requestedStartIndex != null &&
      !_hasPlaybackBuffer(_requestedStartIndex!);

  ({int ready, int target})? get playbackBufferProgress {
    if (!isBuffering) return null;
    final index = _requestedStartIndex!;
    final target = _bufferTarget(index);
    if (index == _liveIndex) return (ready: 0, target: target);
    final ready = math.max(0, math.min(_loadedEnd - index, target));
    return (ready: ready, target: target);
  }

  Duration get position {
    if (_sectionStarts.isEmpty) return _position;
    final start = _startOf(_activeIndex);
    final end = _activeIndex + 1 < _loadedEnd
        ? _startOf(_activeIndex + 1)
        : _duration;
    final position = start + _position;
    return _skipped + (position > end ? end : position);
  }
  Duration get duration =>
      _sectionStarts.isEmpty ? _duration : _skipped + _duration;
  String get message => _message;
  SectionState? get active =>
      _activeIndex >= 0 && _activeIndex < _sections.length
          ? _sections[_activeIndex]
          : null;

  void setDocument(
    String title,
    String text, {
    DocumentPart? part,
    List<DocumentPart>? documentParts,
  }) {
    unawaited(_cancelPlayback());
    _documentParts =
        documentParts ??
        (this.text == text && _documentParts.contains(part)
            ? _documentParts
            : const []);
    this.title = title;
    this.text = text;
    _documentPart = part;
    _sections = _splitCurrentDocument();
    _documentSectionCount = _sections.length;
    _activeIndex = _sections.isEmpty ? -1 : 0;
    _isPlaying = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _message = '';
    notifyListeners();
    unawaited(_restoreGeneratedSections());
  }

  /// How far playback is through the whole document, from 0 to 1, or null when
  /// none of its audio is loaded.
  double? get documentProgress {
    if (_sectionStarts.isEmpty || !hasDocumentForPlayer || text.isEmpty) {
      return null;
    }
    if (!_isPlaying &&
        !_isPreparing &&
        _activeIndex == _documentSectionCount - 1 &&
        position >= duration &&
        nextDocumentPart == null) {
      return 1;
    }
    var before = 0;
    var total = 0;
    for (var index = 0; index < _documentSectionCount; index++) {
      final length = _sections[index].text.length;
      if (index < _activeIndex) before += length;
      total += length;
    }
    final start = _documentPart?.start ?? 0;
    final end = _documentPart?.end ?? text.length;
    return (start + (end - start) * before / total) / text.length;
  }

  /// Selects the place saved by [documentProgress], so the next play starts
  /// there.
  void restoreProgress(double progress) {
    if (progress <= 0 || progress >= 1 || playbackTitle != null) return;
    // Half a character absorbs the rounding of a saved fraction.
    final at = progress * text.length + 0.5;
    if (_documentPart != null && _documentParts.isNotEmpty) {
      final part = _documentParts.lastWhere(
        (part) => part.start <= at,
        orElse: () => _documentParts.first,
      );
      if (part != _documentPart) {
        setDocument(title, text, part: part, documentParts: _documentParts);
      }
    }
    final sections = _sections;
    final count = _documentSectionCount;
    final start = _documentPart?.start ?? 0;
    final end = _documentPart?.end ?? text.length;
    final total = sections
        .take(count)
        .fold(0, (sum, section) => sum + section.text.length);
    var left = (at - start) * total / (end - start);
    var target = 0;
    while (target < count - 1 && left >= sections[target].text.length) {
      left -= sections[target].text.length;
      target++;
    }
    _activeIndex = count == 0 ? -1 : target;
    notifyListeners();
  }

  DocumentPart? get nextDocumentPart {
    final current = _documentPart;
    if (current == null) return null;
    final index = _documentParts.indexOf(current);
    if (index < 0 || index + 1 >= _documentParts.length) return null;
    return _documentParts[index + 1];
  }

  bool _advanceDocumentPart() {
    final next = nextDocumentPart;
    if (next == null) return false;

    if (_isPreparing) _audioCacheRevision++;
    _documentPart = next;
    _sections = _splitCurrentDocument();
    _documentSectionCount = _sections.length;
    unawaited(_prepareDocument(0, saveToHistory: false));
    return true;
  }

  List<SectionState> _splitCurrentDocument() {
    final part = _documentPart;
    return splitDocument(
      part == null ? text : text.substring(part.start, part.end),
    );
  }

  static final _paragraphBreak = RegExp(r'\n(?:[^\S\n]*\n)+');
  static final _punctuationSpace = RegExp(r'[^\S\n]+(?=[,.!?…;:])');
  static final _sentenceEnd = RegExp(r'''([.!?…]+)(["'”’»\)\]]*)\s+''');
  static final _titleBeforeName = RegExp(
    r'\b(?:Mr|Mrs|Ms|Miss|Dr|Prof|Rev|St|Gen|Col|Capt|Lt)$',
    caseSensitive: false,
  );
  static final _initial = RegExp(r'\b[A-HJ-Z]$');
  static final _lowercase = RegExp(r'\p{Ll}', unicode: true);
  static final _abbreviation = RegExp(
    r'\b(?:e\.g|i\.e|etc|Esq)$',
    caseSensitive: false,
  );

  static Iterable<String> _sentences(String line) sync* {
    final text = line.replaceAll(_punctuationSpace, '').trim();
    var start = 0;
    for (final match in _sentenceEnd.allMatches(text)) {
      final suffix = match[2]!;
      final before = text.substring(start, match.start);
      final lowerFollows = _lowercase.matchAsPrefix(text, match.end) != null;
      if (suffix.isEmpty &&
          match[1] == '.' &&
          (_titleBeforeName.hasMatch(before) ||
              _initial.hasMatch(before) ||
              lowerFollows && _abbreviation.hasMatch(before))) {
        continue;
      }
      // A quoted question followed by a dialogue tag is one sentence.
      if (suffix.isNotEmpty && lowerFollows) continue;
      yield text.substring(start, match.end).trimRight();
      start = match.end;
    }
    if (start < text.length) yield text.substring(start);
  }

  static List<SectionState> splitDocument(String text) {
    final normalized = text.replaceAll(RegExp(r'\r\n?'), '\n');
    final paragraphs = normalized.trim().split(_paragraphBreak);
    return [
      for (final (paragraph, content) in paragraphs.indexed)
        for (final (line, sentence) in content
            .split('\n')
            .expand(_sentences)
            .indexed)
          SectionState(text: sentence, paragraph: paragraph + 1, line: line + 1),
    ];
  }

  DocumentAudioProgress get documentAudioProgress =>
      sectionAudioProgress(_sections.take(_documentSectionCount));

  static DocumentAudioProgress sectionAudioProgress(
    Iterable<SectionState> sections,
  ) {
    var finished = 0;
    var total = 0;
    for (final section in sections) {
      total++;
      if (_sectionReady(section)) finished++;
    }
    return (finished: finished, total: total);
  }

  DocumentAudioState? activeDocumentAudio(String title, String text) {
    if (_documentPart != null || this.title != title || this.text != text) {
      return null;
    }
    final sections = _sections.take(_documentSectionCount);
    final state = documentAudioProgress.state;
    if (state == DocumentAudioState.ready) {
      return DocumentAudioState.ready;
    }
    if (sections.any((s) => s.state == 'generating')) {
      return DocumentAudioState.generating;
    }
    if (_isPreparing) return DocumentAudioState.queued;
    return state;
  }

  Object get documentAudioProfile => (
    readerEngine,
    _synthesisSpeed,
    _synthesisVoiceId,
    voiceName,
    _language,
    _audioCacheRevision,
  );

  Future<void> clearGeneratedAudio(Future<void> Function() clear) async {
    if (_isClearingAudio || _isExporting) {
      throw StateError('An audio operation is already in progress');
    }
    _isClearingAudio = true;
    try {
      final stopped = _cancelPlayback();
      _sections = _splitCurrentDocument();
      _documentSectionCount = _sections.length;
      _activeIndex = _sections.isEmpty ? -1 : 0;
      _position = Duration.zero;
      _duration = Duration.zero;
      _message = '';
      notifyListeners();
      await stopped;
      await clear();
    } finally {
      _isClearingAudio = false;
      _audioCacheRevision++;
      notifyListeners();
      unawaited(_restoreGeneratedSections());
    }
  }

  Future<AudioAsset?> Function(String)? _cachedAudioLookup() {
    final cache = synthesis;
    if (cache is! CachedSynthesisClient) return null;
    final speed = _synthesisSpeed;
    final id = _synthesisVoiceId;
    final name = voiceName.isEmpty ? null : voiceName;
    final language = _language;
    return (text) => cache.lookupCached(
      text,
      speed: speed,
      voiceId: id,
      voiceName: name,
      language: language,
    );
  }

  Future<DocumentAudioProgress> cachedDocumentAudioProgress(String text) async =>
      sectionAudioProgress(await cachedPreviewSections(splitDocument(text)));

  Future<List<SectionState>> cachedPreviewSections(
    List<SectionState> sections,
  ) async {
    final lookup = _cachedAudioLookup();
    if (lookup == null) return sections;
    final resolved = <SectionState>[];
    for (final section in sections) {
      final asset = await lookup(section.text);
      resolved.add(asset == null ? section : _readySection(section, asset));
    }
    return resolved;
  }

  /// A speed or voice change makes existing audio stale: the next play must
  /// regenerate it with the new settings, from the same sentence.
  void _invalidateAudio() {
    unawaited(_cancelPlayback());
    _sections = _sections
        .map((s) => s.copyWith(state: 'idle', audioPath: '', duration: 0))
        .toList();
    if (!hasDocumentForPlayer) _activeIndex = _sections.isEmpty ? -1 : 0;
    _isPlaying = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    notifyListeners();
    unawaited(_restoreGeneratedSections());
  }

  Future<void> _restoreGeneratedSections() async {
    if (_isClearingAudio) return;
    final lookup = _cachedAudioLookup();
    if (lookup == null) return;
    final sections = _sections;
    var changed = false;
    for (var index = 0; index < _documentSectionCount; index++) {
      final section = sections[index];
      if (section.state != 'idle') continue;
      final asset = await lookup(section.text);
      if (!identical(sections, _sections)) return;
      if (asset != null && identical(sections[index], section)) {
        sections[index] = _readySection(section, asset);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  SectionState _readySection(SectionState section, AudioAsset asset) =>
      section.copyWith(
        state: 'ready',
        audioPath: asset.localPath,
        duration: asset.duration,
      );

  void setSpeed(double value) {
    if (speed == value) return;
    speed = value;
    final applySpeed = _localSpeed;
    if (applySpeed == null) {
      _invalidateAudio();
    } else {
      unawaited(applySpeed(value));
      if (_paragraphPauseSeconds != 0) {
        _rebuildParagraphPlaylist();
      } else {
        notifyListeners();
      }
    }
  }

  void setParagraphPause(int seconds) {
    if (!paragraphPauseOptions.contains(seconds) ||
        _paragraphPauseSeconds == seconds) {
      return;
    }
    _paragraphPauseSeconds = seconds;
    _rebuildParagraphPlaylist();
  }

  void _rebuildParagraphPlaylist() {
    if ((!_isPreparing && _sectionStarts.isEmpty) ||
        _sections.first.paragraph == _sections[_documentSectionCount - 1].paragraph) {
      notifyListeners();
      return;
    }
    final place = _activeIndex;
    final resume = _isPlaying;
    final stopped = stop();
    final request = _playRequest;
    _activeIndex = place;
    notifyListeners();
    if (!resume) return;
    unawaited(stopped.then((_) async {
      if (request == _playRequest) await playDocument(startAt: place);
    }));
  }

  Future<void> switchReaderEngine(ReaderEngine engine, {bool force = false}) async {
    final load = loadReaderEngine;
    if (load == null || (!force && _readerEngine == engine) || _isSwitchingEngine) return;
    await _changeReaderEngine(engine, () => load(engine));
  }

  Future<void> clearReaderEngine(Future<void> Function() clear) =>
      _changeReaderEngine(null, clear);

  Future<void> _changeReaderEngine(
    ReaderEngine? engine,
    Future<void> Function() change,
  ) async {
    _isSwitchingEngine = true;
    _cancelTurboTransport?.call();
    notifyListeners();
    try {
      await change();
      _readerEngine = engine;
      voiceId = '';
      voiceName = engine?.isVieNeu == true ? 'Ngọc Huyền' : '';
      _voiceAvatarFile = null;
      _voiceAvatarAsset = null;
      _message = '';
      _invalidateAudio();
      await setPlaybackSpeed?.call(_localSpeed == null ? 1.0 : speed);
    } finally {
      _isSwitchingEngine = false;
      notifyListeners();
    }
  }

  void setVoice({
    required String id,
    required String name,
    File? avatarFile,
    String? avatarAsset,
  }) {
    final voiceChanged = voiceId != id || voiceName != name;
    if (!voiceChanged &&
        _voiceAvatarFile?.path == avatarFile?.path &&
        _voiceAvatarAsset == avatarAsset) {
      return;
    }
    voiceId = id;
    voiceName = name;
    _voiceAvatarFile = avatarFile;
    _voiceAvatarAsset = avatarAsset;
    if (voiceChanged) {
      _invalidateAudio();
    } else {
      notifyListeners();
    }
  }

  Future<void> generateSection(int index) =>
      _generateSection(index, select: true);

  Future<void> _generateSection(int index, {required bool select}) async {
    if (_isClearingAudio ||
        _isSwitchingEngine ||
        index < 0 ||
        index >= _sections.length) {
      return;
    }
    final sections = _sections;
    final current = sections[index];
    if (current.state == 'ready' && current.audioPath.isNotEmpty) return;
    _sections[index] = current.copyWith(state: 'generating');
    notifyListeners();
    try {
      final asset = await synthesis.generate(
        current.text,
        speed: _synthesisSpeed,
        voiceId: _synthesisVoiceId,
        voiceName: voiceName.isEmpty ? null : voiceName,
        language: _language,
      );
      if (!identical(sections, _sections)) return;
      sections[index] = _readySection(current, asset);
      if (select && _sectionStarts.isEmpty && !_isPreparing) {
        _activeIndex = index;
        _duration = Duration(milliseconds: (asset.duration * 1000).round());
      }
      _message = '';
    } catch (e) {
      if (!identical(sections, _sections)) return;
      sections[index] = current.copyWith(state: 'error');
      _message = '$e';
    }
    notifyListeners();
  }

  Future<void> generateAll() async {
    for (var i = 0; !_isClearingAudio && i < _sections.length; i++) {
      await generateSection(i);
    }
  }

  Future<void> _cancelPlayback() async {
    _playRequest++;
    final hadPlayback = playbackTitle != null;
    if (_documentPart != null && _isPreparing) _audioCacheRevision++;
    _sectionStarts = const [];
    _firstSection = 0;
    _standaloneTitle = null;
    _requestedStartIndex = null;
    _bufferPause = null;
    _requestedStartOffset = Duration.zero;
    _cancelTurboTransport?.call();
    _cancelTurboTransport = null;
    _liveIndex = null;
    _isPreparing = false;
    _isPlaying = false;
    if (hadPlayback) await audio.stop();
  }

  Future<void> stop() async {
    final stopped = _cancelPlayback();
    if (_activeIndex >= 0 && _activeIndex < _documentSectionCount) {
      _activeIndex = 0;
    }
    _position = Duration.zero;
    _duration = Duration.zero;
    notifyListeners();
    await stopped;
  }

  Future<void> playDocument({int startAt = 0}) async {
    if (_isClearingAudio ||
        _isSwitchingEngine ||
        startAt < 0 ||
        startAt >= _documentSectionCount) {
      return;
    }
    if (_mustPrepareFrom(startAt) ||
        !_isPreparing && _loadedEnd < _documentSectionCount) {
      await _prepareDocument(startAt);
      return;
    }
    if (startAt == _loadedEnd) {
      _requestStart(startAt);
      _isPlaying = true;
      if (_sectionStarts.isNotEmpty) await audio.pause();
    } else {
      final needsResume = !_isPlaying && _requestedStartIndex == null;
      _isPlaying = true;
      await _seekLoaded(_startOf(startAt));
      if (needsResume && _isPlaying && _requestedStartIndex == null) {
        await audio.resume();
      }
    }
    notifyListeners();
  }

  /// Whether [index] is outside the playlist and is not the section being
  /// added to it now, so waiting for it would mean sitting through others.
  bool _mustPrepareFrom(int index) =>
      _sectionStarts.isEmpty && !_isPreparing ||
      index < _firstSection ||
      index > _loadedEnd;

  /// Selects a sentence and keeps playing or stays paused.
  Future<void> _moveTo(int index) async {
    if (_isClearingAudio || _isSwitchingEngine) return;
    if (_mustPrepareFrom(index) || !_isPreparing && index == _loadedEnd) {
      await _prepareDocument(index, play: _isPlaying);
    } else if (index == _loadedEnd) {
      _requestStart(index);
      if (_isPlaying && _sectionStarts.isNotEmpty) {
        _bufferPause ??= audio.pause();
      }
      notifyListeners();
    } else {
      await _seekLoaded(_startOf(index));
    }
  }

  /// Yields each section once it is ready. Sections the listener is waiting for
  /// also yield clips of [pcm] first, unless the buffer asks for whole sections.
  Stream<({int index, Uint8List? pcm})> _prepareSections(int request) async* {
    final client = synthesis;
    for (var index = _firstSection; index < _documentSectionCount; index++) {
      if (request != _playRequest || _isSwitchingEngine) return;
      final sections = _sections;
      final section = sections[index];
      if (!_usesTurboStream ||
          client is! TurboStreamingSynthesisClient ||
          section.state == 'ready') {
        await _generateSection(index, select: false);
        if (request != _playRequest || sections[index].state != 'ready') return;
        yield (index: index, pcm: null);
        continue;
      }

      final generating = section.copyWith(state: 'generating');
      sections[index] = generating;
      notifyListeners();
      final stream = client.streamTurboSection(
        section.text,
        voiceId: _synthesisVoiceId,
        voiceName: voiceName.isEmpty ? null : voiceName,
      );
      _cancelTurboTransport = stream.cancel;
      // A failure can arrive while clips are still queued; it is awaited below.
      stream.audio.ignore();
      try {
        final ahead = index - (_requestedStartIndex ?? _activeIndex);
        if (_bufferSize == 1 && (ahead == 0 || ahead == 1)) {
          final pending = BytesBuilder(copy: false);
          var started = false;
          await for (final pcm in stream.live) {
            // Hold a clip until more audio follows, so the last is never empty.
            if (pending.length >= _liveClipBytes) {
              started = true;
              yield (index: index, pcm: pending.takeBytes());
              if (request != _playRequest || _isSwitchingEngine) return;
            }
            pending.add(pcm);
          }
          if (started) yield (index: index, pcm: pending.takeBytes());
        }
        final asset = await stream.audio;
        if (request != _playRequest || _isSwitchingEngine) return;
        sections[index] = _readySection(generating, asset);
        yield (index: index, pcm: null);
      } catch (_) {
        if (request == _playRequest && !_isSwitchingEngine) {
          sections[index] = generating.copyWith(state: 'error');
        }
        rethrow;
      } finally {
        if (identical(_cancelTurboTransport, stream.cancel)) {
          _cancelTurboTransport = null;
        }
        if (identical(sections[index], generating)) {
          sections[index] = generating.copyWith(state: 'idle');
        }
      }
    }
  }

  Future<void> _prepareDocument(
    int startAt, {
    bool saveToHistory = true,
    bool play = true,
  }) async {
    final request = ++_playRequest;
    final hadPlayback = _standaloneTitle != null || _sectionStarts.isNotEmpty;
    _cancelTurboTransport?.call();
    _cancelTurboTransport = null;
    _bufferPause = null;
    _firstSection = startAt;
    // Audio that is already there costs nothing to include.
    while (_firstSection > 0 && _sectionReady(_sections[_firstSection - 1])) {
      _firstSection--;
    }
    _estimateSkipped();
    _standaloneTitle = null;
    _liveIndex = null;
    _liveResumeAt = Duration.zero;
    _isPreparing = true;
    _isPlaying = play;
    _requestStart(startAt);
    _activeIndex = startAt;
    _sectionStarts = const [];
    _position = Duration.zero;
    _duration = Duration.zero;
    _message = '';
    notifyListeners();

    try {
      final savedTitle = title;
      final savedText = text;
      if (hadPlayback) await audio.stop();
      if (request != _playRequest) return;
      if (saveToHistory) {
        try {
          await saveDocument(savedTitle, savedText);
        } catch (e) {
          debugPrint('Saving reading history failed: $e');
        }
      }
      final starts = <Duration>[];
      final playlist = <PlaylistSection>[];
      // The player rate also stretches silence, so compensate for it here.
      final pause = Duration(
        milliseconds: (_paragraphPauseSeconds * 1000 * playbackRate).round(),
      );
      var total = Duration.zero;
      await for (final (:index, :pcm) in _prepareSections(request)) {
        if (request != _playRequest || _isSwitchingEngine) return;
        final section = _sections[index];
        final start = total;
        final joined = _liveIndex == index;
        final offset = joined ? _liveClipEnds.last : Duration.zero;
        final path = pcm == null
            ? section.audioPath
            : await audio.saveClip(pcm);
        if (request != _playRequest) return;
        final speechDuration = pcm != null
            ? Duration(
                microseconds:
                    pcm.length *
                    Duration.microsecondsPerSecond ~/
                    _liveBytesPerSecond,
              )
            : joined
            ? Duration.zero // Its clips are already in the playlist.
            : Duration(milliseconds: (section.duration * 1000).round());
        final next = index + 1;
        final pauseAfter =
            pcm == null &&
                next < _documentSectionCount &&
                _sections[next].paragraph != section.paragraph
            ? pause
            : Duration.zero;
        final clip = PlaylistSection(
          path,
          speechDuration,
          pauseAfter,
          offset: offset,
        );
        total += speechDuration + pauseAfter;
        if (pcm == null) {
          _liveIndex = null;
        } else {
          if (!joined) _liveClipEnds = [];
          _liveClipEnds.add(offset + speechDuration);
          _liveIndex = index;
        }

        if (_sectionStarts.isEmpty) {
          if (!joined) starts.add(start);
          playlist.add(clip);
          final target = _requestedStartIndex!;
          if (target > index) continue;
          _sectionStarts = starts;
          _duration = total;
          _activeIndex = target;
          final startPlaying = _isPlaying && _hasPlaybackBuffer(target);
          if (startPlaying) _requestedStartIndex = null;
          await audio.playPlaylist(
            playlist,
            startIndex: target - _firstSection,
            startPlaying: startPlaying,
          );
          if (request != _playRequest) return;
        } else {
          if (!joined || speechDuration + pauseAfter > Duration.zero) {
            await audio.appendToPlaylist(clip);
            if (request != _playRequest) return;
          }
          if (!joined) starts.add(start);
        }

        _duration = total;
        await _startRequestedSection();
        if (request != _playRequest) return;
        notifyListeners();
      }
      _isPreparing = false;
      await _startRequestedSection();
      // Export needs the skipped sections too; nobody is waiting for them.
      for (var index = 0; index < _firstSection; index++) {
        if (request != _playRequest) return;
        await _generateSection(index, select: false);
      }
    } catch (e) {
      if (request == _playRequest) _message = '$e';
    } finally {
      if (request == _playRequest) {
        _liveIndex = null;
        _isPreparing = false;
        if (_documentPart != null) _audioCacheRevision++;
        if (_sectionStarts.isEmpty ||
            _requestedStartIndex != null && _isPlaying) {
          _requestedStartIndex = null;
          _isPlaying = false;
          await audio.pause();
        }
        if (request == _playRequest) notifyListeners();
      }
    }
  }

  int _bufferTarget(int index) =>
      math.min(_bufferSize, _documentSectionCount - index);

  bool _hasPlaybackBuffer(int index) =>
      index >= _firstSection &&
      index < _loadedEnd &&
      _loadedEnd - index >= _bufferTarget(index) &&
      (index != _liveIndex || _duration >= _liveResumeAt);

  /// The player caught up with generation in the middle of a section.
  void _waitForLiveAudio() {
    if (_requestedStartIndex == null) {
      // Resume at the end of the last clip heard. A clip appended just now is
      // unheard, and the reported position can lag slightly behind the end.
      _requestStart(
        _activeIndex,
        _liveClipEnds.reduce(
          (a, b) => (a - _position).abs() <= (b - _position).abs() ? a : b,
        ),
      );
    }
    _liveResumeAt = _duration + _liveRefill * playbackRate;
    _bufferPause ??= audio.pause();
    notifyListeners();
  }

  void _requestStart(int index, [Duration offset = Duration.zero]) {
    _requestedStartIndex = index;
    _requestedStartOffset = offset;
  }

  void _bufferChanged() {
    unawaited(_startRequestedSection());
    notifyListeners();
  }

  Future<void> _startRequestedSection() async {
    final index = _requestedStartIndex;
    if (!_isPlaying || index == null || !_hasPlaybackBuffer(index)) return;
    await _seekLoaded(_startOf(index) + _requestedStartOffset);
  }

  Future<void> selectSection(int index) => index < _documentSectionCount
      ? playDocument(startAt: index)
      : playSection(index);

  Future<void> playSection(int index) async {
    if (_isClearingAudio || index < 0 || index >= _sections.length) return;
    final stopped = _cancelPlayback();
    final request = _playRequest;
    await stopped;
    if (request != _playRequest) return;
    await generateSection(index);
    if (request != _playRequest || index >= _sections.length) return;
    final section = _sections[index];
    if (section.state != 'ready' || section.audioPath.isEmpty) return;
    _activeIndex = index;
    _duration = Duration(milliseconds: (section.duration * 1000).round());
    _position = Duration.zero;
    await _playStandalone(
      section.audioPath, _mediaTitle(title, section.text), request,
    );
  }

  Future<void> _playStandalone(String path, String title, int request) async {
    _standaloneTitle = title;
    try {
      await audio.play(path);
      if (request != _playRequest) return;
      final loadedDuration = await audio.duration();
      if (request != _playRequest) return;
      if (loadedDuration > Duration.zero) _duration = loadedDuration;
      _isPlaying = true;
    } catch (error) {
      if (request != _playRequest) return;
      _standaloneTitle = null;
      _message = '$error';
    }
    notifyListeners();
  }

  Future<void> toggle() => _isPlaying ? pause() : resume();

  static const sleepMinuteOptions = [10, 20, 30, 45, 60];
  Timer? _sleepTimer;
  int _sleepMinutes = 0;
  bool _sleepAtPartEnd = false;

  /// Whole minutes until playback pauses, or null without a timer.
  int? get sleepMinutes => _sleepMinutes == 0 ? null : _sleepMinutes;
  bool get sleepAtPartEnd => _sleepAtPartEnd;

  /// Pauses after [minutes], or at the end of this chapter or page.
  void setSleepTimer({int minutes = 0, bool atPartEnd = false}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepMinutes = minutes;
    _sleepAtPartEnd = atPartEnd;
    if (minutes > 0) {
      _sleepTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
        _sleepMinutes--;
        if (_sleepMinutes == 0) {
          timer.cancel();
          unawaited(pause());
        }
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Future<void> pause() async {
    if (!_isPlaying) return;
    _isPlaying = false;
    notifyListeners();
    if (_sectionStarts.isNotEmpty || _standaloneTitle != null) {
      await audio.pause();
    }
  }

  Future<void> resume() async {
    if (_isPlaying || _isSwitchingEngine) return;
    if (playbackTitle == null) {
      if (_activeIndex >= 0 && _activeIndex < _documentSectionCount) {
        await playDocument(startAt: _activeIndex);
      } else if (active?.audioPath.isNotEmpty ?? false) {
        await playSection(_activeIndex);
      } else {
        _message = 'Chưa có âm thanh để phát';
        notifyListeners();
      }
      return;
    }

    final target = _requestedStartIndex ?? _activeIndex;
    if (!_isPreparing &&
        _sectionStarts.isNotEmpty &&
        !_hasPlaybackBuffer(target)) {
      await playDocument(startAt: target);
      return;
    }

    final request = _playRequest;
    _isPlaying = true;
    if (_requestedStartIndex != null) {
      await _startRequestedSection();
    } else {
      if (_duration > Duration.zero && position >= duration) {
        await seek(Duration.zero);
      }
      if (request != _playRequest || !_isPlaying) return;
      await audio.resume();
    }
    if (request == _playRequest) notifyListeners();
  }

  Future<void> next() async {
    await _step(1);
  }

  Future<void> previous() async {
    await _step(-1);
  }

  Future<void> _step(int by) async {
    final loaded = _isPreparing || _sectionStarts.isNotEmpty;
    final count = loaded ? _documentSectionCount : _sections.length;
    if (count == 0) return;
    final index = (_requestedStartIndex ?? _activeIndex) + by;
    // Before the first sentence is its start; after the last there is nothing.
    if (index >= count) return;
    final target = math.max(0, index);
    await (loaded ? _moveTo(target) : selectSection(target));
  }

  Future<void> seek(Duration to) async {
    if (_sectionStarts.isEmpty) {
      if (!_isPreparing) await _seekLoaded(to);
      return;
    }
    if (to >= _skipped) return _seekLoaded(to - _skipped);
    await _moveTo(
      math.max(0, _skippedStarts.lastIndexWhere((start) => start <= to)),
    );
  }

  void _estimateSkipped() {
    var seconds = 0.0;
    var characters = 0;
    for (final section in _sections.where(_sectionReady)) {
      seconds += section.duration;
      characters += section.text.length;
    }
    // About fifteen characters a second until some audio has been generated.
    final pace = seconds > 0 ? seconds / characters : 1 / 15;
    _skippedStarts = [];
    _skipped = Duration.zero;
    for (final section in _sections.take(_firstSection)) {
      _skippedStarts.add(_skipped);
      _skipped += Duration(
        milliseconds:
            ((_sectionReady(section)
                        ? section.duration
                        : section.text.length * pace) *
                    1000)
                .round(),
      );
    }
  }

  /// Seeks to a position counted from the start of the playlist.
  Future<void> _seekLoaded(Duration to) async {
    final request = _playRequest;
    final clamped = to < Duration.zero
        ? Duration.zero
        : to > _duration
        ? _duration
        : to;
    final track = _sectionStarts.lastIndexWhere((start) => start <= clamped);
    final index = _firstSection + track;
    if (track >= 0 && !_hasPlaybackBuffer(index)) {
      _requestStart(index, clamped - _sectionStarts[track]);
      if (_isPlaying) _bufferPause ??= audio.pause();
      notifyListeners();
      return;
    }

    final resume = _requestedStartIndex != null && _isPlaying;
    _requestedStartIndex = null;
    final pause = _bufferPause;
    if (pause != null) {
      await pause;
      if (request != _playRequest) return;
      if (identical(pause, _bufferPause)) _bufferPause = null;
    }
    if (_sectionStarts.isEmpty) {
      _position = clamped;
      await audio.seek(clamped);
    } else {
      final withinSection = clamped - _sectionStarts[track];
      _activeIndex = index;
      _position = withinSection;
      await audio.seekInPlaylist(track, withinSection);
    }
    if (request != _playRequest) return;
    if (resume && _isPlaying && _requestedStartIndex == null) {
      await audio.resume();
    }
    if (request == _playRequest) notifyListeners();
  }

  Future<void> saveDocument(
    String title,
    String text, {
    ({String title, String text})? previous,
  }) => _historyStore.saveDocument(title: title, text: text, previous: previous);

  Future<void> refreshHistory() async {
    try {
      _history = await _historyStore.list();
      _message = '';
    } catch (e) {
      _message = '$e';
    }
    notifyListeners();
  }

  Future<void> clearHistory() async {
    try {
      await _historyStore.clear();
      await refreshHistory();
    } catch (e) {
      _message = '$e';
      notifyListeners();
    }
  }

  void restoreHistory(HistoryItem item) => setDocument(item.title, item.text);

  Future<void> playHistory(HistoryItem item) async {
    if (_isClearingAudio) return;
    final stopped = _cancelPlayback();
    final request = _playRequest;
    try {
      await stopped;
      if (request != _playRequest) return;
      final path = await synthesis.fetchAudio(item.audioUrl);
      if (request != _playRequest) return;
      _sections = [
        ..._sections,
        SectionState(
          text: item.text,
          state: 'ready',
          audioPath: path,
          duration: item.duration,
        ),
      ];
      _activeIndex = _sections.length - 1;
      _duration = Duration(milliseconds: (item.duration * 1000).round());
      _position = Duration.zero;
      _message = '';
      await _playStandalone(path, _mediaTitle(item.title, item.text), request);
    } catch (e) {
      if (request != _playRequest) return;
      _message = '$e';
      notifyListeners();
    }
  }

  bool _isExporting = false;
  bool get isExporting => _isExporting;
  bool get canExport {
    if (_isExporting || _isSwitchingEngine) return false;
    if (!hasDocumentForPlayer) {
      return playbackTitle != null && (active?.audioPath.isNotEmpty ?? false);
    }
    return !_isPreparing && sectionsReady(_sections.take(_documentSectionCount));
  }

  static bool sectionsReady(Iterable<SectionState> sections) =>
      sections.isNotEmpty && sections.every(_sectionReady);

  static bool _sectionReady(SectionState section) =>
      section.state == 'ready' && section.audioPath.isNotEmpty;

  bool get canExportParagraphs =>
      _activeIndex < _documentSectionCount &&
      _documentSectionCount > 0 &&
      _sections[_documentSectionCount - 1].paragraph > _sections.first.paragraph;

  Future<bool> exportAudio({
    required bool separate,
    required AudioExportDestination destination,
  }) async {
    if (!canExport) return false;
    if (_activeIndex >= _documentSectionCount) {
      return _export((
        title: playbackTitle!,
        paragraphs: const [],
        recording: active!.audioPath,
        rate: playbackRate,
        pauseSeconds: 0,
        separate: false,
        destination: destination,
      ));
    }
    return exportDocument(
      title: playerTitle!,
      sections: _sections.take(_documentSectionCount),
      separate: separate,
      destination: destination,
    );
  }

  Future<bool> exportDocument({
    required String title,
    required Iterable<SectionState> sections,
    required bool separate,
    required AudioExportDestination destination,
  }) async {
    if (_isClearingAudio ||
        _isExporting ||
        _isSwitchingEngine ||
        !sectionsReady(sections)) {
      return false;
    }
    final paragraphs = <List<String>>[];
    for (final section in sections) {
      if (paragraphs.isEmpty || section.line == 1) paragraphs.add([]);
      paragraphs.last.add(section.audioPath);
    }
    return _export((
      title: title,
      paragraphs: paragraphs,
      recording: null,
      rate: playbackRate,
      pauseSeconds: paragraphPauseSeconds,
      separate: separate && paragraphs.length > 1,
      destination: destination,
    ));
  }

  Future<bool> _export(AudioExportRequest request) async {
    _isExporting = true;
    notifyListeners();
    try {
      return await actions.export(request);
    } finally {
      _isExporting = false;
      notifyListeners();
    }
  }

  Future<void> share() => _withAudio('Chưa có âm thanh để chia sẻ', actions.share);
  Future<void> save() => _withAudio('Chưa có âm thanh để lưu', actions.save);

  Future<void> _withAudio(
    String emptyMessage,
    Future<void> Function(String path) action,
  ) async {
    final path = active?.audioPath ?? '';
    if (path.isEmpty) {
      _message = emptyMessage;
      notifyListeners();
      return;
    }
    await action(path);
    _message = '';
    notifyListeners();
  }
}
