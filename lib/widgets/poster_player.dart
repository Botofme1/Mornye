import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mornye/providers/music_player_provider.dart';
import 'package:mornye/utils/string_utils.dart' show formatClock;
import 'package:mornye/widgets/player_artwork.dart';

/// "Poster" Now Playing for computers: the cover cut by a curve, the progress
/// bar running along that curve, then the lyrics with the buttons beside them.
class PosterPlayer extends ConsumerStatefulWidget {
  const PosterPlayer({
    super.key,
    required this.mediaItem,
    required this.lyrics,
    required this.onMinimize,
    required this.onQueue,
  });

  final MediaItem mediaItem;
  final Widget lyrics;
  final VoidCallback onMinimize;
  final VoidCallback onQueue;

  @override
  ConsumerState<PosterPlayer> createState() => _PosterPlayerState();
}

class _PosterPlayerState extends ConsumerState<PosterPlayer> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final item = widget.mediaItem;
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF3E5866),
      brightness: Brightness.dark,
    );
    final position = ref.watch(playbackPositionProvider);
    final playing = ref.watch(playbackPlayingProvider);
    final controller = ref.read(musicPlayerControllerProvider);
    final duration = item.duration ?? Duration.zero;
    final progress =
        _drag ??
        (duration == Duration.zero
            ? 0.0
            : (position.inMilliseconds / duration.inMilliseconds).clamp(
                0.0,
                1.0,
              ));
    final shown = duration * progress;
    const time = TextStyle(color: Colors.white70, fontSize: 12);

    return Scaffold(
      backgroundColor: const Color(0xFF364D59),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth;
              final art = box.maxHeight * 0.58;

              void seekTo(double x) => setState(
                () => _drag = (x / width).clamp(0.0, 1.0),
              );
              void release() {
                final value = _drag;
                if (value != null) controller.seek(duration * value);
                setState(() => _drag = null);
              }

              return Column(
                children: [
                  SizedBox(
                    height: art + 36,
                    width: width,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: art,
                          child: ClipPath(
                            clipper: const _CurveClipper(),
                            child: PlayerArtwork(
                              artUri: item.artUri?.toString(),
                              colorScheme: scheme,
                              cacheWidth: 1040,
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTapDown: (d) => seekTo(d.localPosition.dx),
                            onTapUp: (_) => release(),
                            onHorizontalDragUpdate: (d) =>
                                seekTo(d.localPosition.dx),
                            onHorizontalDragEnd: (_) => release(),
                            child: CustomPaint(
                              painter: _CurveBarPainter(progress, art),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 8,
                          bottom: 0,
                          child: Text(formatClock(shown.inSeconds), style: time),
                        ),
                        Positioned(
                          right: 8,
                          top: art * 0.78 - 16,
                          child: Text(
                            '-${formatClock((duration - shown).inSeconds)}',
                            style: time,
                          ),
                        ),
                        Positioned(
                          left: 8,
                          top: 8,
                          child: IconButton.filledTonal(
                            onPressed: widget.onMinimize,
                            icon: const Icon(Icons.keyboard_arrow_down),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      '${item.title} - ${item.artist ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(child: widget.lyrics),
                        SingleChildScrollView(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            spacing: 8,
                            children: [
                              IconButton.filledTonal(
                                onPressed: controller.previous,
                                icon: const Icon(Icons.skip_previous),
                              ),
                              IconButton.filled(
                                onPressed: () =>
                                    controller.togglePlayPause(playing),
                                icon: Icon(
                                  playing ? Icons.pause : Icons.play_arrow,
                                ),
                              ),
                              IconButton.filledTonal(
                                onPressed: controller.next,
                                icon: const Icon(Icons.skip_next),
                              ),
                              IconButton.filledTonal(
                                onPressed: widget.onQueue,
                                icon: const Icon(Icons.queue_music),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The curve the cover ends on, from low at the left to higher at the right.
Path _curve(Size size, double height, double drop) => Path()
  ..moveTo(0, height + drop)
  ..quadraticBezierTo(
    size.width * 0.5,
    height * 0.96 + drop,
    size.width,
    height * 0.78 + drop,
  );

class _CurveClipper extends CustomClipper<Path> {
  const _CurveClipper();

  @override
  Path getClip(Size size) => _curve(size, size.height, 0)
    ..lineTo(size.width, 0)
    ..lineTo(0, 0)
    ..close();

  @override
  bool shouldReclip(_CurveClipper oldClipper) => false;
}

class _CurveBarPainter extends CustomPainter {
  const _CurveBarPainter(this.progress, this.height);

  final double progress;
  final double height;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _curve(size, height, 12);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6
      ..color = Colors.white24;
    canvas.drawPath(path, paint);
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * progress),
        paint..color = const Color(0xFFBBDDFF),
      );
    }
  }

  @override
  bool shouldRepaint(_CurveBarPainter old) =>
      old.progress != progress || old.height != height;
}
