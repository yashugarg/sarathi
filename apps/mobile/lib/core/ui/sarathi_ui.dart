import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Building blocks shared by every screen of the redesign (design canvas "Sarathi app screens").

/// A section title above a [SectionCard].
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

/// A white rounded card holding one section's rows.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.children, this.padding});
  final List<Widget> children;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding ?? const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
}

/// A coloured panel with one big number and up to two smaller figures under it
/// (season profit, a worker's balance).
class HeroPanel extends StatelessWidget {
  const HeroPanel({
    super.key,
    required this.color,
    required this.icon,
    required this.label,
    required this.value,
    this.valueKey,
    this.parts = const [],
  });
  final Color color;
  final IconData icon;
  final String label, value;
  final Key? valueKey;

  /// (icon, label, value) shown side by side under the big number.
  final List<(IconData, String, String)> parts;

  static const _light = Color(0xFFDCE6F2);

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: _light, size: 22),
            const SizedBox(width: 6),
            Expanded(child: Text(label, style: const TextStyle(color: _light, fontSize: 16))),
          ]),
          Text(
            value,
            key: valueKey,
            style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800),
          ),
          if (parts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(children: [
              for (final (i, p) in parts.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Row(children: [
                    Icon(p.$1, color: _light, size: 20),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.$2, style: const TextStyle(color: _light, fontSize: 16)),
                        Text(p.$3,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ]),
                ),
              ],
            ]),
          ],
        ]),
      );
}

/// Sarathi's mark: the leaf tile beside the app name (Home header, sign-in, splash).
class SarathiMark extends StatelessWidget {
  const SarathiMark({super.key, this.size = 36});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: SarathiColors.brand,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(Icons.spa, color: SarathiColors.ground, size: size * 0.6),
      );
}
