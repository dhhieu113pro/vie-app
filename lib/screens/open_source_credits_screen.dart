import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vie_app/app_brand.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class OpenSourceCreditsScreen extends StatelessWidget {
  const OpenSourceCreditsScreen({super.key, required this.strings});

  final AppStrings strings;

  static final _noticesUrl = Uri.https(
    'github.com',
    '/dhhieu113pro/vie/blob/main/NOTICE.md',
  );

  Future<void> _openNotices(BuildContext context) async {
    try {
      if (await launchUrl(_noticesUrl, mode: LaunchMode.externalApplication)) {
        return;
      }
    } on PlatformException {
      // The surrounding platform could not open a browser.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.noticeOpenFailed)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
        title: BrandedTitle(strings.openSourceCredits),
        actions: const [NightReadingButton()],
      ),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Text(strings.engineCredits),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.thirdPartyNotices),
            subtitle: const Text('github.com/dhhieu113pro/vie'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => _openNotices(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.softwareLicenses),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                showLicensePage(
                  context: context,
                  applicationName: appTitle,
                  applicationIcon: const VieLogo(),
                ),
          ),
        ],
      ),
    ),
  );
}
