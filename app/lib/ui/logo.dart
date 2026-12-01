import 'package:material_ui/material_ui.dart';

import '../gen/config.dart';
import 'theme.dart';

/// The FleetPulse mark: the polygons of config/brand.yaml (the same source
/// as assets/brand/*.svg), drawn in their 128 x 128 box.
class FleetPulseMark extends StatelessWidget {
  const FleetPulseMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _MarkPainter()),
  );
}

class _MarkPainter extends CustomPainter {
  static const _box = 128.0;

  Path _polygon(List<double> xy, double k) {
    final p = Path()..moveTo(xy[0] * k, xy[1] * k);
    for (var i = 2; i < xy.length; i += 2) {
      p.lineTo(xy[i] * k, xy[i + 1] * k);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / _box;
    final light = Paint()..color = hex(brand.logo.bandLight);
    final dark = Paint()..color = hex(brand.logo.bandDark);
    canvas
      ..drawPath(_polygon(brand.logo.markBand, k), light)
      ..drawPath(_polygon(brand.logo.markUpperArm, k), light)
      ..drawPath(_polygon(brand.logo.markLowerArm, k), dark);
  }

  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) => false;
}

/// Mark + "FleetPulse" wordmark (Fleet grey, Pulse blue), as logo_horizontal.svg.
class FleetPulseLogo extends StatelessWidget {
  const FleetPulseLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      FleetPulseMark(size: size),
      SizedBox(width: size * 0.25),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Fleet',
                  style: TextStyle(color: hex(brand.logo.wordmarkFleet)),
                ),
                TextSpan(
                  text: 'Pulse',
                  style: TextStyle(color: hex(brand.logo.wordmarkPulse)),
                ),
              ],
            ),
            style: TextStyle(fontSize: size * 0.7, fontWeight: FontWeight.w700, letterSpacing: 0.3),
          ),
        ),
      ),
    ],
  );
}
