import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/booru/post_variants.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/screens/post/post_viewer.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// A short text on a thumbnail.
class PostBadge extends StatelessWidget {
  const PostBadge({super.key, required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color ?? Colors.black54,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      label,
      style: const TextStyle(color: Colors.white, fontSize: 11),
    ),
  );
}

/// Searches for all versions of a picture, or shows the loaded ones where
/// the booru can't be asked.
void openVariants(BuildContext context, WidgetRef ref, PostVariants variants) {
  final post = variants.post;
  final server = ref.read(serverStateProvider).findById(post.serverId);
  final query = server?.childrenQuery(variants.rootId);
  if (query == null) {
    PostViewer.open(context, index: 0, posts: variants.all, ofTimeline: false);
    return;
  }
  context.router.push(
    HomeRoute(
      session: SearchSession(serverId: post.serverId, query: query),
    ),
  );
}

/// "+4": how many more versions of the picture there are. Tapping it shows
/// them ([openVariants]).
class VariantsBadge extends ConsumerWidget {
  const VariantsBadge({super.key, required this.variants});

  final PostVariants variants;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Tooltip(
      message: context.t.variants.more,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openVariants(context, ref, variants),
        // larger than it looks, so it isn't missed
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 14, 14),
          child: PostBadge(label: '+${variants.others.length}'),
        ),
      ),
    );
  }
}
