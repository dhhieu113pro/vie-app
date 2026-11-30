import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/screens/create_voice_screen.dart';
import 'package:vie_app/screens/record_voice_screen.dart';
import 'package:vie_app/screens/voice_clone_screen.dart';
import 'package:vie_app/screens/voice_list_screen.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/voice_clone.dart';

import 'support/fakes.dart';

Widget _wrap(Widget child, {ThemeData? theme}) => MaterialApp(
  theme: theme,
  home: Scaffold(body: child),
);

void main() {
  const locale = Locale('vi');

  testWidgets('voice picker shows the engine catalog and selects stable IDs', (
    tester,
  ) async {
    String? id;
    await tester.pumpWidget(
      _wrap(
        VoiceListScreen(
          locale: locale,
          loadVoices: () async => const [
            VoiceOption(id: 'quoc-tuan-a', name: 'Quốc Tuấn'),
            VoiceOption(id: 'quoc-tuan-b', name: 'Quốc Tuấn'),
            VoiceOption(id: 'ngoc_huyen', name: 'Ngọc Huyền'),
          ],
          selectedVoiceId: 'quoc-tuan-b',
          onSelectVoice: (voice) => id = voice.id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('3 giọng đã cài đặt'), findsOneWidget);
    expect(find.text('Quốc Tuấn'), findsNWidgets(2));
    final selected = find.byKey(const Key('voice-row-quoc-tuan-b'));
    expect(tester.widget<ListTile>(selected).selected, isTrue);
    expect(find.byKey(const Key('voice-list-back')), findsOneWidget);

    await tester.tap(find.byKey(const Key('voice-search-tab')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('voice-search')), 'ngoc_huyen');
    await tester.pumpAndSettle();
    expect(find.text('Quốc Tuấn'), findsNothing);
    await tester.tap(find.text('Ngọc Huyền'));
    await tester.pumpAndSettle();
    expect(id, isNull);
    await tester.tap(find.byKey(const Key('voice-select')));
    expect(id, 'ngoc_huyen');
  });

  testWidgets('voice picker retries when the engine is unavailable', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _wrap(
        VoiceListScreen(
          locale: locale,
          loadVoices: () async {
            if (++calls == 1) throw StateError('offline');
            return const [VoiceOption(id: 'ngoc_huyen', name: 'Ngọc Huyền')];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Không tải được danh sách giọng đọc'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('1 giọng đã cài đặt'), findsOneWidget);
    expect(find.text('Ngọc Huyền'), findsOneWidget);
  });

  testWidgets('voice clone shows saved voices and selects by stable ID', (
    tester,
  ) async {
    final client = FakeVoiceClones()
      ..saved.add(
        const SavedVoice('vtts-abc', 'Giọng của Lan', VoiceCloneClient.turbo),
      );
    SavedVoice? selected;
    await tester.pumpWidget(
      _wrap(
        VoiceCloneScreen(
          locale: locale,
          client: client,
          onSelect: (voice) => selected = voice,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Minh Quân'), findsNothing);
    expect(find.text('Giọng của Lan'), findsOneWidget);
    await tester.tap(find.text('Giọng của Lan'));
    expect(selected?.id, 'vtts-abc');
  });

  testWidgets('Kokoro shows real saved voices with cloning disabled', (
    tester,
  ) async {
    final client = FakeVoiceClones()..model = 'kokoro';
    await tester.pumpWidget(
      _wrap(VoiceCloneScreen(locale: locale, client: client)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chưa có giọng đã tạo.'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).enabled,
      isFalse,
    );
  });

  testWidgets('record and WAV are direct actions with shared validation', (
    tester,
  ) async {
    final client = FakeVoiceClones();
    final picker = _TestWavPicker();
    final originalPicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = originalPicker);
    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CreateVoiceScreen(
                  locale: locale,
                  client: client,
                  model: VoiceCloneClient.turbo,
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final record = find.byKey(const Key('voice-create-record'));
    final upload = find.byKey(const Key('voice-create-upload'));

    expect(tester.widget<FilledButton>(record).enabled, isTrue);
    expect(tester.widget<OutlinedButton>(upload).enabled, isTrue);
    await tester.tap(record);
    await tester.pumpAndSettle();
    expect(find.text('Nhập tên giọng.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Giọng thử');
    await tester.tap(upload);
    await tester.pumpAndSettle();
    expect(picker.requests, 0);
    await tester.tap(find.byKey(const Key('voice-create-consent')));
    await tester.pump();

    await tester.tap(record);
    await tester.pumpAndSettle();
    expect(find.byType(RecordVoiceScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('record-close')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'Giọng thử',
    );

    await tester.tap(upload);
    await tester.pumpAndSettle();
    expect(picker.requests, 1);
    expect(client.saved, isEmpty);
    expect(find.byType(CreateVoiceScreen), findsOneWidget);

    picker.file = _TestWav();
    await tester.tap(upload);
    await tester.pumpAndSettle();
    expect(picker.requests, 2);
    expect(client.saved.single.name, 'Giọng thử');
    expect(find.byType(CreateVoiceScreen), findsNothing);
  });

  testWidgets('record tap requests the mic and denial can recover', (
    tester,
  ) async {
    const recorder = MethodChannel('vieneu/recording');
    const settings = MethodChannel('vieneu/notifications');
    final messenger = tester.binding.defaultBinaryMessenger;
    final firstRequest = Completer<bool>();
    final calls = <String>[];
    messenger.setMockMethodCallHandler(recorder, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'start' => calls.length == 1 ? firstRequest.future : true,
        'cancel' => null,
        _ => throw UnsupportedError(call.method),
      };
    });
    messenger.setMockMethodCallHandler(settings, (call) async {
      expect(call.method, 'openAppSettings');
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(recorder, null));
    addTearDown(() => messenger.setMockMethodCallHandler(settings, null));

    await tester.pumpWidget(_wrap(const RecordVoiceScreen(locale: locale)));
    final toggle = find.byKey(const Key('record-toggle'));
    expect(calls, isEmpty);
    await tester.tap(toggle);
    await tester.pump();
    expect(calls, ['start']);
    expect(tester.widget<FilledButton>(toggle).enabled, isFalse);

    firstRequest.complete(false);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(toggle).enabled, isTrue);
    await tester.tap(find.byKey(const Key('record-open-settings')));
    await tester.pumpAndSettle();
    expect(calls, ['start', 'openAppSettings']);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Dừng thu'), findsOneWidget);
    expect(find.byKey(const Key('record-open-settings')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(calls, ['start', 'openAppSettings', 'start', 'cancel']);
  });

  testWidgets('record voice can swap prompts and cannot save without audio', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const RecordVoiceScreen(locale: locale)));
    final sample = find.textContaining('Mỗi sớm mai thức dậy');
    expect(sample, findsOneWidget);
    await tester.tap(find.text('Đổi câu'));
    await tester.pump();
    expect(sample, findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Hoàn tất bản thu'),
          )
          .enabled,
      isFalse,
    );
  });

  testWidgets('voice screens fit 320px', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    for (final widget in <Widget>[
      const VoiceListScreen(locale: locale),
      VoiceCloneScreen(locale: locale, client: FakeVoiceClones()),
      CreateVoiceScreen(
        locale: locale,
        client: FakeVoiceClones(),
        model: VoiceCloneClient.turbo,
      ),
      const RecordVoiceScreen(locale: locale),
    ]) {
      await tester.pumpWidget(_wrap(widget));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$widget overflowed');
    }
  });
}

class _TestWavPicker extends FilePickerPlatform {
  int requests = 0;
  PlatformFile? file;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    expect(type, FileType.custom);
    expect(allowedExtensions, ['wav']);
    requests++;
    return file;
  }
}

final class _TestWav extends PlatformFile {
  @override
  Uri get uri => Uri.file('/tmp/sample.wav');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
