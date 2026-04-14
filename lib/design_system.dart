import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class HutTheme {
  static const Color deepBlue = Color(0xFF0B1F3B);
  static const Color accentBlue = Color(0xFF4A90D9);
  static const Color glowBlue = Color(0xFF64B5F6);
  static const Color white = Color(0xFFFFFFFF);
  static const Color glassWhite = Color(0x1AFFFFFF);

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: deepBlue,
      textTheme: GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme),
      colorScheme: const ColorScheme.dark(
        primary: accentBlue,
        secondary: glowBlue,
        surface: Color(0xFF142F52),
      ),
    );
  }

  static BoxDecoration glassDecoration({double blur = 10.0, double radius = 24.0}) {
    return BoxDecoration(
      color: Colors.white.withOpacity(0.05),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Colors.white.withOpacity(0.1)),
    );
  }

  static TextStyle headerStyle({double fontSize = 48}) {
    return GoogleFonts.spaceGrotesk(
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      color: white,
      height: 0.9,
      letterSpacing: -1,
    );
  }
}

class HutBackground extends StatelessWidget {
  final Widget child;
  const HutBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Base Gradient
        Positioned.fill(
          child: Container(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.2),
                radius: 1.5,
                colors: [
                  Color(0xFF1A3860),
                  HutTheme.deepBlue,
                ],
              ),
            ),
          ),
        ),
        // Doodles Layer
        Positioned.fill(
          child: Opacity(
            opacity: 0.15,
            child: CustomPaint(
              painter: DoodlePainter(),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class DoodlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final random = math.Random(42); // Seed for deterministic doodles

    for (var i = 0; i < 15; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final type = random.nextInt(4);

      switch (type) {
        case 0: // Circle
          canvas.drawCircle(Offset(x, y), 10 + random.nextDouble() * 20, paint);
          break;
        case 1: // X
          const s = 15.0;
          canvas.drawLine(Offset(x - s, y - s), Offset(x + s, y + s), paint);
          canvas.drawLine(Offset(x + s, y - s), Offset(x - s, y + s), paint);
          break;
        case 2: // Squiggle
          final path = Path()..moveTo(x, y);
          for (var j = 0; j < 3; j++) {
            path.quadraticBezierTo(
              x + (j + 1) * 10,
              y + (j % 2 == 0 ? 10 : -10),
              x + (j + 1) * 20,
              y,
            );
          }
          canvas.drawPath(path, paint);
          break;
        case 3: // Triangle
          final path = Path()
            ..moveTo(x, y - 15)
            ..lineTo(x + 15, y + 15)
            ..lineTo(x - 15, y + 15)
            ..close();
          canvas.drawPath(path, paint);
          break;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
