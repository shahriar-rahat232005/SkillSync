class YouTubeUtils {
  YouTubeUtils._();

  static final RegExp _videoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

  static bool isValidVideoId(String value) {
    return _videoIdPattern.hasMatch(value.trim());
  }

  static String? extractVideoId(String? input) {
    if (input == null) {
      return null;
    }

    final value = input.trim();

    if (value.isEmpty) {
      return null;
    }

    if (isValidVideoId(value)) {
      return value;
    }

    final normalized = value.contains('://') ? value : 'https://$value';

    final uri = Uri.tryParse(normalized);

    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }

    final host = uri.host.toLowerCase();
    final segments = uri.pathSegments;

    String? videoId;

    if (host == 'youtu.be') {
      if (segments.isNotEmpty) {
        videoId = segments.first;
      }
    } else if (host == 'youtube.com' ||
        host == 'www.youtube.com' ||
        host == 'm.youtube.com' ||
        host == 'music.youtube.com' ||
        host == 'www.youtube-nocookie.com' ||
        host == 'youtube-nocookie.com') {
      if (uri.path == '/watch') {
        videoId = uri.queryParameters['v'];
      } else if (segments.length >= 2 &&
          const ['embed', 'shorts', 'live', 'v'].contains(segments.first)) {
        videoId = segments[1];
      }
    }

    if (videoId == null || !isValidVideoId(videoId)) {
      return null;
    }

    return videoId;
  }

  static String? validateOptionalUrl(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }

    if (extractVideoId(value) == null) {
      return 'Please enter a valid YouTube video URL.';
    }

    return null;
  }

  static String watchUrl(String videoId) {
    if (!isValidVideoId(videoId)) {
      throw ArgumentError('Invalid YouTube video ID.');
    }

    return 'https://www.youtube.com/watch?v=$videoId';
  }
}
