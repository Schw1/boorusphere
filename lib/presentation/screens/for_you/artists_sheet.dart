import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The artists the user follows or hid, to change that, and a field to
/// follow another one: many boorus don't tell which tag is the artist.
class ArtistsSheet extends HookConsumerWidget {
  const ArtistsSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const ArtistsSheet(),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.forYou.artists;
    final store = ref.watch(forYouArtistsStoreProvider);
    useListenable(store.changes);
    final name = useTextEditingController();
    final textTheme = Theme.of(context).textTheme;

    void add() {
      if (name.text.trim().isEmpty) return;
      store.choose(name.text, ArtistChoice.follow);
      name.clear();
    }

    Widget section(String title, ArtistChoice choice) {
      final artists = store.chosen(choice);
      if (artists.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final artist in artists)
                  InputChip(
                    label: Text(artist),
                    onDeleted: () => store.choose(artist, null),
                    deleteButtonTooltipMessage: context.t.remove,
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return SafeArea(
      child: Padding(
        // above the keyboard
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(title: Text(t.manage, style: textTheme.titleMedium)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: name,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => add(),
                  decoration: InputDecoration(
                    labelText: t.follow,
                    hintText: t.addHint,
                    suffixIcon: IconButton(
                      tooltip: t.follow,
                      icon: const Icon(Icons.add),
                      onPressed: add,
                    ),
                  ),
                ),
              ),
              section(t.following, ArtistChoice.follow),
              section(t.hidden, ArtistChoice.hide),
            ],
          ),
        ),
      ),
    );
  }
}
