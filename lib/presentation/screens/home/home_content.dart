import 'dart:async';

import 'package:boorusphere/data/repository/booru/post_variants.dart';
import 'package:boorusphere/presentation/provider/booru/entity/fetch_result.dart';
import 'package:boorusphere/presentation/provider/booru/page_state.dart';
import 'package:boorusphere/presentation/provider/for_you/artist_feed.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_target.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/content_setting_state.dart';
import 'package:boorusphere/presentation/screens/home/home_status.dart';
import 'package:boorusphere/presentation/screens/home/search/search_screen.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/screens/home/signature_banner.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/widgets/timeline/post_badges.dart';
import 'package:boorusphere/presentation/widgets/timeline/post_selection.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class HomeContent extends HookConsumerWidget {
  const HomeContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageState = ref.watch(pageStateProvider);
    final session = ref.watch(searchSessionProvider);
    final servers = ref.watch(serverStateProvider);

    final collapse = ref.watch(
      contentSettingStateProvider.select((it) => it.collapseVariants),
    );
    final allPosts = pageState.data.filteredPosts;
    final variants = {
      if (collapse && !PostVariants.isWantedBy(pageState.data.option.query))
        for (final it in PostVariants.collapse(allPosts)) it.post.viewId: it,
    };
    final posts = variants.isEmpty
        ? allPosts
        : [for (final it in variants.values) it.post];

    useEffect(() {
      if (servers.isNotEmpty) {
        Future(() {
          ref
              .read(pageStateProvider.notifier)
              .update(
                (option) => option.copyWith(query: session.query, clear: true),
              );
        });
      }
    }, [servers.isNotEmpty]);

    // New posts of the user's artists, for the number in the menu: on the
    // first page only, once its posts are there, and when the app comes back.
    final isFirstPage = !(ModalRoute.canPopOf(context) ?? false);
    final isLoaded =
        pageState is DataFetchResult || pageState is ErrorFetchResult;
    void checkArtists() {
      if (!context.mounted) return;
      final target = ref.read(forYouTargetProvider(session.serverId));
      unawaited(ref.read(artistFeedProvider(target).notifier).check());
    }

    useEffect(() {
      if (isFirstPage && isLoaded) Future.microtask(checkArtists);
      return null;
    }, [isLoaded]);
    useOnAppLifecycleStateChange((_, current) {
      if (current == AppLifecycleState.resumed && isFirstPage && isLoaded) {
        checkArtists();
      }
    });

    final timelineController = ref.watch(timelineControllerProvider);
    final scrollController = timelineController.scrollController;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) timelineController.variants.value = variants;
      if (!scrollController.hasClients ||
          pageState is DataFetchResult ||
          pageState is LoadingFetchResult) {
        return;
      }

      if (scrollController.position.extentAfter < 300) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.fastOutSlowIn,
        );
      }
    });

    final isNewSearch =
        pageState is! DataFetchResult && pageState.data.option.clear;

    return PostSelectionScope(
      posts: () => posts,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RefreshIndicator(
            onRefresh: () async {
              unawaited(
                ref
                    .read(pageStateProvider.notifier)
                    .update((it) => it.copyWith(clear: true)),
              );
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              controller: scrollController,
              slivers: [
                if (!isNewSearch)
                  SliverSafeArea(
                    sliver: SliverPadding(
                      padding: const EdgeInsets.all(10),
                      sliver: SliverMainAxisGroup(
                        slivers: [
                          const SliverToBoxAdapter(child: SignatureBanner()),
                          Timeline(
                            posts: posts,
                            badgeOf: (post) => switch (variants[post.viewId]) {
                              final it? when it.others.isNotEmpty =>
                                VariantsBadge(variants: it),
                              _ => null,
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                if (!isNewSearch)
                  SliverPadding(
                    padding: EdgeInsets.only(
                      bottom: context.mediaQuery.viewPadding.bottom * 1.8 + 92,
                    ),
                    sliver: const SliverToBoxAdapter(child: HomeStatus()),
                  )
                else
                  const SliverFillRemaining(child: HomeStatus()),
              ],
            ),
          ),
          const _EdgeShadow(),
          SearchScreen(scrollController: scrollController),
        ],
      ),
    );
  }
}

class _EdgeShadow extends StatelessWidget {
  const _EdgeShadow();

  @override
  Widget build(BuildContext context) {
    final tint = context.theme.scaffoldBackgroundColor;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: SizedBox(
          height: context.mediaQuery.padding.top * 1.8,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomLeft,
                colors: [
                  tint.withValues(alpha: 0.8),
                  tint.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
