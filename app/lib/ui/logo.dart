import 'package:material_ui/material_ui.dart';

import '../gen/config.dart';
import 'theme.dart';

/// The FleetPulse mark: two sails (a fleet) on a pale-blue disc (config/brand.yaml, the
/// same source as assets/brand/*.svg and the launcher icons), drawn in its
/// 128 x 128 box.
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

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / _box;
    Path sail(List<double> xy) {
      final p = Path()..moveTo(xy[0] * k, xy[1] * k);
      for (var i = 2; i + 5 < xy.length; i += 6) {
        p.cubicTo(xy[i] * k, xy[i + 1] * k, xy[i + 2] * k, xy[i + 3] * k, xy[i + 4] * k, xy[i + 5] * k);
      }
      return p..close();
    }

    canvas
      ..drawCircle(Offset(_box / 2 * k, _box / 2 * k), brand.logo.markDiscR * k, Paint()..color = hex(brand.logo.disc))
      ..drawPath(sail(brand.logo.markSailBack), Paint()..color = hex(brand.logo.sailBack))
      ..drawPath(sail(brand.logo.markSail), Paint()..color = hex(brand.logo.sail));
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
