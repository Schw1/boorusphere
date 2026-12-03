import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:flutter_downloader/flutter_downloader.dart';

extension DownloadTaskStatusExt on DownloadTaskStatus {
  DownloadStatus toDownloadStatus() => switch (this) {
    DownloadTaskStatus.enqueued => DownloadStatus.pending,
    DownloadTaskStatus.running => DownloadStatus.downloading,
    DownloadTaskStatus.complete => DownloadStatus.downloaded,
    DownloadTaskStatus.failed => DownloadStatus.failed,
    DownloadTaskStatus.canceled => DownloadStatus.canceled,
    DownloadTaskStatus.paused => DownloadStatus.paused,
    _ => DownloadStatus.empty,
  };
}
