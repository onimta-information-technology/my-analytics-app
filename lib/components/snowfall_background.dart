import 'dart:math' as math;

import 'package:ballys_reservation_app/core/chat_colors.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:lottie/lottie.dart';

/// Falling snow behind [child], shown only in December.
///
/// Two layers fall together: the home screen's Lottie snow, and a field of
/// small painted flakes that fills in between its bigger ones. Both are
/// painted under the child, so they drift across the background and
/// wallpaper but pass behind message bubbles and list rows instead of over
/// the text. Outside December, or when the device asks for reduced motion,
/// this is just [child] and nothing animates.
class SnowfallBackground extends StatefulWidget {
  const SnowfallBackground({super.key, required this.child});

  final Widget child;

  static bool isSnowSeason([DateTime? now]) =>
      (now ?? DateTime.now()).month == DateTime.december;

  @override
  State<SnowfallBackground> createState() => _SnowfallBackgroundState();
}

class _SnowfallBackgroundState extends State<SnowfallBackground>
    with SingleTickerProviderStateMixin {
  /// Decided once, so the widget tree above [child] keeps the same shape for
  /// the life of the screen and the child never loses its state (scroll
  /// position, etc.) by being re-parented.
  late final bool _inSeason = SnowfallBackground.isSnowSeason();

  /// Seconds since the painted snow started. The painter listens to this
  /// directly, so a frame repaints only the snow layer and never rebuilds the
  /// screen.
  final ValueNotifier<double> _time = ValueNotifier<double>(0);

  Ticker? _ticker;
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inSeason) return;

    final shouldRun = !MediaQuery.disableAnimationsOf(context);
    if (shouldRun == _running) return;
    _running = shouldRun;

    if (shouldRun) {
      _ticker ??= createTicker(
        (elapsed) => _time.value = elapsed.inMicroseconds / 1e6,
      );
      _ticker!.start();
    } else {
      _ticker?.stop();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_inSeason) return widget.child;

    return Stack(
      fit: StackFit.passthrough,
      children: [
        // Always present (empty when reduced motion is on) so the child stays
        // at the same index and keeps its element.
        Positioned.fill(
          child: _running
              ? IgnorePointer(
                  // Both layers repaint every frame; the boundary keeps that
                  // from repainting the list on top of them.
                  child: RepaintBoundary(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          painter: _SnowPainter(
                            time: _time,
                            color: ChatColors.isDark
                                ? Colors.white
                                : const Color(0xFF9FBCD6),
                          ),
                        ),
                        Lottie.asset(
                          'assets/events/snow.json',
                          fit: BoxFit.cover,
                          repeat: true,
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        widget.child,
      ],
    );
  }
}

class _Flake {
  const _Flake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.swayAmplitude,
    required this.swayFrequency,
    required this.phase,
    required this.opacity,
  });

  /// Starting position as a fraction of the width / fall distance.
  final double x;
  final double y;
  final double radius;

  /// Fall speed in logical pixels per second.
  final double speed;
  final double swayAmplitude;
  final double swayFrequency;
  final double phase;
  final double opacity;
}

class _SnowPainter extends CustomPainter {
  _SnowPainter({required this.time, required this.color})
    : super(repaint: time);

  final ValueListenable<double> time;
  final Color color;

  /// Roughly one flake per this many square logical pixels, so a tablet gets
  /// a denser field than a phone instead of the same few flakes spread thin.
  static const double _areaPerFlake = 7000;
  static const int _minFlakes = 20;

  /// Flakes start above the top edge and finish below the bottom one, so
  /// they slide in and out rather than popping into view.
  static const double _margin = 8;

  /// Generated once from a fixed seed: every position is a pure function of
  /// time, so the field doesn't jump when the area resizes around the
  /// keyboard.
  static final List<_Flake> _flakes = _generate(120);

  static List<_Flake> _generate(int count) {
    final rnd = math.Random(1225);
    return List.generate(count, (_) {
      final radius = 1.2 + rnd.nextDouble() * 2.2;
      return _Flake(
        x: rnd.nextDouble(),
        y: rnd.nextDouble(),
        radius: radius,
        // Bigger flakes fall faster, which reads as depth.
        speed: 14 + radius * 11 + rnd.nextDouble() * 10,
        swayAmplitude: 6 + rnd.nextDouble() * 16,
        swayFrequency: 0.4 + rnd.nextDouble() * 0.9,
        phase: rnd.nextDouble() * math.pi * 2,
        opacity: 0.45 + rnd.nextDouble() * 0.5,
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.clipRect(Offset.zero & size);

    final t = time.value;
    final count = (size.width * size.height / _areaPerFlake).round().clamp(
      _minFlakes,
      _flakes.length,
    );
    final travel = size.height + _margin * 2;
    final paint = Paint()..isAntiAlias = true;

    for (var i = 0; i < count; i++) {
      final f = _flakes[i];
      final y = (f.y * travel + f.speed * t) % travel - _margin;
      final x =
          f.x * size.width +
          math.sin(t * f.swayFrequency + f.phase) * f.swayAmplitude;
      paint.color = color.withValues(alpha: color.a * f.opacity);
      canvas.drawCircle(Offset(x, y), f.radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.time != time;
}
