import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/services/playback.dart';
import 'package:vieneu_app/widgets/mini_player.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('mini bar shows the active section and drives playback', (
    tester,
  ) async {
    final audio = FakeAudioSink();
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      voiceName: 'Ngọc Huyền',
    )..setDocument('Bài', 'Đoạn một. Đoạn hai.');
    await playback.playSection(0);
    await playback.seek(const Duration(seconds: 8));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MiniPlayer(onOpenPlayer: () {}, playback: playback),
        ),
      ),
    );

    expect(find.text('Đoạn một.'), findsOneWidget);
    expect(find.text('Ngọc Huyền · Đang phát'), findsOneWidget);
    expect(find.byType(MiniPlayer), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(find.byTooltip('Tạm dừng'), findsOneWidget);
    expect(find.text('00:08'), findsOneWidget);
    expect(find.text('00:12'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mini-replay')));
    await tester.pumpAndSettle();
    expect(audio.seeks, isNotEmpty);

    await tester.tap(find.byKey(const Key('mini-play')));
    await tester.pumpAndSettle();
    expect(audio.pauseCalls, 1);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byTooltip('Phát'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mini-play')));
    await tester.pumpAndSettle();
    expect(audio.resumeCalls, 1);
    expect(find.byIcon(Icons.pause), findsOneWidget);

    await tester.tap(find.byKey(const Key('mini-next')));
    await tester.pumpAndSettle();
    expect(playback.activeIndex, 1);
  });
  testWidgets(
    'mini slider shows live document time and seeks across sections',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final audio = FakeAudioSink();
      final playback = PlaybackController(
        synthesis: FakeSynthesisClient(),
        audio: audio,
        history: FakeHistoryStore(),
        actions: FakeAudioActions(),
      )..setDocument('Bài', 'Đoạn một. Đoạn hai.');
      addTearDown(playback.dispose);
      await playback.playDocument();
      audio.emit(const Duration(seconds: 3));
      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiniPlayer(onOpenPlayer: () => opened++, playback: playback),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final slider = find.byKey(const Key('mini-seek'));
      expect(find.text('00:03'), findsOneWidget);
      expect(find.text('00:24'), findsOneWidget);
      expect(find.text('Đang phát'), findsOneWidget);

      final bounds = tester.getRect(slider);
      final leftQuarter = bounds.centerLeft + Offset(bounds.width / 4, 0);
      await tester.dragFrom(leftQuarter, Offset(bounds.width / 2, 0));
      await tester.pumpAndSettle();

      expect(opened, 0);
      expect(audio.playlistSeeks.last.$1, 1);
      expect(audio.playlistSeeks.last.$2.inSeconds, inInclusiveRange(4, 8));
      expect(find.text('Đoạn hai.'), findsOneWidget);

      final close = find.byTooltip('Dừng phát');
      expect(close.hitTestable(), findsOneWidget);
      expect(tester.getSize(close), const Size.square(48));
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(opened, 0);
      expect(audio.stopCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
