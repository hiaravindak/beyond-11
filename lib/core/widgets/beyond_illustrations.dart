import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

enum BeyondIllustrationType {
  pitch,
  squad,
  stats,
  updates,
  trophy,
  offline,
}

/// Minimal geometric vector sports illustration rendered via [CustomPainter].
///
/// Uses Midnight Navy, Championship Gold, and Slate Navy with consistent
/// 1.8px stroke weights and zero external asset overhead.
class BeyondIllustration extends StatelessWidget {
  const BeyondIllustration({
    super.key,
    required this.type,
    this.size = 76,
  });

  final BeyondIllustrationType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BeyondIllustrationPainter(
          type: type,
          isDark: isDark,
        ),
      ),
    );
  }
}

class _BeyondIllustrationPainter extends CustomPainter {
  const _BeyondIllustrationPainter({
    required this.type,
    required this.isDark,
  });

  final BeyondIllustrationType type;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final primary = isDark ? AppColors.warmIvory : AppColors.navyPrimary;
    final secondary = isDark ? AppColors.darkTextSecondary : AppColors.navySurface;
    const gold = AppColors.goldPrimary;

    final bgPaint = Paint()
      ..color = gold.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;

    final strokePrimary = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final strokeGold = Paint()
      ..color = gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillGold = Paint()
      ..color = gold
      ..style = PaintingStyle.fill;

    final strokeMuted = Paint()
      ..color = secondary.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    // Subtle geometric backdrop circle
    canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.42, bgPaint);

    switch (type) {
      case BeyondIllustrationType.pitch:
        // Three cricket stumps + bails + crease line
        canvas.drawLine(
          Offset(w * 0.22, h * 0.72),
          Offset(w * 0.78, h * 0.72),
          strokeMuted,
        );
        for (final x in [w * 0.38, w * 0.50, w * 0.62]) {
          canvas.drawLine(
            Offset(x, h * 0.72),
            Offset(x, h * 0.30),
            strokePrimary,
          );
        }
        // Bails in Championship Gold
        canvas.drawLine(
          Offset(w * 0.36, h * 0.29),
          Offset(w * 0.49, h * 0.29),
          strokeGold,
        );
        canvas.drawLine(
          Offset(w * 0.51, h * 0.29),
          Offset(w * 0.64, h * 0.29),
          strokeGold,
        );
      case BeyondIllustrationType.squad:
        // Minimal jersey / crest silhouette
        final path = Path()
          ..moveTo(w * 0.34, h * 0.28)
          ..lineTo(w * 0.22, h * 0.40)
          ..lineTo(w * 0.30, h * 0.46)
          ..lineTo(w * 0.34, h * 0.42)
          ..lineTo(w * 0.34, h * 0.72)
          ..lineTo(w * 0.66, h * 0.72)
          ..lineTo(w * 0.66, h * 0.42)
          ..lineTo(w * 0.70, h * 0.46)
          ..lineTo(w * 0.78, h * 0.40)
          ..lineTo(w * 0.66, h * 0.28)
          ..quadraticBezierTo(w * 0.50, h * 0.35, w * 0.34, h * 0.28);
        canvas.drawPath(path, strokePrimary);
        // Gold stripe on chest
        canvas.drawLine(
          Offset(w * 0.40, h * 0.50),
          Offset(w * 0.60, h * 0.50),
          strokeGold,
        );
      case BeyondIllustrationType.stats:
        // Baseline + 3 ascending editorial bars
        canvas.drawLine(
          Offset(w * 0.24, h * 0.70),
          Offset(w * 0.76, h * 0.70),
          strokeMuted,
        );
        canvas.drawRect(
          Rect.fromLTWH(w * 0.30, h * 0.52, w * 0.09, h * 0.18),
          strokePrimary,
        );
        canvas.drawRect(
          Rect.fromLTWH(w * 0.455, h * 0.40, w * 0.09, h * 0.30),
          strokePrimary,
        );
        canvas.drawRect(
          Rect.fromLTWH(w * 0.61, h * 0.28, w * 0.09, h * 0.42),
          strokeGold,
        );
      case BeyondIllustrationType.updates:
        // Minimal editorial card / signal waves
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.26, h * 0.32, w * 0.48, h * 0.36),
            const Radius.circular(6),
          ),
          strokePrimary,
        );
        canvas.drawLine(
          Offset(w * 0.34, h * 0.44),
          Offset(w * 0.58, h * 0.44),
          strokeGold,
        );
        canvas.drawLine(
          Offset(w * 0.34, h * 0.54),
          Offset(w * 0.66, h * 0.54),
          strokeMuted,
        );
        canvas.drawCircle(Offset(w * 0.72, h * 0.34), 4.5, fillGold);
      case BeyondIllustrationType.trophy:
        // Minimal championship cup
        final cup = Path()
          ..moveTo(w * 0.34, h * 0.28)
          ..lineTo(w * 0.66, h * 0.28)
          ..lineTo(w * 0.60, h * 0.54)
          ..quadraticBezierTo(w * 0.50, h * 0.60, w * 0.40, h * 0.54)
          ..close();
        canvas.drawPath(cup, strokeGold);
        canvas.drawLine(
          Offset(w * 0.50, h * 0.58),
          Offset(w * 0.50, h * 0.70),
          strokePrimary,
        );
        canvas.drawLine(
          Offset(w * 0.38, h * 0.70),
          Offset(w * 0.62, h * 0.70),
          strokePrimary,
        );
      case BeyondIllustrationType.offline:
        // Minimal broken link / offline node
        canvas.drawCircle(Offset(w * 0.36, h * 0.50), 9, strokePrimary);
        canvas.drawCircle(Offset(w * 0.64, h * 0.50), 9, strokeGold);
        canvas.drawLine(
          Offset(w * 0.46, h * 0.40),
          Offset(w * 0.54, h * 0.60),
          strokeMuted,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _BeyondIllustrationPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.isDark != isDark;
}
