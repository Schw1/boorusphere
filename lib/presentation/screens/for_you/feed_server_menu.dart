import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:flutter/material.dart';

/// Chooses the server a feed is for, or every booru ([all], if given).
class FeedServerMenu extends StatelessWidget {
  const FeedServerMenu({
    super.key,
    required this.servers,
    required this.selected,
    required this.onSelected,
    this.all,
  });

  final Iterable<Server> servers;
  final String selected;
  final ValueChanged<String> onSelected;
  final String? all;

  @override
  Widget build(BuildContext context) {
    final t = context.t.forYou;
    return PopupMenuButton<String>(
      tooltip: t.servers,
      icon: const Icon(Icons.dns_outlined),
      onSelected: onSelected,
      itemBuilder: (context) => [
        if (all case final all?) ...[
          CheckedPopupMenuItem(
            value: all,
            checked: all == selected,
            child: Text(t.allServers),
          ),
          const PopupMenuDivider(),
        ],
        for (final it in servers)
          CheckedPopupMenuItem(
            value: it.id,
            checked: it.id == selected,
            child: Text(it.name),
          ),
      ],
    );
  }
}
