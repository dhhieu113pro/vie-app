import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String resource(String path) => File(path).readAsStringSync();

  test('Android launch splash shows the brand mark at a proportional size', () {
    final drawable = resource(
      'android/app/src/main/res/drawable/launch_background.xml',
    );
    expect(drawable, contains('vie_icon_foreground'));
    expect(drawable, isNot(contains('ic_launcher')));
    expect(drawable, isNot(contains('28%p')));
    expect(
      drawable,
      contains('android:width="168dp" android:height="168dp"'),
      reason: 'foreground art has ~9x transparent padding; 28%p alone renders a tiny mark',
    );

    final theme = resource('android/app/src/main/res/values-v31/styles.xml');
    expect(theme, contains('windowSplashScreenIconBackgroundColor'));
    expect(theme, contains('@color/vie_icon_background'));
  });

  test('iOS launch image scales with the screen width', () {
    final storyboard = resource(
      'ios/Runner/Base.lproj/LaunchScreen.storyboard',
    );
    expect(storyboard, contains('contentMode="scaleAspectFit"'));
    expect(storyboard, contains('image="LaunchImage"'));
    expect(
      storyboard,
      contains(
        'firstAttribute="width" secondItem="Ze5-6b-2t3" secondAttribute="width" multiplier="0.28"',
      ),
    );
    expect(
      storyboard,
      contains(
        'firstAttribute="height" secondItem="Ze5-6b-2t3" secondAttribute="width" multiplier="0.28"',
      ),
    );
  });

  test('iOS launch asset is the square Vie logo', () {
    final contents = resource(
      'ios/Runner/Assets.xcassets/LaunchImage.imageset/Contents.json',
    );
    expect(contents, contains('vie-launch-logo.png'));

    final bytes = File(
      'ios/Runner/Assets.xcassets/LaunchImage.imageset/vie-launch-logo.png',
    ).readAsBytesSync();
    expect(bytes.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
    final width =
        (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];
    final height =
        (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
    expect(width, 512);
    expect(height, 512);
  });
}
