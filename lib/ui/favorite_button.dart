import 'package:material_ui/material_ui.dart';

import '../services/favorites.dart';

void showFavoriteError(BuildContext context) {
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('未能保存收藏更改，请重试。')));
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({
    super.key,
    required this.favorites,
    required this.item,
    this.subject = '',
  });

  final Favorites favorites;
  final Favorite item;
  final String subject;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: favorites,
    builder: (context, _) {
      final saved = favorites.contains(item);
      return IconButton(
        tooltip: saved ? '取消收藏$subject' : '收藏$subject',
        icon: saved
            ? Icon(
                Icons.star_rounded,
                color: Theme.of(context).colorScheme.primary,
              )
            : const Icon(Icons.star_outline_rounded),
        onPressed: favorites.saving
            ? null
            : () async {
                final success = await favorites.toggle(item);
                if (!success && context.mounted) showFavoriteError(context);
              },
      );
    },
  );
}
