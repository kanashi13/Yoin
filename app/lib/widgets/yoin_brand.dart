import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

class YoinMark extends StatelessWidget {
  const YoinMark({
    super.key,
    this.size = 56,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _YoinMarkPainter(dark: dark),
      ),
    );
  }
}

class _YoinMarkPainter extends CustomPainter {
  const _YoinMarkPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = size.width * 0.24;

    final background = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? const [
                Color(0xFF30234F),
                Color(0xFF151426),
              ]
            : const [
                Color(0xFFEDE2FA),
                Color(0xFFFFF5FB),
              ],
      ).createShader(rect);

    final border = Paint()
      ..color = dark
          ? YoinColors.primaryLight.withValues(alpha: 0.65)
          : YoinColors.lightPrimary.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.025;

    final shape = RRect.fromRectAndRadius(
      rect.deflate(size.width * 0.025),
      Radius.circular(radius),
    );

    canvas.drawRRect(shape, background);
    canvas.drawRRect(shape, border);

    final centerY = size.height * 0.53;
    final wavePaint = Paint()
      ..color = dark ? YoinColors.primaryLight : YoinColors.lightPrimary
      ..strokeWidth = size.width * 0.025
      ..strokeCap = StrokeCap.round;

    const heights = [
      0.10,
      0.18,
      0.30,
      0.16,
      0.40,
      0.24,
      0.13,
      0.28,
      0.42,
      0.20,
      0.12,
      0.26,
      0.16,
    ];

    final startX = size.width * 0.13;
    final step = size.width * 0.057;

    for (var i = 0; i < heights.length; i++) {
      final x = startX + i * step;
      final h = size.height * heights[i];

      canvas.drawLine(
        Offset(x, centerY - h),
        Offset(x, centerY + h),
        wavePaint,
      );
    }

    final yPaint = Paint()
      ..color = dark ? YoinColors.moonlight : YoinColors.lightText
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.075
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final yPath = Path()
      ..moveTo(size.width * 0.30, size.height * 0.22)
      ..lineTo(size.width * 0.49, size.height * 0.48)
      ..lineTo(size.width * 0.76, size.height * 0.18)
      ..moveTo(size.width * 0.49, size.height * 0.48)
      ..lineTo(size.width * 0.35, size.height * 0.79);

    canvas.drawPath(yPath, yPaint);

    final petalPaint = Paint()
      ..color = dark ? YoinColors.sakura : YoinColors.lightSakura;

    final flowerCenter = Offset(
      size.width * 0.78,
      size.height * 0.79,
    );

    for (var i = 0; i < 5; i++) {
      final angle = i * math.pi * 2 / 5;
      final petalCenter = flowerCenter +
          Offset(
            math.cos(angle) * size.width * 0.075,
            math.sin(angle) * size.height * 0.075,
          );

      canvas.drawCircle(
        petalCenter,
        size.width * 0.045,
        petalPaint,
      );
    }

    canvas.drawCircle(
      flowerCenter,
      size.width * 0.035,
      Paint()..color = dark ? YoinColors.moonlight : Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _YoinMarkPainter oldDelegate) {
    return oldDelegate.dark != dark;
  }
}

class YoinBrandHeader extends StatelessWidget {
  const YoinBrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Container(
      height: 132,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.28),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [
                  Color(0xFF282044),
                  Color(0xFF171426),
                  Color(0xFF10101D),
                ]
              : const [
                  Color(0xFFF0E6FA),
                  Color(0xFFFFF5FA),
                  Color(0xFFF9F3FC),
                ],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _MoonlightPainter(dark: dark),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 22,
              vertical: 12,
            ),
            child: Row(
              children: [
                const YoinMark(size: 76),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Yoin',
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontSize: 36,
                          height: 1.1,
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.w500,
                          color: dark
                              ? YoinColors.moonlight
                              : YoinColors.lightText,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Some voices fade. Their echoes remain.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: dark
                              ? YoinColors.primaryLight
                              : YoinColors.lightPrimary,
                          fontStyle: FontStyle.italic,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '余韻  ·  The lingering echo',
                        style: text.labelSmall?.copyWith(
                          color:
                              dark ? YoinColors.sakura : YoinColors.lightSakura,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.nightlight_round,
                  size: 30,
                  color: dark
                      ? YoinColors.primaryLight.withValues(alpha: 0.8)
                      : YoinColors.lightPrimary.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MoonlightPainter extends CustomPainter {
  const _MoonlightPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final moonPaint = Paint()
      ..color = (dark ? YoinColors.moonlight : YoinColors.lightSakura)
          .withValues(alpha: dark ? 0.12 : 0.16);

    final moonCenter = Offset(
      size.width * 0.91,
      size.height * 0.18,
    );

    canvas.drawCircle(moonCenter, size.height * 0.43, moonPaint);

    final glowPaint = Paint()
      ..color = (dark ? YoinColors.primaryLight : YoinColors.lightPrimary)
          .withValues(alpha: 0.08)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);

    canvas.drawCircle(
      Offset(size.width * 0.88, size.height * 0.9),
      size.height * 0.55,
      glowPaint,
    );

    final wavePaint = Paint()
      ..color = (dark ? YoinColors.primaryLight : YoinColors.lightPrimary)
          .withValues(alpha: 0.23)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final wave = Path();

    for (var i = 0; i <= 80; i++) {
      final x = size.width * i / 80;
      final y = size.height * 0.78 + math.sin(i * 0.38) * size.height * 0.035;

      if (i == 0) {
        wave.moveTo(x, y);
      } else {
        wave.lineTo(x, y);
      }
    }

    canvas.drawPath(wave, wavePaint);

    final petalPaint = Paint()
      ..color = (dark ? YoinColors.sakura : YoinColors.lightSakura)
          .withValues(alpha: 0.75);

    for (final point in [
      Offset(size.width * 0.78, size.height * 0.22),
      Offset(size.width * 0.84, size.height * 0.36),
      Offset(size.width * 0.94, size.height * 0.48),
      Offset(size.width * 0.72, size.height * 0.42),
    ]) {
      canvas.save();
      canvas.translate(point.dx, point.dy);
      canvas.rotate(math.pi / 4);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: 5,
          height: 9,
        ),
        petalPaint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _MoonlightPainter oldDelegate) {
    return oldDelegate.dark != dark;
  }
}
