import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/live/live_session.dart';
import '../../core/photo/photo_flow.dart';
import '../../core/protocol/messages.dart';
import '../../core/ui/svg_path_icon.dart';

/// The Crop doctor result (design "Crop doctor result"): the likely problem, why, and what to do,
/// all read from the Diagnosis / Remedy / Escalate payloads. Nothing is computed or invented here.
class CropResult extends ConsumerWidget {
  const CropResult({
    super.key,
    required this.diagnosis,
    required this.remedy,
    required this.escalate,
    required this.speakCardId,
    required this.onCall,
    required this.onBack,
  });

  final Diagnosis? diagnosis;
  final Remedy? remedy;
  final Escalate? escalate;

  /// The card Sarathi reads aloud for "सुनाओ".
  final String? speakCardId;
  final void Function(String phone) onCall;
  final VoidCallback onBack;

  static const _kccPhone = '18001801551';
  static const _ink = SarathiColors.ink;
  static const _muted = SarathiColors.muted;

  static String _lang(BuildContext c) => Localizations.localeOf(c).languageCode;
  static String _loc(LocalisedText t, String lang) => lang == 'hi' ? t.hi : t.en;

  /// 18001801551 -> 1800-180-1551 (the number as the design prints it).
  static String _display(String phone) =>
      phone.length == 11 ? '${phone.substring(0, 4)}-${phone.substring(4, 7)}-${phone.substring(7)}' : phone;

  BoxDecoration get _card => BoxDecoration(
        color: SarathiColors.surface,
        border: Border.all(color: SarathiColors.border),
        borderRadius: BorderRadius.circular(20),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context), lang = _lang(context);
    final crop = AgentStyle.crop;
    final top = diagnosis != null && diagnosis!.candidates.isNotEmpty ? diagnosis!.candidates.first : null;
    final second = diagnosis != null && diagnosis!.candidates.length > 1 ? diagnosis!.candidates[1] : null;
    final topName = top != null ? _loc(top.names, lang) : (remedy != null ? _loc(remedy!.names, lang) : null);
    final photo = ref.watch(lastPhotoProvider);
    final phone = escalate?.helplinePhone ?? _kccPhone;

