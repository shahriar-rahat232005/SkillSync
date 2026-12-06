class ProjectAttachment {
  final String id;
  final String projectId;
  final String fileName;
  final String fileUrl;
  final String mimeType;
  final String resourceType;
  final int sizeBytes;
  final DateTime createdAt;

  const ProjectAttachment({
    required this.id,
    required this.projectId,
    required this.fileName,
    required this.fileUrl,
    required this.mimeType,
    required this.resourceType,
    required this.sizeBytes,
    required this.createdAt,
  });

  bool get isImage => mimeType.startsWith('image/');

  bool get isPdf => mimeType == 'application/pdf';

  String get formattedSize {
    if (sizeBytes < 1024) {
      return '$sizeBytes B';
    }

    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }

    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  factory ProjectAttachment.fromJson(Map<String, dynamic> json) {
    return ProjectAttachment(
      id: json['id'] as String,
      projectId: json['projectId'] as String,
      fileName: json['fileName'] as String,
      fileUrl: json['fileUrl'] as String,
      mimeType: json['mimeType'] as String,
      resourceType: json['resourceType'] as String,
      sizeBytes: json['sizeBytes'] as int,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
