import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// The 3-hexagon Hive CE honeycomb mark from `.github/logo_transparent.svg`.
class HiveCeLogo extends StatelessWidget {
  final double size;

  const HiveCeLogo({super.key, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _HiveCeLogoPainter()),
    );
  }
}

class _HiveCeLogoPainter extends CustomPainter {
  static const double _viewBoxSize = 150;
  static const double _outerRadius = 41;
  static const double _outerCorner = 9;
  static const double _innerRadius = 18;
  static const _innerCorner = 4.5;
  static const double _cutoutRadius = 21;
  static const double _cutoutCorner = 5;

  static const _topCenter = Offset(75, 41);
  static const _bottomLeftCenter = Offset(35.74, 109);
  static const _bottomRightCenter = Offset(114.26, 109);

  const _HiveCeLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / _viewBoxSize;
    final dx = (size.width - _viewBoxSize * scale) / 2;
    final dy = (size.height - _viewBoxSize * scale) / 2;

    canvas
      ..save()
      ..translate(dx, dy)
      ..scale(scale);

    // Top hexagon + inner highlight
    canvas.drawPath(
      _roundedHexagon(_topCenter, _outerRadius, _outerCorner),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(40, 0.33),
          const Offset(110, 80.33),
          const [Color(0xFFFDE047), Color(0xFFF59E0B)],
        ),
    );
    canvas.drawPath(
      _roundedHexagon(_topCenter, _innerRadius, _innerCorner),
      Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.45),
    );

    // Bottom-left hexagon + inner shadow
    canvas.drawPath(
      _roundedHexagon(_bottomLeftCenter, _outerRadius, _outerCorner),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 70.33),
          const Offset(71, 148.33),
          const [Color(0xFFF59E0B), Color(0xFFD97706)],
        ),
    );
    canvas.drawPath(
      _roundedHexagon(_bottomLeftCenter, _innerRadius, _innerCorner),
      Paint()..color = const Color(0xFF92400E).withValues(alpha: 0.26),
    );

    // Bottom-right hexagon with hollow inner cutout
    final bottomRightPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addPath(
        _roundedHexagon(_bottomRightCenter, _outerRadius, _outerCorner),
        Offset.zero,
      )
      ..addPath(
        _roundedHexagon(_bottomRightCenter, _cutoutRadius, _cutoutCorner),
        Offset.zero,
      );
    canvas.drawPath(
      bottomRightPath,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(79, 70.33),
          const Offset(150, 148.33),
          const [Color(0xFFFBBF24), Color(0xFFEA580C)],
        ),
    );

    canvas.restore();
  }

  static Path _roundedHexagon(Offset center, double radius, double corner) {
    final vertices = List.generate(6, (i) {
      final angle = -math.pi / 2 + i * math.pi / 3;
      return Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
    });

    final path = Path();
    for (var i = 0; i < 6; i++) {
      final prev = vertices[(i + 5) % 6];
      final curr = vertices[i];
      final next = vertices[(i + 1) % 6];

      final before = curr - (curr - prev) * (corner / radius);
      final after = curr + (next - curr) * (corner / radius);

      if (i == 0) {
        path.moveTo(before.dx, before.dy);
      } else {
        path.lineTo(before.dx, before.dy);
      }
      path.quadraticBezierTo(curr.dx, curr.dy, after.dx, after.dy);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
