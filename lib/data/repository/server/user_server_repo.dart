import 'dart:convert';

import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/server/server_auth_store.dart';
import 'package:boorusphere/data/repository/server/url_suffix_credentials.dart';
import 'package:boorusphere/domain/repository/server_data_repo.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:hive_ce/hive.dart';

class UserServerRepo implements ServerRepo {
  UserServerRepo({
    required Map<String, Server> defaultServers,
    required this.box,
  }) : _defaults = defaultServers;

  final Map<String, Server> _defaults;
  final Box<Server> box;

  @override
  List<Server> get servers => box.values.toList();

  @override
  Map<String, Server> get defaults => _defaults;

  Future<void> _migrateKeys() async {
    final mapped = Map<String, Server>.from(box.toMap());
    for (final data in mapped.entries) {
      if (data.key.startsWith('@')) {
        continue;
      }
      await box.delete(data.key);
      await box.put(data.value.key, data.value);
    }
    await box.flush();
  }

  @override
  Future<void> populate() async {
    if (_defaults.isEmpty) return;

    if (box.isEmpty) {
      await box.putAll(_defaults);
    } else {
      await _migrateKeys();
    }
  }

  /// No separate API address when it is the homepage.
  static Server _stored(Server data) =>
      data.apiAddr == data.homepage ? data.copyWith(apiAddr: '') : data;

  @override
  Future<void> add(Server data) => box.put(data.key, _stored(data));

  @override
  Future<Server> edit(Server from, Server to) async {
    final data = _stored(to.copyWith(id: from.id));

    await box.put(from.key, data);
    return data;
  }

  @override
  Future<void> reset() async {
    await box.clear();
    await box.putAll(_defaults);
  }

  @override
  Future<void> remove(Server data) => box.delete(data.key);

  @override
  Future<void> import(String src) async {
    final List maps = jsonDecode(src);
    final previous = {for (final s in box.values) s.id: s};
    // Read the whole backup first: the server list is only replaced once
    // there is something to replace it with.
    final servers = <Server>[];
    for (final map in maps) {
      if (map is! Map) continue;
      try {
        final server = Server.fromJson(Map<String, dynamic>.from(map));
        if (server.id.isEmpty) continue;
        servers.add(_keepCredentials(server, previous));
      } catch (_) {
        // a broken entry is skipped, the others are still restored
      }
    }
    if (servers.isEmpty) return;
    await box.clear();
    await box.putAll({for (final it in servers) it.key: _stored(it)});
  }

  /// A backup made without credentials must not wipe the API keys of a
  /// server that is restored on the same device: if the imported URL suffix
  /// is the current one minus its credentials, the current one is kept.
  /// Not for another address: the keys aren't meant for that one.
  static Server _keepCredentials(Server server, Map<String, Server> previous) {
    final current = previous[server.id];
    return current != null &&
            ServerAuthStore.isSameAddress(current, server) &&
            UrlSuffixCredentials.strip(current.urlSuffix) == server.urlSuffix
        ? server.copyWith(urlSuffix: current.urlSuffix)
        : server;
  }

  @override
  Future<BackupItem> export({bool withCredentials = true}) async {
    return BackupItem(key, [
      for (final server in box.values)
        (withCredentials
                ? server
                : server.copyWith(
                    urlSuffix: UrlSuffixCredentials.strip(server.urlSuffix),
                  ))
            .toJson(),
    ]);
  }

  static const String key = 'server';

  static Future<void> prepare() async {
    await Hive.openBox<Server>(key);
  }
}
