import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/l10n/strings.dart';

void main() {
  test('Vietnamese and English resolve distinct labels', () {
    expect(
      AppStrings(const Locale('vi')).tabLibrary,
      isNot(AppStrings(const Locale('en')).tabLibrary),
    );
    expect(AppStrings(const Locale('vi')).settingsTitle, isNotEmpty);
  });

  test('document update ages use relative time in both locales', () {
    final en = AppStrings(const Locale('en'));
    final vi = AppStrings(const Locale('vi'));
    final now = DateTime.utc(2026, 11, 26, 12);
    String age(AppStrings strings, Duration elapsed) =>
        strings.documentUpdatedAt(now.subtract(elapsed), now: now);

    expect(age(en, const Duration(seconds: 59)), 'Just now');
    expect(age(vi, const Duration(seconds: -10)), 'Vừa xong');
    expect(age(en, const Duration(minutes: 1)), '1 minute ago');
    expect(age(vi, const Duration(hours: 2)), '2 giờ trước');
    expect(age(en, const Duration(days: 3)), '3 days ago');
    expect(age(vi, const Duration(days: 30)), '1 tháng trước');
    expect(age(en, const Duration(days: 730)), '2 years ago');
    expect(
      en.documentUpdatedAt(DateTime.fromMillisecondsSinceEpoch(0), now: now),
      'Update date unavailable',
    );
  });

  test('every Stitch screen label has an EN and VI value', () {
    final vi = AppStrings(const Locale('vi'));
    final en = AppStrings(const Locale('en'));
    for (final s in <String>[
      vi.librarySearchHint,
      vi.libraryRecentDocuments,
      vi.librarySelect,
      vi.searchSubtitle,
      vi.searchFieldHint,
      vi.readerLanguageChip,
      vi.readerBreakLabel,
      vi.quickPasteTitle,
      vi.quickScanSubtitle,
      vi.quickImportTitle,
      vi.voiceStudioSubtitle,
      en.librarySearchHint,
      en.libraryRecentDocuments,
      en.librarySelect,
      en.searchSubtitle,
      en.searchFieldHint,
      en.readerLanguageChip,
      en.readerBreakLabel,
      en.quickPasteTitle,
      en.quickScanSubtitle,
      en.quickImportTitle,
      en.voiceStudioSubtitle,
    ]) {
      expect(s, isNotEmpty);
    }
    expect(en.libraryRecentDocuments, 'Recent Documents');
    expect(vi.searchSubtitle, 'Kho văn bản, tài liệu và giọng đọc AI');
    expect(en.quickScanSubtitle, 'Chụp & đọc');
  });
}
