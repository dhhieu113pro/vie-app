import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/screens/player_screen.dart';
import 'package:vieneu_app/screens/reader_screen.dart';
import 'package:vieneu_app/services/playback.dart';

import 'support/fakes.dart';

final _bigText = List.generate(1200, (i) => 'Câu số $i nằm ở đây.').join('\n\n');

PlaybackController _playback() => PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Pride and Prejudice', _bigText);

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('large document builds visible rows only', (tester) async {
    final playback = _playback();
    addTearDown(playback.dispose);
    await tester.pumpWidget(_wrap(ReaderScreen(
      locale: const Locale('vi'),
      playback: playback,
      initialDraft: (title: 'Pride and Prejudice', text: _bigText),
      startInViewMode: true,
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('section-0')), findsOneWidget);
    expect(find.byKey(const Key('section-1199')), findsNothing);
    expect(find.byKey(const Key('reader-audio-status')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large playback builds visible sections only', (tester) async {
    final playback = _playback();
    addTearDown(playback.dispose);
    await tester.pumpWidget(_wrap(PlayerScreen(
      locale: const Locale('vi'),
      playback: playback,
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-section-0')), findsOneWidget);
    expect(find.byKey(const Key('player-section-1199')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('spoken section far into a large document is scrolled to',
      (tester) async {
    final playback = _playback();
    addTearDown(playback.dispose);
    await playback.selectSection(900);
    await tester.pumpWidget(_wrap(PlayerScreen(
      locale: const Locale('vi'),
      playback: playback,
    )));
    await tester.pumpAndSettle();
    // ignore: avoid_print
    expect(find.byKey(const Key('player-section-900')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
