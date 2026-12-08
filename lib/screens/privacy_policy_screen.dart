import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/engine_pack_download.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key, required this.strings});

  final AppStrings strings;

  static final _engineDownloads = Uri.https(
    'github.com',
    '/dhhieu113pro/dhhieu113pro.github.io/releases/tag/tts-engines-v1',
  );

  Future<void> _openLink(BuildContext context, Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } on PlatformException {
      // The device could not open a browser.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.privacyLinkFailed)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
        title: BrandedTitle(strings.privacyPolicy),
        actions: const [NightReadingButton()],
      ),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (heading, body) in strings.privacySections) ...[
            Semantics(
              header: true,
              child: Text(
                heading,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            Text(body),
            const SizedBox(height: 20),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.privacyEngineDownloads),
            subtitle: Text(_engineDownloads.host),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => _openLink(context, _engineDownloads),
          ),
          ListTile(
            key: const Key('privacy-engine-catalog'),
            contentPadding: EdgeInsets.zero,
            title: Text(strings.privacyEngineCatalog),
            subtitle: Text(EnginePackDownloadClient.catalogUrl.toString()),
            trailing: const Icon(Icons.open_in_new),
            onTap: () =>
                _openLink(context, EnginePackDownloadClient.catalogUrl),
          ),
        ],
      ),
    ),
  );
}
