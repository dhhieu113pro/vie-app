import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/l10n/strings.dart';

enum _NotificationAccess { allowed, requestable, blocked, unavailable }

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({
    super.key,
    required this.strings,
    required this.showNotifications,
    this.onImportDocument,
  });

  final AppStrings strings;
  final bool showNotifications;
  final VoidCallback? onImportDocument;

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  static const _channel = MethodChannel('vieneu/permissions');
  _NotificationAccess? _access;
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    if (widget.showNotifications) _readAccess('notificationStatus');
  }

  Future<void> _readAccess(String method) async {
    var access = _NotificationAccess.unavailable;
    try {
      final status = await _channel.invokeMethod<String>(method);
      access = switch (status) {
        'allowed' => _NotificationAccess.allowed,
        'requestable' => _NotificationAccess.requestable,
        'blocked' => _NotificationAccess.blocked,
        _ => _NotificationAccess.unavailable,
      };
    } on PlatformException {
      // Show that the device could not report the permission.
    } on MissingPluginException {
      // This platform does not implement the Android permission channel.
    }
    if (!mounted) return;
    setState(() {
      _access = access;
      _requesting = false;
    });
  }

  void _requestNotifications() {
    setState(() => _requesting = true);
    _readAccess('requestNotifications');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final status = switch (_access) {
      null => s.notificationChecking,
      _NotificationAccess.allowed => s.notificationAllowed,
      _NotificationAccess.requestable => s.notificationNotAllowed,
      _NotificationAccess.blocked => s.notificationBlocked,
      _NotificationAccess.unavailable => s.notificationUnavailable,
    };
    return Scaffold(
      appBar: AppBar(title: Text(s.permissionsTitle)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (widget.showNotifications)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.notifications_outlined),
                      title: Text(s.notificationSettings),
                      subtitle: Semantics(
                        liveRegion: true,
                        child: Text(status),
                      ),
                    ),
                    if (_access == _NotificationAccess.requestable)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: FilledButton(
                          key: const Key('permission-notifications-request'),
                          onPressed: _requesting ? null : _requestNotifications,
                          child: Text(s.notificationAllow),
                        ),
                      ),
                  ],
                ),
              ),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(s.storageTitle),
                    subtitle: Text(s.storagePermissionDescription),
                  ),
                  if (widget.onImportDocument != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: OutlinedButton(
                        key: const Key('permission-storage'),
                        onPressed: widget.onImportDocument,
                        child: Text(s.chooseStorageFile),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
