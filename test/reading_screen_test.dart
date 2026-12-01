import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/services/playback.dart';

import 'support/fakes.dart';

void main() {
  testWidgets(
    'iPhone keeps the screen awake only during foreground reading',
    (tester) async {
      const channel = MethodChannel('vie/reading-screen');
      final screenStates = <bool>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'setAwake');
        screenStates.add(call.arguments as bool);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final playback = PlaybackController(
        synthesis: FakeSynthesisClient(),
        audio: FakeAudioSink(),
        history: FakeHistoryStore(),
        actions: FakeAudioActions(),
      )..setDocument('Bài', 'Đoạn một. Đoạn hai.');
      addTearDown(playback.dispose);
      final setLifecycle = tester.binding.handleAppLifecycleStateChanged;
      setLifecycle(AppLifecycleState.resumed);
      await tester.pumpWidget(
        App(playback: playback, initialSetupRequired: false),
      );
      expect(screenStates, isEmpty);

      await playback.playDocument();
      await tester.pump();
      expect(screenStates, [true]);

      setLifecycle(AppLifecycleState.inactive);
      setLifecycle(AppLifecycleState.hidden);
      setLifecycle(AppLifecycleState.paused);
      await tester.pump();
      expect(screenStates, [true, false]);
      expect(playback.isPlaying, isTrue);

      setLifecycle(AppLifecycleState.hidden);
      setLifecycle(AppLifecycleState.inactive);
      setLifecycle(AppLifecycleState.resumed);
      await tester.pump();
      expect(screenStates, [true, false, true]);

      await playback.pause();
      await tester.pump();
      expect(screenStates, [true, false, true, false]);
      await playback.resume();
      await tester.pumpWidget(const SizedBox.shrink());
      expect(screenStates, [true, false, true, false, true, false]);
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS}),
  );
}
