import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/screens/voice_list_screen.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/voice_profiles.dart';

void main() {
  testWidgets('Kokoro voices show generated portraits and filter by gender', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: VoiceListScreen(
          locale: const Locale('en'),
          loadVoices: () async => const [
            VoiceOption(
              id: 'af_heart',
              name: 'Hana',
              gender: VoiceGender.female,
              avatarAsset: 'assets/voices/kokoro/af_heart.webp',
            ),
            VoiceOption(
              id: 'bm_george',
              name: 'George',
              gender: VoiceGender.male,
              avatarAsset: 'assets/voices/kokoro/bm_george.webp',
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final female = find.byKey(const Key('voice-row-af_heart'));
    final male = find.byKey(const Key('voice-row-bm_george'));
    expect(find.text('Hana'), findsOneWidget);
    expect(
      tester
          .widget<Image>(
            find.descendant(of: female, matching: find.byType(Image)),
          )
          .image,
      const AssetImage('assets/voices/kokoro/af_heart.webp'),
    );
    await tester.tap(find.byKey(const Key('voice-filters-tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-gender-female')));
    await tester.pumpAndSettle();
    expect(female, findsOneWidget);
    expect(male, findsNothing);
    await tester.tap(find.byKey(const Key('voice-gender-male')));
    await tester.pumpAndSettle();
    expect(female, findsNothing);
    expect(male, findsOneWidget);
  });

  testWidgets('voice search folds Vietnamese accents and can be cleared', (
    tester,
  ) async {
    String? selectedId;
    await tester.pumpWidget(
      MaterialApp(
        home: VoiceListScreen(
          locale: const Locale('vi'),
          loadVoices: () async => const [
            VoiceOption(
              id: 'voice-a',
              name: 'Đặng Quốc Tuấn',
              gender: VoiceGender.male,
              avatarAsset: 'assets/voices/vieneu/manh_dung.webp',
            ),
            VoiceOption(
              id: 'voice-b',
              name: 'Ngọc Huyền',
              gender: VoiceGender.female,
              avatarAsset: 'assets/voices/vieneu/ngoc_huyen.webp',
              description: 'Gio\u0323ng mie\u0302\u0300n Nam',
            ),
          ],
          selectedVoiceId: 'voice-a',
          onSelectVoice: (voice) => selectedId = voice.id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('voice-search'));
    final first = find.byKey(const Key('voice-row-voice-a'));
    final second = find.byKey(const Key('voice-row-voice-b'));

    final portrait = find.descendant(of: first, matching: find.byType(Image));
    expect(
      tester.widget<Image>(portrait).image,
      const AssetImage('assets/voices/vieneu/manh_dung.webp'),
    );
    await tester.tap(find.byKey(const Key('voice-filters-tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-gender-female')));
    await tester.pumpAndSettle();
    expect(first, findsNothing);
    expect(second, findsOneWidget);
    await tester.tap(find.byKey(const Key('voice-search-tab')));
    await tester.pumpAndSettle();
    await tester.enterText(search, 'dang');
    await tester.pumpAndSettle();
    expect(second, findsNothing);
    await tester.tap(find.byKey(const Key('voice-filters-tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-gender-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-search-tab')));
    await tester.pumpAndSettle();

    await tester.enterText(search, '  DANG QUOC TUAN  ');
    await tester.pumpAndSettle();
    expect(first, findsOneWidget);
    expect(second, findsNothing);
    expect(selectedId, isNull);

    await tester.enterText(search, 'giọng miền nam');
    await tester.pumpAndSettle();
    expect(first, findsNothing);
    expect(second, findsOneWidget);

    await tester.enterText(search, 'unknown');
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy giọng đọc phù hợp'), findsOneWidget);
    await tester.tap(find.byTooltip('Xóa tìm kiếm'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller?.text, isEmpty);
    expect(tester.widget<ListTile>(first).selected, isTrue);
    expect(second, findsOneWidget);
    expect(find.byTooltip('Xóa tìm kiếm'), findsNothing);
  });

  testWidgets(
    'preview leaves the current voice in place until Select is tapped',
    (tester) async {
      final preview = Completer<String>();
      VoiceOption? previewed;
      VoiceOption? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: VoiceListScreen(
            locale: const Locale('en'),
            loadVoices: () async => const [
              VoiceOption(id: 'first', name: 'Hana'),
              VoiceOption(id: 'second', name: 'Emma'),
            ],
            selectedVoiceId: 'first',
            loadPreview: (voice) {
              previewed = voice;
              return preview.future;
            },
            onSelectVoice: (voice) => selected = voice,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final select = find.byKey(const Key('voice-select'));
      expect(tester.widget<FilledButton>(select).onPressed, isNull);
      await tester.tap(find.text('Emma'));
      await tester.pump();
      expect(previewed?.id, 'second');
      expect(selected, isNull);
      expect(
        tester
            .widget<ListTile>(find.byKey(const Key('voice-row-first')))
            .selected,
        isTrue,
      );

      await tester.tap(select);
      preview.complete('/unused.wav');
      await tester.pumpAndSettle();
      expect(selected?.id, 'second');
      expect(find.text('Could not play the voice sample.'), findsNothing);
    },
  );
}
