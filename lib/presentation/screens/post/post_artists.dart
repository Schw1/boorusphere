import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The artists of [post] in its details, to follow them: their new posts
/// show up in "For you". Nothing where the booru doesn't name them.
class PostArtists extends HookConsumerWidget {
  const PostArtists({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artists = ForYouArtists.artistsOf(post);
    final store = ref.watch(forYouArtistsStoreProvider);
    useListenable(store.changes);
    final t = context.t.forYou.artists;
    return Column(
      children: [
        for (final name in artists)
          if (store.choiceOf(name) == ArtistChoice.follow)
            _tile(
              context,
              name,
              icon: Icons.favorite,
              tooltip: t.unfollow,
              onPressed: () => store.choose(name, null),
            )
          else
            _tile(
              context,
              name,
              icon: Icons.favorite_outline,
              tooltip: t.follow,
              onPressed: () => store.choose(name, ArtistChoice.follow),
            ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    String name, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) => ListTile(
    title: Text(context.t.artist),
    subtitle: Text(name),
    trailing: IconButton(
      tooltip: tooltip,
      icon: Icon(icon),
      onPressed: onPressed,
    ),
  );
}
