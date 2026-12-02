import 'package:material_ui/material_ui.dart';
import 'package:vie_app/l10n/strings.dart';

class DocumentFavoriteButton extends StatelessWidget {
  const DocumentFavoriteButton({
    super.key,
    required this.favorite,
    required this.strings,
    required this.onPressed,
  });

  final bool favorite;
  final AppStrings strings;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: favorite ? strings.removeFavorite : strings.addFavorite,
    isSelected: favorite,
    icon: const Icon(Icons.favorite_border),
    selectedIcon: Icon(
      Icons.favorite,
      color: Theme.of(context).colorScheme.primary,
    ),
    onPressed: onPressed,
  );
}
