/// One file in a real asset download list.
class DownloadFileStatus {
  const DownloadFileStatus({
    required this.path,
    this.state = 'pending',
    this.doneBytes = 0,
    this.totalBytes = 0,
  });

  final String path;
  final String state;
  final int doneBytes;
  final int totalBytes;
}

/// Live state of a background engine pack download.
class DownloadStatus {
  final String state;
  final int percent;
  final int doneBytes;
  final int totalBytes;
  final String currentFile;
  final String message;
  final String phase;

  const DownloadStatus({
    this.state = 'idle',
    this.percent = 0,
    this.doneBytes = 0,
    this.totalBytes = 0,
    this.currentFile = '',
    this.message = '',
    this.phase = 'model',
    this.files,
  });

  final List<DownloadFileStatus>? files;

  factory DownloadStatus.fromJson(Map<String, dynamic> json) => DownloadStatus(
        state: json['state'] as String? ?? 'idle',
        percent: json['percent'] as int? ?? 0,
        doneBytes: json['done_bytes'] as int? ?? 0,
        totalBytes: json['total_bytes'] as int? ?? 0,
        currentFile: json['current_file'] as String? ?? '',
        message: json['message'] as String? ?? '',
        phase: json['phase'] as String? ?? 'model',
      );

  bool get isActive => state == 'downloading' || state == 'applying';
}

class ModelDownloadException implements Exception {
  final String message;

  const ModelDownloadException(this.message);

  @override
  String toString() => 'ModelDownloadException: $message';
}

abstract class ModelDownloadClient {
  Future<DownloadStatus> status();
  Future<void> start();
  Future<void> cancel();
}
