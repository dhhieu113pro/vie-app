import 'dart:io';

import 'package:material_ui/material_ui.dart';

class VoiceAvatar extends StatelessWidget {
  const VoiceAvatar({super.key, this.file, this.asset, this.radius = 20});

  final File? file;
  final String? asset;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final file = this.file;
    final asset = this.asset;
    final fallback = Icon(Icons.person_outline, size: radius);
    return CircleAvatar(
      radius: radius,
      child: file == null && asset == null
          ? fallback
          : ClipOval(
              child: SizedBox.square(
                dimension: radius * 2,
                child: file != null
                    ? Image.file(
                        file,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => _bundled(asset, fallback),
                      )
                    : _bundled(asset, fallback),
              ),
            ),
    );
  }

  Widget _bundled(String? asset, Widget fallback) => asset == null
      ? fallback
      : Image.asset(
          asset,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => fallback,
        );
}