    return CustomScrollView(slivers: [
      SliverFillRemaining(
        hasScrollBody: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Row(children: [
              CropBackButton(onBack),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.homeCropDoctor,
                      style: const TextStyle(
                          fontSize: 26, height: 1.1, fontWeight: FontWeight.w800, color: _ink)),
                  if (diagnosis != null)
                    Text(_loc(diagnosis!.crop.names, lang),
                        style: const TextStyle(height: 1.62, fontSize: 15, color: _muted)),
                ]),
              ),
            ]),
          ),
          if (topName != null)
            Container(
              margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              padding: const EdgeInsets.all(14),
              decoration: _card,
              child: Row(children: [
                _Thumb(photo, l.cropYourPhoto),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.cropMostLikely, style: const TextStyle(height: 1.62, fontSize: 15, color: _muted)),
                    const SizedBox(height: 2),
                    Text(topName,
                        style: const TextStyle(fontSize: 23, height: 1.15, fontWeight: FontWeight.w800)),
                    if (top != null) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                              color: AgentStyle.mandi.tint, borderRadius: BorderRadius.circular(8)),
                          child: Text(l.cropConfChip(top.confidence),
                              style: TextStyle(height: 1.62, 
                                  fontSize: 15, fontWeight: FontWeight.w700, color: AgentStyle.mandi.ink)),
                        ),
                      ),
                    ],
                  ]),
                ),
              ]),
            ),
          if (top != null) _why(l, lang, top, second),
          if (remedy != null) _todo(context, ref, l, lang, remedy!, crop),
          if (topName == null && escalate != null)
            Container(
              margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: _card,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(l.cardEscalateTitle,
                    style: const TextStyle(height: 1.62, fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(escalate!.speak, style: const TextStyle(height: 1.62, fontSize: 16)),
              ]),
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Material(
                color: crop.ink,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onCall(phone),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 58),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const SvgPathIcon(SvgPathIcon.phone,
                          size: 22, color: Colors.white, strokeWidth: 2.2),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(l.cropExpertLine(_display(phone)),
                            style: const TextStyle(height: 1.62, 
                                fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(l.cropDisclaimer,
                  textAlign: TextAlign.center, style: const TextStyle(height: 1.62, fontSize: 14, color: _muted)),
            ]),
          ),
        ]),
      ),
    ]);
  }

  Widget _why(AppLocalizations l, String lang, Candidate top, Candidate? second) {
    final known = <String>[];
    var unknown = 0;
    for (final m in top.matched) {
      final t = l.cropSymptom(m);
      t.isEmpty ? unknown++ : known.add(t);
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: _card,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l.cropWhy, style: const TextStyle(height: 1.62, fontSize: 18, fontWeight: FontWeight.w800)),
        for (final t in known) ...[const SizedBox(height: 6), _Check(t)],
        if (unknown > 0) ...[const SizedBox(height: 6), _Check(l.cropSymptomCount(unknown))],
        if (second != null) ...[
          const SizedBox(height: 6),
          Text(l.cropSecond(_loc(second.names, lang), second.confidence),
              style: const TextStyle(height: 1.62, fontSize: 15, color: _muted)),
        ],
      ]),
    );
  }

  Widget _todo(BuildContext context, WidgetRef ref, AppLocalizations l, String lang, Remedy r, AgentStyle crop) {
    final dose = r.dose == null ? '' : _loc(r.dose!, lang);
    final timing = r.phiDays == null ? '' : l.cardPhi(r.phiDays!);
    final medicine = [dose, timing].where((s) => s.isNotEmpty).join(' · ');
    final ppe = [l.cropRegNote, for (final p in r.ppe) _loc(p, lang)].join(' · ');
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: _card,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l.cardRemedyActions, style: const TextStyle(height: 1.62, fontSize: 18, fontWeight: FontWeight.w800)),
        for (final (i, a) in r.actions.indexed) ...[
          const SizedBox(height: 8),
          _Line(i == 0 ? l.cropFirstTag : null, crop.ink, crop.tint, _loc(a, lang)),
        ],
        if (medicine.isNotEmpty) ...[
          const SizedBox(height: 8),
          _Line(l.cropMedicineTag, AgentStyle.hisaab.ink, AgentStyle.hisaab.tint, medicine),
        ],
        const SizedBox(height: 8),
        Text(ppe, style: const TextStyle(height: 1.62, fontSize: 14, color: _muted)),
        if (speakCardId != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              onPressed: () => _speak(ref),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const SvgPathIcon(SvgPathIcon.speaker, size: 18, color: _ink),
                const SizedBox(width: 6),
                Text(l.cardSpeak, style: const TextStyle(height: 1.62, fontSize: 16, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }

  void _speak(WidgetRef ref) {
    final now = DateTime.now();
    final ist = now.toUtc().add(const Duration(hours: 5, minutes: 30));
    ref.read(liveSessionProvider.notifier).send(UiSpeak(
          id: 'ui-${now.microsecondsSinceEpoch}-speak',
          ts: '${ist.toIso8601String().replaceFirst('Z', '')}+05:30',
          cardId: speakCardId!,
        ));
  }
}

/// A matched-symptom line: a tick, then the text.
class _Check extends StatelessWidget {
  const _Check(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.only(top: 5),
          child: SvgPathIcon(['M5 12l5 5 9-10'], size: 18, color: CropResult._ink, strokeWidth: 2.4),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: const TextStyle(height: 1.62, fontSize: 16))),
      ]);
}

/// A tagged (or untagged) action line: tag chip, 10 gap, text.
class _Line extends StatelessWidget {
  const _Line(this.tag, this.ink, this.tint, this.text);
  final String? tag;
  final Color ink, tint;
  final String text;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (tag != null) ...[
          Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(8)),
            child: Text(tag!,
                style: TextStyle(fontSize: 14, height: 1.1, fontWeight: FontWeight.w700, color: ink)),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(child: Text(text, style: const TextStyle(height: 1.62, fontSize: 16))),
      ]);
}

/// The photo the farmer took, or the dashed placeholder when the app doesn't have it.
class _Thumb extends StatelessWidget {
  const _Thumb(this.photo, this.label);
  final Uint8List? photo;
  final String label;

  @override
  Widget build(BuildContext context) {
    final placeholder = _placeholder();
    if (photo == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.memory(photo!,
          width: 92,
          height: 92,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => placeholder),
    );
  }

  Widget _placeholder() {
    return CustomPaint(
      painter: _DashedBorder(const Color(0xFF8DA47F), 16),
      child: Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(color: const Color(0xFFDDE8D6), borderRadius: BorderRadius.circular(16)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          SvgPathIcon(SvgPathIcon.leaf, size: 34, color: AgentStyle.crop.ink, strokeWidth: 1.8),
          Text(label, style: TextStyle(fontSize: 13, height: 1.2, color: AgentStyle.crop.ink)),
        ]),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder(this.color, this.radius);
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1), Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, (d + 3).clamp(0, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color || old.radius != radius;
}

/// Round white 48 back button shared by both Crop doctor states.
class CropBackButton extends StatelessWidget {
  const CropBackButton(this.onTap, {super.key});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: MaterialLocalizations.of(context).backButtonTooltip,
        child: Material(
          color: SarathiColors.surface,
          shape: const CircleBorder(side: BorderSide(color: SarathiColors.border)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const SizedBox(
              width: 48,
              height: 48,
              child: Center(
                  child: SvgPathIcon(SvgPathIcon.back,
                      size: 22, color: SarathiColors.ink, strokeWidth: 2.2)),
            ),
          ),
        ),
      );
}
