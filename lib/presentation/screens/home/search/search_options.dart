part of 'search_bar.dart';

// Option buttons under the search field: sort, language, random, rating.

ButtonStyle _optionStyle(
  BuildContext context, {
  required bool active,
  double horizontalPadding = 12,
}) {
  return OutlinedButton.styleFrom(
    padding: EdgeInsets.symmetric(vertical: 4, horizontal: horizontalPadding),
    minimumSize: const Size(1, 1),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    side: BorderSide(
      width: 1,
      color: active
          ? context.colorScheme.primary
          : context.colorScheme.surfaceContainerHighest,
    ),
    elevation: 0,
  );
}

/// A dialog listing [options] as radio buttons; the picked one, or null
/// when dismissed.
Future<T?> _pickOption<T>(
  BuildContext context, {
  required String title,
  required IconData icon,
  required T current,
  required Iterable<T> options,
  required String Function(BuildContext context, T option) describe,
}) {
  return showDialog<T>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      icon: Icon(icon),
      contentPadding: const EdgeInsets.only(top: 16, bottom: 16),
      content: RadioGroup<T>(
        groupValue: current,
        onChanged: (x) => context.navigator.pop(x),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in options)
              RadioListTile<T>(
                value: option,
                title: Text(describe(context, option)),
              ),
          ],
        ),
      ),
    ),
  );
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(
        icon,
        size: 16,
        color: active
            ? context.colorScheme.primary
            : context.colorScheme.onSurface,
      ),
      style: _optionStyle(context, active: active),
      label: Text(
        label.toLowerCase(),
        style: TextStyle(color: context.colorScheme.onSurface),
      ),
    );
  }
}

/// Sort order of the current server, from what its engine supports (see
/// Server.sortOptions). Random order or an `order:`/`sort:` tag in the
/// search take precedence.
class _SortButton extends ConsumerWidget {
  const _SortButton({required this.server});

  final Server server;

  static String describe(BuildContext context, String sort) {
    final t = context.t.sortOrder;
    return switch (sort) {
      'popular-today' => t.today,
      'popular-week' => t.week,
      'popular-month' => t.month,
      'popular' => t.allTime,
      'rank' => t.rank,
      'score' => t.score,
      'favcount' => t.favorites,
      'oldest' => t.oldest,
      'size' => t.size,
      _ => t.recent,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stored = ref.watch(
      serverSettingStateProvider.select(
        (it) => it.searchSorts[server.id] ?? '',
      ),
    );
    final options = server.sortOptions;
    final sort = options.contains(stored) ? stored : '';
    final t = context.t.sortOrder;

    return _OptionButton(
      icon: Icons.sort,
      label: '${t.label}: ${describe(context, sort)}',
      active: sort.isNotEmpty,
      onPressed: () async {
        final selected = await _pickOption(
          context,
          title: t.label,
          icon: Icons.sort,
          current: sort,
          options: options,
          describe: describe,
        );
        if (selected != null) {
          await ref
              .read(serverSettingStateProvider.notifier)
              .setSort(server.id, selected);
        }
      },
    );
  }
}

/// nhentai only: show galleries of one language. A `language:` tag in the
/// search takes precedence.
class _LanguageButton extends ConsumerWidget {
  const _LanguageButton({required this.server});

  final Server server;

  static String describe(BuildContext context, String language) {
    final t = context.t.languageFilter;
    return switch (language) {
      'english' => t.english,
      'japanese' => t.japanese,
      'chinese' => t.chinese,
      _ => t.all,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(
      serverSettingStateProvider.select(
        (it) => it.searchLanguages[server.id] ?? '',
      ),
    );
    final t = context.t.languageFilter;

    return _OptionButton(
      icon: Icons.translate,
      label: '${t.label}: ${describe(context, language)}',
      active: language.isNotEmpty,
      onPressed: () async {
        final selected = await _pickOption(
          context,
          title: t.label,
          icon: Icons.translate,
          current: language,
          options: NhentaiJsonParser.languages,
          describe: describe,
        );
        if (selected != null) {
          await ref
              .read(serverSettingStateProvider.notifier)
              .setLanguage(server.id, selected);
        }
      },
    );
  }
}

class _RandomButton extends ConsumerWidget {
  const _RandomButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final random = ref.watch(
      serverSettingStateProvider.select((it) => it.searchRandom),
    );
    final t = context.t.randomOrder;

    return _OptionButton(
      icon: Icons.shuffle_rounded,
      label: '${t.label}: ${random ? t.on : t.off}',
      active: random,
      onPressed: () =>
          ref.read(serverSettingStateProvider.notifier).setRandom(!random),
    );
  }
}

class _RatingButton extends ConsumerWidget {
  const _RatingButton();

  static String describe(BuildContext context, BooruRating rating) {
    final desc = rating.describe(context);
    return desc.isEmpty ? context.t.rating.all : desc;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rating = ref.watch(
      serverSettingStateProvider.select((it) => it.searchRating),
    );
    final label = '${context.t.rating.title}: ${describe(context, rating)}';

    return TextButton(
      onPressed: () async {
        final selected = await _pickOption(
          context,
          title: context.t.rating.title,
          icon: Icons.star,
          current: rating,
          options: BooruRating.values,
          describe: describe,
        );
        if (selected != null) {
          await ref
              .read(serverSettingStateProvider.notifier)
              .setRating(selected);
        }
      },
      style: _optionStyle(context, active: false, horizontalPadding: 16),
      child: Text(
        label.toLowerCase(),
        style: TextStyle(color: context.colorScheme.onSurface),
      ),
    );
  }
}
