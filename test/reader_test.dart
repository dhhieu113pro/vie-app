import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/data/reader_examples.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/services/playback.dart';

import 'support/fakes.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0A1422)),
      ),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('empty reader shows playback settings without example content',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const ReaderScreen(locale: Locale('vi')),
    ));
    expect(find.text('Đọc văn bản'), findsOneWidget);
    expect(find.text('1.00x'), findsOneWidget);
    expect(find.text('Ngắt đoạn'), findsOneWidget);
    expect(find.text('1 s'), findsOneWidget);
    expect(find.text('0 ký tự'), findsOneWidget);
    expect(find.byKey(const Key('reader-examples')), findsNothing);
    expect(find.byKey(const Key('play-toggle')), findsOneWidget);
    final speed = tester.widget<DropdownButton<double>>(
      find.byType(DropdownButton<double>),
    );
    expect(
      speed.items!.map((i) => i.value).toList(),
      [0.75, 0.90, 1.0, 1.10, 1.25, 1.5, 1.75, 2.0],
    );
  });

  testWidgets('reader numbers lines and gives paragraphs different backgrounds', (
    tester,
  ) async {
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'First sentence. Second sentence.\n\nAnother paragraph.');
    addTearDown(playback.dispose);
    await tester.pumpWidget(_wrap(ReaderScreen(
      locale: const Locale('en'),
      playback: playback,
    )));

    for (final number in ['1. First sentence.', '1.1', '1.2', '2. Another paragraph.', '2.1']) {
      expect(find.text(number), findsOneWidget);
    }
    Color? paragraphColor(int number) =>
        (tester.widget<Container>(
          find.byKey(Key('reader-paragraph-$number')),
        ).decoration as BoxDecoration).color;
    expect(paragraphColor(1), isNot(paragraphColor(2)));

    await tester.tap(find.byKey(const Key('reader-paragraph-pause')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 s').last);
    await tester.pumpAndSettle();
    expect(playback.paragraphPauseSeconds, 2);
  });

  testWidgets('examples are available while creating, not while viewing', (
    tester,
  ) async {
    final examples = [
      welcomeExampleDocument(ReaderEngine.vieneu, DateTime(2026))!,
      welcomeExampleDocument(ReaderEngine.kokoro, DateTime(2026))!,
    ];
    final example = examples.first;
    await tester.pumpWidget(_wrap(ReaderScreen(
      key: const Key('view-document'),
      locale: const Locale('vi'),
      initialDraft: (title: example.title, text: example.text),
      startInViewMode: true,
      examples: examples,
    )));
    expect(find.byKey(const Key('reader-examples')), findsNothing);

    await tester.pumpWidget(_wrap(ReaderScreen(
      key: const Key('create-document'),
      locale: const Locale('vi'),
      initialDraft: (title: '', text: ''),
      examples: examples,
    )));
    await tester.tap(find.byKey(const Key('reader-examples')));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    Finder optionTitle(String title) =>
        find.descendant(of: sheet, matching: find.text(title));
    for (final option in examples) {
      expect(optionTitle(option.title), findsOneWidget);
    }
    await tester.tap(optionTitle(example.title));
    await tester.pumpAndSettle();
    final editor = tester.widget<TextField>(
      find.byKey(const Key('reader-editor')),
    );
    expect(editor.controller?.text, example.text);
  });

  testWidgets('editor copies, pastes at the selection, and clears the draft', (
    tester,
  ) async {
    String? clipboard;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      switch (call.method) {
        case 'Clipboard.setData':
          clipboard = (call.arguments as Map)['text'] as String;
          return null;
        case 'Clipboard.getData':
          return clipboard == null ? null : {'text': clipboard};
        default:
          return null;
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ));
    await tester.pumpWidget(_wrap(const ReaderScreen(
      locale: Locale('en'),
      initialDraft: (title: 'Title', text: 'First second.'),
    )));
    final body = find.byKey(const Key('reader-editor'));
    final draft = tester.widget<TextField>(body).controller!;
    final title = tester.widget<TextField>(
      find.byKey(const Key('reader-title-editor')),
    ).controller!;
    final copy = find.byKey(const Key('reader-editor-copy'));
    final paste = find.byKey(const Key('reader-editor-paste'));
    final clear = find.byKey(const Key('reader-editor-clear'));

    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(clipboard, 'First second.');

    clipboard = 'replacement';
    await tester.tap(body);
    draft.selection = const TextSelection(baseOffset: 6, extentOffset: 12);
    await tester.pump();
    await tester.tap(paste);
    await tester.pumpAndSettle();
    expect(draft.text, 'First replacement.');
    expect(draft.selection.baseOffset, 17);
    expect(find.text('18 characters'), findsOneWidget);

    clipboard = null;
    await tester.tap(paste);
    await tester.pumpAndSettle();
    expect(draft.text, 'First replacement.');

    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(draft.text, isEmpty);
    expect(title.text, 'Title');
    expect(find.text('0 characters'), findsOneWidget);
    expect(tester.widget<IconButton>(clear).onPressed, isNull);
    expect(tester.widget<IconButton>(copy).onPressed, isNull);

    clipboard = 'New draft';
    await tester.tap(paste);
    await tester.pumpAndSettle();
    expect(draft.text, 'New draft');
  });

  testWidgets('play button requests the player instead of toggling inline',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(_wrap(ReaderScreen(
      locale: const Locale('vi'),
      onOpenPlayer: () => opened++,
      initialDraft: (title: 'Doc', text: 'Document text.'),
      startInViewMode: true,
    )));
    await tester.tap(find.byKey(const Key('play-toggle')));
    await tester.pump();
    expect(opened, 1);
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('main play opens the player without waiting for audio to stop',
      (tester) async {
    var opened = false;
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: BlockingAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Đoạn một. Đoạn hai.');
    await tester.pumpWidget(_wrap(ReaderScreen(
      locale: const Locale('vi'),
      playback: playback,
      onOpenPlayer: () => opened = true,
    )));
    await tester.tap(find.byKey(const Key('play-toggle')));
    await tester.pump();
    expect(opened, isTrue);
  });

  testWidgets('reader fits a 320px screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    await tester.pumpWidget(_wrap(const ReaderScreen(locale: Locale('vi'))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('play-toggle')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('viewing a document keeps section taps passive and scrolls',
      (tester) async {
    final synthesis = FakeSynthesisClient();
    final audio = FakeAudioSink();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );
    addTearDown(playback.dispose);
    final text = [
      'Đoạn một. Đoạn hai. Đoạn ba.',
      for (var index = 0; index < 20; index++) 'Paragraph ${index + 2}.',
    ].join('\n\n');
    await tester.pumpWidget(_wrap(ReaderScreen(
      locale: const Locale('vi'),
      playback: playback,
      initialDraft: (title: 'Doc', text: text),
      startInViewMode: true,
    )));
    await tester.pumpAndSettle();

    expect(find.text('Đoạn một.'), findsOneWidget);
    expect(find.text('Đoạn hai.'), findsOneWidget);
    expect(find.text('Đoạn ba.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('section-1')));
    await tester.pumpAndSettle();
    expect(playback.text, isEmpty);
    expect(synthesis.calls, isEmpty);
    expect(audio.played, isEmpty);

    final scroll = find.byKey(const Key('reader-document-list'));
    await tester.drag(scroll, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
        greaterThan(0));
  });

  testWidgets('reader main play starts from the first section and opens the player',
      (tester) async {
    final synthesis = FakeSynthesisClient();
    var opened = 0;
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Đoạn một. Đoạn hai.');
    await tester.pumpWidget(_wrap(ReaderScreen(
      locale: const Locale('vi'),
      playback: playback,
      onOpenPlayer: () => opened++,
    )));

    expect(find.text('0/2 đã xong'), findsOneWidget);
    await tester.tap(find.byKey(const Key('play-toggle')));
    await tester.pumpAndSettle();

    expect(find.text('Đã tạo đầy đủ'), findsOneWidget);
    expect(synthesis.calls, ['Đoạn một.', 'Đoạn hai.']);
    expect(playback.activeIndex, 0);
    expect(opened, 1);
  });
}
