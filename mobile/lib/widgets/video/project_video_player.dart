import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../core/utils/youtube_utils.dart';

class ProjectVideoPlayer extends StatefulWidget {
  final String videoId;

  const ProjectVideoPlayer({super.key, required this.videoId});

  @override
  State<ProjectVideoPlayer> createState() => _ProjectVideoPlayerState();
}

class _ProjectVideoPlayerState extends State<ProjectVideoPlayer> {
  YoutubePlayerController? _controller;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  void _initializePlayer() {
    if (!YouTubeUtils.isValidVideoId(widget.videoId)) {
      return;
    }

    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: false,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant ProjectVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.videoId != widget.videoId) {
      _controller?.close();
      _controller = null;
      _initializePlayer();
    }
  }

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  Future<void> _openOnYouTube() async {
    try {
      final opened = await launchUrl(
        Uri.parse(YouTubeUtils.watchUrl(widget.videoId)),
        mode: LaunchMode.platformDefault,
      );

      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open YouTube.')),
        );
      }
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Unable to open YouTube.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    if (controller == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Invalid YouTube video.'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: YoutubePlayer(
            key: ValueKey(widget.videoId),
            controller: controller,
            aspectRatio: 16 / 9,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _openOnYouTube,
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Watch on YouTube'),
          ),
        ),
      ],
    );
  }
}
