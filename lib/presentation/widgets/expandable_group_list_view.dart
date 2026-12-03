import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';

class ExpandableGroupListView<T, E> extends StatelessWidget {
  const ExpandableGroupListView({
    super.key,
    required this.items,
    required this.groupedBy,
    required this.groupTitle,
    required this.itemBuilder,
    this.expanded = true,
    this.ungroup = false,
  });

  final Iterable<T> items;
  final E Function(T entry) groupedBy;
  final Widget Function(E key) groupTitle;
  final Widget Function(T entry) itemBuilder;
  final bool ungroup;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    // Shown last first; grouped once per build, not for every row.
    final list = items.toList().reversed.toList();
    final List<MapEntry<E, List<T>>> groups = ungroup
        ? []
        : groupBy(items, groupedBy).entries.toList().reversed.toList();
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 48),
      itemCount: ungroup ? list.length : groups.length,
      itemBuilder: (context, index) {
        if (!ungroup) {
          final group = groups[index];
          return Theme(
            data: context.theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              title: groupTitle(group.key),
              initiallyExpanded: expanded,
              textColor: context.colorScheme.onSurface,
              children: group.value.map(itemBuilder).toList(),
            ),
          );
        }

        return itemBuilder(list[index]);
      },
    );
  }
}
