import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Consumes Android playback-notification taps once, including an intent
/// delivered before the Flutter player has installed a listener.
class PlaybackNotificationLaunch {
  const PlaybackNotificationLaunch({
    MethodChannel channel = const MethodChannel('vieneu/playback-launch'),
  }) : _channel = channel;

  final MethodChannel _channel;

  void listen(VoidCallback? openPlayer) {
    if (openPlayer == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'playerRequested') await _consume(openPlayer);
    });
    unawaited(_consume(openPlayer));
  }

  Future<void> _consume(VoidCallback openPlayer) async {
    try {
      final requested = await _channel.invokeMethod<bool>('takePending');
      if (requested == true) openPlayer();
    } on MissingPluginException {
      // A platform without Android media notifications has no saved tap.
    } on PlatformException catch (error) {
      debugPrint('Could not open playback notification: $error');
    }
  }
}
