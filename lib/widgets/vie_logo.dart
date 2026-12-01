import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app_brand.dart';

class VieLogo extends StatelessWidget {
  const VieLogo({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    appLogo,
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

class BrandedTitle extends StatelessWidget {
  const BrandedTitle(
    this.title, {
    super.key,
    this.style,
    this.logoSize = 28,
    this.maxLines = 1,
  });

  final String title;
  final TextStyle? style;
  final double logoSize;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      VieLogo(size: logoSize),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          title,
          style: style,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}
