import 'package:material_ui/material_ui.dart';

import '../gen/config.dart';
import 'theme.dart';

/// A rounded section with a blue title (as in the CANLOG app).
class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.trailing, required this.children});

  final String? title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
    decoration: BoxDecoration(color: Palette.tile, borderRadius: BorderRadius.circular(20)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(child: Text(title!, style: Theme.of(context).textTheme.titleMedium)),
                ?trailing,
              ],
            ),
          ),
        ...children,
      ],
    ),
  );
}

/// A large number with its label under it.
class BigValue extends StatelessWidget {
  const BigValue(this.value, this.label, {super.key, this.color});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          value,
          maxLines: 1,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w600,
            color: color ?? Palette.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      Text(label, style: TextStyle(fontSize: 15, color: Palette.text3)),
    ],
  );
}

/// A rounded status chip.
class Chip2 extends StatelessWidget {
  const Chip2(this.label, {super.key, required this.on, this.color});
  final String label;
  final bool on;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(right: 8, bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: on ? (color ?? Palette.blue) : Palette.paleFill,
      borderRadius: BorderRadius.circular(brand.shape.buttonRadiusPx.toDouble()),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: on ? Palette.onPrimary : Palette.text2),
    ),
  );
}

/// A big status dot with a soft glow (as the CANLOG recording indicator).
class StatusDot extends StatelessWidget {
  const StatusDot(this.color, {super.key});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 26,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 12, spreadRadius: 2)],
    ),
  );
}
