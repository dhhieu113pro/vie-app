import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/screens/download_init_screen.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/screens/welcome_screen.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/setup_store.dart';

import 'support/fakes.dart';

class _ReadyDownload implements ModelDownloadClient {
  @override
  Future<DownloadStatus> status() async =>
      const DownloadStatus(state: 'ready', percent: 100);

  @override
  Future<void> start() async {}

  @override
  Future<void> cancel() async {}
}

void main() {
  testWidgets('begin → download → open document → generate → play and share',
      (tester) async {
    final store = MemorySetupStore(isComplete: false);
    final synthesis = FakeSynthesisClient();
    final audio = FakeAudioSink();
    final actions = FakeAudioActions();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: audio,
      history: FakeHistoryStore(),
      actions: actions,
    )..setDocument('Bài đọc', 'Đoạn một. Đoạn hai.');

    final library = LibraryStore(FakeLibraryStorage());
    await library.add(LibraryBook(
      id: 'document',
      title: 'Bài đọc',
      author: '',
      format: 'txt',
      sourcePath: '',
      text: 'Đoạn một. Đoạn hai.',
      addedAt: DateTime(2026),
      updatedAt: DateTime.now().subtract(const Duration(hours: 2, minutes: 30)),
    ));
    await tester.pumpWidget(App(
      setupStore: store,
      libraryStore: library,
      downloadClient: _ReadyDownload(),
      playback: playback,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);

    // 1. Welcome stays visible until the user confirms the installed engine.
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    for (var step = 0; step < 3; step++) {
      await tester.tap(find.byKey(const Key('welcome-next')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('welcome-continue')));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(DownloadInitScreen, skipOffstage: false), findsNothing);
    expect(store.isComplete, isTrue);

    // 2. Open a recent document from the bookshelf to view its sections.
    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-card-document')));
    await tester.pumpAndSettle();
    expect(find.text('Đoạn một.'), findsOneWidget);
    expect(find.text('Đoạn hai.'), findsOneWidget);

    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(synthesis.calls, isEmpty);

    // 3. Play, pause, and resume in the full player.
    final toggle = find.byKey(const Key('player-toggle'));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(playback.sections[1].state, 'ready');
    expect(audio.played, ['/tmp/a1.wav']);
    expect(playback.isPlaying, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(playback.isPlaying, isFalse);
    expect(audio.pauseCalls, 1);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(playback.isPlaying, isTrue);
    expect(playback.activeIndex, 0);
    expect(audio.resumeCalls, 1);
    expect(audio.playlistSeeks, isEmpty);
    expect(synthesis.calls, ['Đoạn một.', 'Đoạn hai.']);

    // 4. Mini-player works after leaving the full player.
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mini-player-bar')), findsOneWidget);
    final date = find.text('2 giờ trước');
    expect(date, findsWidgets);
    await tester.tap(find.byKey(const Key('mini-player-bar')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(PlayerScreen), matching: date),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();
    final beforeNext = playback.activeIndex;
    await tester.tap(find.byKey(const Key('mini-next')));
    await tester.pumpAndSettle();
    expect(playback.activeIndex, isNot(beforeNext));

    // 5. Share the document audio from the player.
    await tester.tap(find.byKey(const Key('mini-player-bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-export')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-share')));
    await tester.pumpAndSettle();
    expect(actions.exports.single.paragraphs, [['/tmp/a1.wav', '/tmp/a2.wav']]);
    expect(actions.exports.single.destination, AudioExportDestination.share);
  });
}
