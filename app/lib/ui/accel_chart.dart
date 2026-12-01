import 'package:material_ui/material_ui.dart';

import '../gen/proto/fleetpulse/v1/fleetpulse.pb.dart';
import 'theme.dart';

/// Live acceleration chart of the module: each summary window as a
/// vertical min–max bar (longitudinal blue, lateral pale) and its mean as a
/// line; ±limit g, values beyond are clipped and marked at the edge.
class AccelChart extends StatelessWidget {
  const AccelChart({super.key, required this.summaries, this.limitG = 1.0, this.height = 200});
  final List<Summary> summaries;
  final double limitG;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: CustomPaint(painter: _ChartPainter(summaries, limitG), size: Size.infinite),
  );
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.data, this.limit);
  final List<Summary> data;
  final double limit;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 34.0;
    final w = size.width - left, h = size.height;
    double y(double g) => h / 2 - (g.clamp(-limit, limit) / limit) * (h / 2 - 4);

    final grid = Paint()
      ..color = Palette.line.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    final label = TextStyle(fontSize: 12, color: Palette.text3);
    for (final g in [-limit, -limit / 2, 0.0, limit / 2, limit]) {
      canvas.drawLine(Offset(left, y(g)), Offset(size.width, y(g)), grid);
      final tp = TextPainter(
        text: TextSpan(text: g.toStringAsFixed(1), style: label),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y(g) - tp.height / 2));
    }
    if (data.isEmpty) return;
    final step = w / data.length;
    final bar = step.clamp(1.0, 6.0);
    final long = Paint()
      ..color = Palette.blue.withValues(alpha: 0.55)
      ..strokeWidth = bar;
    final lat = Paint()
      ..color = Palette.paleBlue.withValues(alpha: 0.8)
      ..strokeWidth = bar;
    final clipDot = Paint()..color = Palette.alarm;
    final pLong = Path(), pLat = Path();
    for (var i = 0; i < data.length; i++) {
      final s = data[i];
      final x = left + step * (i + 0.5);
      canvas
        ..drawLine(Offset(x, y(s.aLatMin)), Offset(x, y(s.aLatMax)), lat)
        ..drawLine(Offset(x, y(s.aLongMin)), Offset(x, y(s.aLongMax)), long);
      if (s.aPeak > limit) canvas.drawCircle(Offset(x, 5), 3, clipDot);
      (i == 0 ? pLong.moveTo : pLong.lineTo)(x, y(s.aLongMean));
      (i == 0 ? pLat.moveTo : pLat.lineTo)(x, y(s.aLatMean));
    }
    canvas
      ..drawPath(
        pLat,
        Paint()
          ..color = Palette.paleBlue
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      )
      ..drawPath(
        pLong,
        Paint()
          ..color = Palette.blue
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => old.data != data || old.data.length != data.length;
}
