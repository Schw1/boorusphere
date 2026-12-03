import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:flutter/material.dart';

enum DownloadFilter {
  none,
  downloading,
  failed,
  downloaded;

  DownloadStatus? toStatus() => switch (this) {
    failed => DownloadStatus.failed,
    downloading => DownloadStatus.downloading,
    downloaded => DownloadStatus.downloaded,
    none => null,
  };

  String describe(BuildContext context) => switch (this) {
    failed => context.t.downloads.status.failed,
    downloading => context.t.downloads.status.downloading,
    downloaded => context.t.downloads.status.downloaded,
    none => context.t.downloads.noFilter,
  };
}
