import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class RecordVoiceScreen extends StatefulWidget {
  const RecordVoiceScreen({super.key, required this.locale});

  final Locale locale;

  @override
  State<RecordVoiceScreen> createState() => _RecordVoiceScreenState();
}

class _RecordVoiceScreenState extends State<RecordVoiceScreen> {
  static const _channel = MethodChannel('vieneu/recording');
  static const _limit = 8;
  static const _samples = [
    'Mỗi sớm mai thức dậy, tôi dành vài phút lắng nghe tiếng chim hót ngoài hiên và hít thở bầu không khí trong lành.',
    'Tiếng mưa chiều nhẹ nhàng trên mái ngói. Tôi ngồi bên cửa sổ và thấy lòng mình dịu lại giữa khoảng lặng ấy.',
  ];
  int _sample = 0;
  int _seconds = 0;
  Timer? _timer;
  final _watch = Stopwatch();
  AudioPlayer? _player;
  File? _file;
  bool _recording = false;
  bool _busy = false;
  bool _permissionDenied = false;
  String? _error;

  Future<void> _delete(File? file) async {
    if (file == null) return;
    try {
      await file.delete();
    } on FileSystemException {
      // The OS may already have removed the temporary file.
    }
  }

  Future<void> _toggle() async {
    final s = AppStrings(widget.locale);
    final stopping = _recording;
    setState(() {
      _busy = true;
      _error = null;
      _permissionDenied = false;
    });
    try {
      if (stopping) {
        _timer?.cancel();
        _watch.stop();
        final path = await _channel.invokeMethod<String>('stop');
        if (path == null) throw StateError('No recording');
        final file = File(path);
        if (!mounted) {
          await _delete(file);
          return;
        }
        if (await file.length() < 44 + 32000) {
          await _delete(file);
          throw StateError('Short recording');
        }
        if (!mounted) {
          await _delete(file);
          return;
        }
        _file = file;
      } else {
        await _player?.stop();
        await _delete(_file);
        _file = null;
        if (!mounted) return;
        final allowed = await _channel.invokeMethod<bool>('start');
        if (!mounted) return;
        if (allowed != true) {
          _permissionDenied = true;
          _error = s.recordMicDenied;
          return;
        }
        _seconds = 0;
        _watch.reset();
        _watch.start();
        _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
          final seconds = _watch.elapsed.inSeconds;
          if (seconds >= _limit) {
            unawaited(_toggle());
          } else if (seconds != _seconds) {
            setState(() => _seconds = seconds);
          }
        });
      }
      _recording = !stopping;
    } catch (_) {
      _recording = false;
      _error = stopping ? s.recordSaveFailed : s.recordMicFailed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _listen() async {
    final file = _file;
    if (file == null) return;
    final player = _player ??= AudioPlayer();
    try {
      await player.setFilePath(file.path);
      await player.play();
    } catch (_) {
      if (mounted) {
        setState(() => _error = AppStrings(widget.locale).recordPlaybackFailed);
      }
    }
  }

  Future<void> _openSettings() async {
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } on PlatformException {
      if (mounted) {
        setState(() => _error = AppStrings(widget.locale).settingsOpenFailed);
      }
    }
  }

  void _finish() {
    final file = _file;
    if (file == null) return;
    _file = null;
    Navigator.of(context).pop(file);
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_recording || _busy) {
      unawaited(
        _channel.invokeMethod<void>('cancel').catchError((Object _) {}),
      );
    }
    unawaited(_player?.dispose());
    unawaited(_delete(_file));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.locale);
    final status = _recording
        ? s.recordProgress(_seconds, _limit)
        : _busy
        ? s.recordOpeningMic
        : _file == null
        ? s.recordReady
        : s.recordSampleReady;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('record-close'),
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
        ),
        title: BrandedTitle(s.recordVoiceTitle),
          actions: const [NightReadingButton()],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _samples[_sample],
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _recording || _busy
                    ? null
                    : () => setState(
                        () => _sample = (_sample + 1) % _samples.length,
                      ),
                child: Text(s.recordChangePrompt),
              ),
            ),
            const SizedBox(height: 16),
            Center(child: Text(status)),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('record-toggle'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: _busy ? null : _toggle,
              icon: Icon(_recording ? Icons.stop : Icons.mic),
              label: Text(
                _recording
                    ? s.recordStop
                    : (_file == null ? s.recordStart : s.recordAgain),
              ),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            if (_permissionDenied)
              TextButton(
                key: const Key('record-open-settings'),
                onPressed: _openSettings,
                child: Text(s.recordOpenSettings),
              ),
            OutlinedButton.icon(
              onPressed: _busy || _file == null ? null : _listen,
              icon: const Icon(Icons.play_arrow),
              label: Text(s.recordListen),
            ),
            FilledButton(
              onPressed: _busy || _file == null ? null : _finish,
              child: Text(s.recordUseSample),
            ),
          ],
        ),
      ),
    );
  }
}
