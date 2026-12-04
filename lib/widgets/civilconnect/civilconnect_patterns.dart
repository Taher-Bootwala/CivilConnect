// CivilConnect Architectural Patterns & Animated Success Checkmark Painters

import 'package:flutter/material.dart';
import '../../core/civilconnect_tokens.dart';

/// Subtle architectural blueprint grid & dot motif for editorial banners and headers
class ArchitecturalGridPainter extends CustomPainter {
  final Color lineColor;
  final double step;
  final bool showCrosshairs;

  const ArchitecturalGridPainter({
    this.lineColor = const Color(0x14141414),
    this.step = 28.0,
    this.showCrosshairs = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;

    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }

    if (showCrosshairs) {
      final dotPaint = Paint()
        ..color = lineColor.withValues(alpha: (lineColor.a * 1.6).clamp(0.0, 1.0))
        ..style = PaintingStyle.fill;
      for (double x = step * 2; x < size.width; x += step * 3) {
        for (double y = step * 2; y < size.height; y += step * 3) {
          canvas.drawCircle(Offset(x, y), 1.8, dotPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant ArchitecturalGridPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor ||
      oldDelegate.step != step ||
      oldDelegate.showCrosshairs != showCrosshairs;
}

/// Subtle dotted editorial matrix accent
class DottedMatrixPainter extends CustomPainter {
  final Color dotColor;
  final double spacing;

  const DottedMatrixPainter({
    this.dotColor = const Color(0x22141414),
    this.spacing = 14.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = dotColor
      ..style = PaintingStyle.fill;
    for (double x = 4; x < size.width; x += spacing) {
      for (double y = 4; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.6, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant DottedMatrixPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor || oldDelegate.spacing != spacing;
}

/// Animated Verification Checkmark (600 ms) for successful authentication/OTP
class CivilConnectSuccessCheckmark extends StatefulWidget {
  final double size;
  final String? label;

  const CivilConnectSuccessCheckmark({
    super.key,
    this.size = 76,
    this.label,
  });

  @override
  State<CivilConnectSuccessCheckmark> createState() =>
      _CivilConnectSuccessCheckmarkState();
}

class _CivilConnectSuccessCheckmarkState
    extends State<CivilConnectSuccessCheckmark> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: CivilConnectDurations.successfulVerification,
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = CivilConnectMotion.reduceMotion(context);
    final effectiveAnimation = reduce
        ? const AlwaysStoppedAnimation<double>(1.0)
        : CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

    return Semantics(
      label: widget.label ?? 'Verification successful',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: effectiveAnimation,
            builder: (context, _) {
              final t = effectiveAnimation.value;
              final circleScale = (t / 0.45).clamp(0.0, 1.0);
              final checkProgress = ((t - 0.35) / 0.65).clamp(0.0, 1.0);
              return Transform.scale(
                scale: 0.75 + (0.25 * circleScale),
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    color: CivilConnectColors.success,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: CivilConnectColors.carbonBlack,
                      width: 2.5,
                    ),
                  ),
                  child: CustomPaint(
                    painter: _CheckStrokePainter(progress: checkProgress),
                  ),
                ),
              );
            },
          ),
          if (widget.label != null) ...[
            const SizedBox(height: 14),
            Text(
              widget.label!,
              style: CivilConnectTypography.cardTitle(
                color: CivilConnectColors.carbonBlack,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

class _CheckStrokePainter extends CustomPainter {
  final double progress;

  const _CheckStrokePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final p1 = Offset(size.width * 0.28, size.height * 0.52);
    final p2 = Offset(size.width * 0.44, size.height * 0.68);
    final p3 = Offset(size.width * 0.74, size.height * 0.35);

    final path = Path()..moveTo(p1.dx, p1.dy);
    if (progress <= 0.45) {
      final segT = progress / 0.45;
      path.lineTo(
        p1.dx + (p2.dx - p1.dx) * segT,
        p1.dy + (p2.dy - p1.dy) * segT,
      );
    } else {
      path.lineTo(p2.dx, p2.dy);
      final segT = (progress - 0.45) / 0.55;
      path.lineTo(
        p2.dx + (p3.dx - p2.dx) * segT,
        p2.dy + (p3.dy - p2.dy) * segT,
      );
    }

    final paint = Paint()
      ..color = CivilConnectColors.pureWhite
      ..strokeWidth = 4.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CheckStrokePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
