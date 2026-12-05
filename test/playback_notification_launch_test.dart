import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/app_startup.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/playback_notification_launch.dart';

import 'support/fakes.dart';

void main() {
  const channel = MethodChannel('vieneu/playback-launch');
  const launch = PlaybackNotificationLaunch(channel: channel);
  late TestDefaultBinaryMessenger messenger;
  late bool pending;
  late FakeAudioSink audio;
  late PlaybackController playback;

  setUp(() {
    messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    pending = false;
    audio = FakeAudioSink();
    playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'takePending');
      final requested = pending;
      pending = false;
      return requested;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  App app() => App(
    initialSetupRequired: false,
    playback: playback,
    playbackNotificationLaunch: launch,
    libraryStore: LibraryStore(FakeLibraryStorage()),
  );

  Future<void> startReading() async {
    playback.setDocument('Đang đọc', 'Một đoạn văn để kiểm tra.');
    await playback.playDocument();
    expect(playback.playbackTitle, 'Đang đọc');
    expect(audio.played, hasLength(1));
  }

  Future<void> tapNotification(WidgetTester tester) async {
    pending = true;
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('playerRequested')),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  testWidgets('holds an early notification tap until the player is ready', (
    tester,
  ) async {
    await startReading();
    pending = true;
    final loaded = Completer<App>();
    await tester.pumpWidget(AppStartup(load: () => loaded.future));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(PlayerScreen), findsNothing);
    expect(pending, isTrue);

    loaded.complete(app());
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(pending, isFalse);
    expect(audio.played, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a reopened activity shows the same player without stacking', (
    tester,
  ) async {
    await startReading();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);

    await tapNotification(tester);
    await tapNotification(tester);
    expect(find.byType(PlayerScreen, skipOffstage: false), findsOneWidget);
    final player = tester.widget<PlayerScreen>(find.byType(PlayerScreen));
    expect(identical(player.playback, playback), isTrue);

    player.onMinimize!();
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);
    await tapNotification(tester);
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(audio.played, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'opens over a reader draft without discarding it or stacking players',
    (tester) async {
      await startReading();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tapNotification(tester);
      tester.widget<PlayerScreen>(find.byType(PlayerScreen)).onEdit!();
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.byType(PlayerScreen), findsNothing);

      final editor = find.byType(TextField).last;
      const draft = 'Nội dung chưa lưu';
      await tester.enterText(editor, draft);
      await tester.pumpAndSettle();

      await tapNotification(tester);
      await tapNotification(tester);
      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(find.byType(PlayerScreen, skipOffstage: false), findsOneWidget);
      expect(find.byType(ReaderScreen, skipOffstage: false), findsOneWidget);
      expect(audio.played, hasLength(1));

      final player = tester.widget<PlayerScreen>(find.byType(PlayerScreen));
      player.onEdit!();
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.byType(ReaderScreen, skipOffstage: false), findsOneWidget);
      expect(tester.widget<TextField>(editor).controller!.text, draft);
      expect(playback.text, 'Một đoạn văn để kiểm tra.');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ignores a stale notification after playback is gone', (
    tester,
  ) async {
    pending = true;
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(pending, isFalse);
    expect(find.byType(PlayerScreen), findsNothing);
    expect(audio.played, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
