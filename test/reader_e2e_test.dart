import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/screens/voice_list_screen.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/setup_store.dart';

import 'support/fakes.dart';

/// Documents can be created, edited, and played from Home.
void main() {
  testWidgets('new document → edit Search recent → play → share',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final library = LibraryStore(FakeLibraryStorage());
    final synthesis = FakeSynthesisClient();
    final audio = FakeAudioSink();
    final actions = FakeAudioActions();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: audio,
      history: FakeHistoryStore(),
      actions: actions,
    );

    await tester.pumpWidget(App(
      setupStore: MemorySetupStore(isComplete: true),
      libraryStore: library,
      playback: playback,
      loadVoices: fakeVoiceCatalog,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderScreen), findsNothing);
    expect(find.text('Chưa có tài liệu gần đây'), findsNothing);

    await tester.tap(find.byKey(const Key('nav-add-document')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-new-document')));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(find.text('0 ký tự'), findsOneWidget);
    expect(find.text('Tài liệu 1'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('reader-title-editor')),
      '  Bản tin buổi sáng  ',
    );
    await tester.enterText(
      find.byKey(const Key('reader-editor')),
      'Câu một. Câu hai. Câu ba.',
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    final save = find.byKey(const Key('reader-done'));
    final play = find.byKey(const Key('play-toggle'));
    expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(360));
    expect(tester.getBottomLeft(play).dy, lessThanOrEqualTo(360));
    expect(find.text('25 ký tự'), findsOneWidget);
    for (final action in ['clear', 'paste', 'copy']) {
      expect(
        find.byKey(Key('reader-editor-$action')).hitTestable(),
        findsOneWidget,
      );
    }
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tap(save);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    expect(playback.title, 'Bản tin buổi sáng');
    expect(synthesis.calls, isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();

    playback.setDocument('Other reading', 'Other text.');
    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bản tin buổi sáng'));
    await tester.pumpAndSettle();
    expect(playback.title, 'Bản tin buổi sáng');
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(synthesis.calls, isEmpty);
    expect(playback.isPlaying, isFalse);
    expect(find.byKey(const Key('reader-editor')), findsNothing);

    await tapPlayerMenu(tester, 'edit');
    await tester.pumpAndSettle();
    final editor = find.byKey(const Key('reader-editor'));
    expect(
      tester.widget<TextField>(editor).controller!.text,
      'Câu một. Câu hai. Câu ba.',
    );
    const editedText = 'Câu mới.\n\nCâu hai.';
    await tester.enterText(editor, editedText);
    await tester.pump();
    await tester.tap(find.byKey(const Key('reader-done')));
    await tester.pumpAndSettle();
    final voice = find.byKey(const Key('player-voice'));
    await tester.tap(voice);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-preview-M1')));
    await tester.pump();
    expect(synthesis.calls, [
      'Xin chào, mình là Mạnh Dũng. Đây là giọng mẫu.',
    ]);
    synthesis.calls.clear();
    await tester.tap(find.byKey(const Key('voice-row-M1')));
    await tester.pumpAndSettle();
    expect(playback.voiceName, 'Mạnh Dũng');
    await tester.tap(find.byKey(const Key('player-speed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(1.25)));
    await tester.pumpAndSettle();
    expect(playback.speed, 1.25);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(library.books.single.text, editedText);
    expect(find.byType(PlayerScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();
    expect(find.text('Bản tin buổi sáng'), findsOneWidget);
    expect(library.books.single.text, editedText);

    await tester.tap(find.text('Bản tin buổi sáng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-toggle')));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(synthesis.calls, ['Câu mới.', 'Câu hai.']);
    expect(audio.played, ['/tmp/a1.wav']);
    expect(playback.isPlaying, isTrue);

    // Export the full reading through the share sheet.
    await tapPlayerMenu(tester, 'export');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-share')));
    await tester.pumpAndSettle();
    expect(actions.exports.single.destination, AudioExportDestination.share);
    expect(actions.exports.single.separate, isFalse);
    expect(actions.exports.single.paragraphs, [['/tmp/a1.wav'], ['/tmp/a2.wav']]);

    await tester.tap(find.byKey(const Key('player-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();
    expect(playback.isPlaying, isFalse);
    expect(find.byKey(const Key('mini-player-bar')), findsOneWidget);
  });

  testWidgets('Search sorts the five most recently updated documents', (tester) async {
    final library = LibraryStore(FakeLibraryStorage());
    final now = DateTime.now();
    for (final day in [3, 2, 7, 6, 1, 4, 5]) {
      await library.add(LibraryBook(
        id: '$day',
        title: 'Document $day',
        author: '',
        format: 'txt',
        sourcePath: '',
        text: 'Text $day',
        addedAt: now.subtract(Duration(days: 10 - day)),
        updatedAt: day == 1
            ? now.subtract(const Duration(hours: 2, minutes: 30))
            : null,
      ));
    }
    await tester.pumpWidget(App(libraryStore: library));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-search-field')), findsOneWidget);
    Finder document(int day) => find.byKey(Key('library-card-$day'));
    expect(library.recent.map((book) => book.id).toList(),
        ['1', '7', '6', '5', '4', '3', '2']);
    expect(
      find.descendant(of: document(1), matching: find.text('2 giờ trước')),
      findsOneWidget,
    );
  });

  testWidgets('clearing the reader empties the document', (tester) async {
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );

    await tester.pumpWidget(App(
      setupStore: MemorySetupStore(isComplete: true),
      playback: playback,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav-add-document')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-new-document')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reader-editor')), 'Một. Hai.');
    await tester.pump();
    await tester.tap(find.byKey(const Key('reader-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader-delete')));
    await tester.pumpAndSettle();

    expect(playback.title, '');
    expect(playback.text, '');
    expect(playback.sections, isEmpty);
    expect(find.byKey(const Key('reader-empty')), findsOneWidget);
    expect(find.text('0 ký tự'), findsOneWidget);
  });

  testWidgets('long text: speed, voice, pause and export', (tester) async {
    const longText = '''
Ẩm thực Việt Nam trong cuốn sách Khám phá văn hóa Việt Nam - Ẩm thực (Cẩm Anh minh họa, Đông Quỳ biên soạn) được giới thiệu từ những nguyên liệu gần gũi với đời sống nông nghiệp, đặc biệt là gạo và cá. Tác phẩm mở ra câu chuyện về nền văn minh lúa nước, nghề chài lưới và điều kiện tự nhiên góp phần hình thành thói quen ăn uống của người Việt.

Ẩm thực Việt bắt đầu từ gạo và cá
Thay vì chỉ liệt kê món ăn, sách đặt chúng trong mối liên hệ với đất đai, sông ngòi và sinh hoạt của cộng đồng.

Gạo xuất hiện trong nhiều hình thức, từ cơm, cháo, bún, phở đến bánh, chè, xôi, cốm. Một nguyên liệu quen thuộc có thể tạo nên thực đơn phong phú, mang những hương vị và kết cấu khác nhau.

Cá cũng được khai thác qua nhiều cách chế biến như kho, nướng, nấu canh, làm gỏi hay phơi khô. Đặc biệt, nước mắm được nhắc đến như một gia vị quan trọng, góp phần tạo nên nét riêng trong cách nêm nếm và thưởng thức món Việt.
''';
    final synthesis = FakeSynthesisClient();
    final audio = FakeAudioSink();
    final actions = FakeAudioActions();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: audio,
      history: FakeHistoryStore(),
      actions: actions,
    );

    await tester.pumpWidget(App(
      setupStore: MemorySetupStore(isComplete: true),
      playback: playback,
      loadVoices: fakeVoiceCatalog,
    ));
    await tester.pumpAndSettle();

    // Choose a voice from the catalog.
    await tester.tap(find.byKey(const ValueKey('Giọng đọc')));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceListScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('voice-preview-M1')));
    await tester.pump();
    expect(synthesis.calls, [
      'Xin chào, mình là Mạnh Dũng. Đây là giọng mẫu.',
    ]);
    synthesis.calls.clear();
    await tester.tap(find.byKey(const Key('voice-row-M1')));
    await tester.pumpAndSettle();
    expect(playback.voiceName, 'Mạnh Dũng');
    expect(playback.voiceId, 'M1');

    // Type the whole article in the editor.
    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-add-document')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-new-document')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reader-editor')), longText);
    await tester.pump();
    await tester.tap(find.byKey(const Key('reader-done')));
    await tester.pumpAndSettle();

    expect(playback.title, 'Tài liệu 1');
    expect(playback.text, longText);
    expect(playback.sections.length, greaterThan(5));
    expect(playback.sections.first.text, contains('Ẩm thực Việt Nam'));

    // Speed changes invalidate generated audio and reach synthesis.
    await tester.tap(find.byType(DropdownButton<double>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.25x').last);
    await tester.pumpAndSettle();
    expect(playback.speed, 1.25);

    // Start playback with the chosen voice.
    await tester.tap(find.byKey(const Key('play-toggle')));
    await tester.pumpAndSettle();
    expect(synthesis.calls, playback.sections.map((section) => section.text));
    expect(audio.played, ['/tmp/a1.wav']);

    // Open the full player from the mini-player, pause and resume.
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mini-player-bar')));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('player-toggle')));
    await tester.pumpAndSettle();
    expect(audio.pauseCalls, 1);
    await tester.tap(find.byKey(const Key('player-toggle')));
    await tester.pumpAndSettle();
    expect(audio.resumeCalls, 1);

    // Export the generated audio to a file.
    await tapPlayerMenu(tester, 'export');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-files')));
    await tester.pumpAndSettle();
    expect(actions.exports.single.destination, AudioExportDestination.files);
    expect(actions.exports.single.paragraphs.expand((paths) => paths),
        playback.sections.map((section) => section.audioPath));
  });
}
