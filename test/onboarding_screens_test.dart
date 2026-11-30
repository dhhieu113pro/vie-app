import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/screens/download_init_screen.dart';
import 'package:vieneu_app/screens/welcome_screen.dart';
import 'package:vieneu_app/services/engine_packs.dart';
import 'package:vieneu_app/services/model_download.dart';
import 'package:vieneu_app/services/playback.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

class FakeDownloadClient implements ModelDownloadClient {
  FakeDownloadClient(this.statuses);

  final List<DownloadStatus> statuses;
  int statusCalls = 0;
  int startCalls = 0;
  int cancelCalls = 0;

  @override
  Future<DownloadStatus> status() async {
    statusCalls++;
    return statuses.length > 1 ? statuses.removeAt(0) : statuses.first;
  }

  @override
  Future<void> start() async => startCalls++;

  @override
  Future<void> cancel() async => cancelCalls++;
}

void main() {
  const locale = Locale('vi');

  testWidgets('welcome shows all three pack sizes and selects one', (
    tester,
  ) async {
    EnginePack? selected;
    await tester.pumpWidget(
      _wrap(
        WelcomeScreen(
          locale: locale,
          createDownloadClient: (pack) {
            selected = pack;
            return FakeDownloadClient([const DownloadStatus(state: 'ready')]);
          },
        ),
      ),
    );
    for (final label in [
      'Kokoro',
      '315.91 MB',
      'VieNeu Turbo',
      '405.38 MB',
      'Supertonic 3',
      '372.51 MB',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    final turbo = find.byKey(const Key('welcome-engine-vieneu'));
    final kokoro = find.byKey(const Key('welcome-engine-kokoro'));
    expect(tester.getTopLeft(turbo).dy, lessThan(tester.getTopLeft(kokoro).dy));
    expect(
      tester
          .widget<RadioGroup<ReaderEngine>>(
            find.byType(RadioGroup<ReaderEngine>),
          )
          .groupValue,
      ReaderEngine.vieneu,
    );
    expect(find.text('VieNeu Nano'), findsNothing);
    await tester.ensureVisible(kokoro);
    await tester.pumpAndSettle();
    expect(kokoro.hitTestable(), findsOneWidget);
    await tester.tap(kokoro);
    await tester.pump();
    await tester.tap(find.byKey(const Key('welcome-start')));
    expect(selected?.engine, ReaderEngine.kokoro);
  });

  testWidgets('welcome rejoins a background download without restarting it', (
    tester,
  ) async {
    const status = DownloadStatus(state: 'downloading', percent: 35);
    final client = FakeDownloadClient([status]);
    await tester.pumpWidget(
      _wrap(
        WelcomeScreen(
          locale: const Locale('en'),
          createDownloadClient: (_) => client,
          readPending: () async => (ReaderEngine.supertonic, status),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();

    expect(find.text('Read offline'), findsOneWidget);
    final download = find.byKey(const Key('welcome-download-status'));
    expect(
      find.descendant(of: download, matching: find.text('Supertonic 3')),
      findsOneWidget,
    );
    expect(find.textContaining('35%'), findsOneWidget);
    expect(client.startCalls, 0);
  });

  testWidgets('download starts at zero with the selected pack total', (
    tester,
  ) async {
    var cancelled = false;
    await tester.pumpWidget(
      _wrap(
        DownloadInitScreen(
          locale: locale,
          pack: EnginePack.forEngine(ReaderEngine.vieneu),
          onCancel: () => cancelled = true,
        ),
      ),
    );
    expect(find.text('VieNeu Turbo'), findsOneWidget);
    expect(find.text('0% · 0.00 / 405.38 MB'), findsOneWidget);
    await tester.tap(find.byKey(const Key('download-cancel')));
    await tester.pump();
    expect(cancelled, isTrue);
  });

  testWidgets('download screen follows engine status', (tester) async {
    final fake = FakeDownloadClient([
      DownloadStatus(
        state: 'downloading',
        percent: 68,
        doneBytes: 33000000,
        totalBytes: 48500000,
        currentFile: 'vieneu_backbone_shared.data',
        message: 'Đang tải Supertonic 3',
      ),
    ]);
    await tester.pumpWidget(
      _wrap(DownloadInitScreen(locale: locale, client: fake)),
    );
    await tester.pump();
    expect(find.text('68% · 33.00 / 48.50 MB'), findsOneWidget);
    expect(find.text('vieneu_backbone_shared.data'), findsOneWidget);
    expect(fake.startCalls, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(fake.statusCalls, greaterThanOrEqualTo(2));
  });

  testWidgets('hosted downloads show compressed bytes and extraction', (
    tester,
  ) async {
    final fake = FakeDownloadClient([
      const DownloadStatus(
        state: 'downloading',
        phase: 'resuming',
        percent: 50,
        doneBytes: 100000000,
        totalBytes: 200000000,
      ),
      const DownloadStatus(
        state: 'applying',
        phase: 'extracting',
        percent: 99,
        doneBytes: 200000000,
        totalBytes: 200000000,
      ),
    ]);
    var backgrounded = false;
    await tester.pumpWidget(
      _wrap(
        DownloadInitScreen(
          locale: const Locale('en'),
          client: fake,
          pack: EnginePack.forEngine(ReaderEngine.kokoro),
          onBackground: () => backgrounded = true,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Resuming from saved progress'), findsOneWidget);
    expect(find.text('50% · 100.00 / 200.00 MB'), findsOneWidget);
    await tester.tap(find.text('Continue in background'));
    expect(backgrounded, isTrue);
    expect(fake.cancelCalls, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Extracting and installing…'), findsOneWidget);
  });

  testWidgets('download screen completes and cancels', (tester) async {
    var done = false;
    final ready = FakeDownloadClient([
      const DownloadStatus(state: 'ready', percent: 100, message: 'Xong'),
    ]);
    await tester.pumpWidget(
      _wrap(
        DownloadInitScreen(
          locale: locale,
          client: ready,
          onDone: () => done = true,
        ),
      ),
    );
    await tester.pump();
    expect(done, isTrue);

    var cancelled = false;
    final cancelClient = FakeDownloadClient([
      const DownloadStatus(state: 'downloading', percent: 10),
    ]);
    await tester.pumpWidget(
      _wrap(
        DownloadInitScreen(
          locale: locale,
          client: cancelClient,
          onCancel: () => cancelled = true,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('download-cancel')));
    await tester.pump();
    expect(cancelClient.cancelCalls, 1);
    expect(cancelled, isTrue);
  });

  testWidgets('download screen shows engine error and retries', (tester) async {
    final fake = FakeDownloadClient([
      const DownloadStatus(
        state: 'error',
        message: 'Không đọc được tiến trình tải.',
      ),
      const DownloadStatus(state: 'downloading', percent: 12),
    ]);
    await tester.pumpWidget(
      _wrap(DownloadInitScreen(locale: locale, client: fake)),
    );
    await tester.pump();
    expect(find.text('Không đọc được tiến trình tải.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('download-retry')));
    await tester.pump();
    expect(fake.startCalls, 2);
  });

  testWidgets('download screen shows the real file list', (tester) async {
    final fake = FakeDownloadClient([
      DownloadStatus(
        state: 'downloading',
        percent: 33,
        doneBytes: 33,
        totalBytes: 100,
        files: const [
          DownloadFileStatus(
            path: 'onnx/tts.json',
            state: 'done',
            doneBytes: 10,
            totalBytes: 10,
          ),
          DownloadFileStatus(
            path: 'onnx/vocoder.onnx',
            state: 'downloading',
            doneBytes: 23,
            totalBytes: 60,
          ),
          DownloadFileStatus(
            path: 'voice_styles/F1.json',
            state: 'pending',
            totalBytes: 30,
          ),
        ],
      ),
    ]);
    await tester.pumpWidget(
      _wrap(DownloadInitScreen(locale: locale, client: fake)),
    );
    await tester.pump();
    expect(find.text('onnx/vocoder.onnx'), findsOneWidget);
    expect(find.text('voice_styles/F1.json'), findsOneWidget);
    expect(find.text('Mô hình giọng đọc Tiếng Việt'), findsNothing);
  });

  testWidgets('onboarding screens fit 320px', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    for (final widget in <Widget>[
      const WelcomeScreen(locale: locale),
      const DownloadInitScreen(locale: locale),
    ]) {
      await tester.pumpWidget(_wrap(widget));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$widget overflowed');
    }
  });
}
