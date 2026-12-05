import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/live/live_session.dart';
import '../../app/router.dart';
import '../../core/protocol/messages.dart';
import '../../core/ui/svg_path_icon.dart';
import 'crop_result.dart';
import '../../core/photo/photo_flow.dart';

/// Renders a Card (kept for the card wiring; the Crop doctor screen lays its cards out itself);
/// the app's ProviderScope overrides this with the card registry
/// (see `app/card_wiring.dart`).
final cropCardBuilderProvider = Provider<Widget Function(BuildContext, CardMessage)>(
  (ref) => (context, card) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Text(card.payload.speak, style: const TextStyle(height: 1.62, fontSize: 16)),
    ),
  ),
);

/// Opens `tel:` links; tests override it.
final callLauncherProvider = Provider<Future<void> Function(Uri)>(
  (ref) => (uri) async {
    await launchUrl(uri);
  },
);

/// KCC toll-free number (PRD glossary).
final kccUri = Uri(scheme: 'tel', path: '18001801551');

class DiagnosisScreen extends ConsumerWidget {
  const DiagnosisScreen({super.key});

  Future<void> _takePhoto(BuildContext context, WidgetRef ref) async {
    final checking = await startCropPhoto(ref, locale: Localizations.localeOf(context).languageCode);
    // The orb screen hosts the live session where Sarathi asks its follow-up questions.
    if (context.mounted && checking) context.go(Routes.orb);
  }

  void _back(BuildContext context) => context.canPop() ? context.pop() : context.go(Routes.home);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = ref.watch(liveSessionProvider.select((s) => s.cards));
    CardMessage? last<T extends CardPayload>() {
      for (final c in cards.reversed) {
        if (c.payload is T) return c;
      }
      return null;
    }

    final diagnosis = last<Diagnosis>(), remedy = last<Remedy>(), escalate = last<Escalate>();
    Future<void> call(Uri u) => ref.read(callLauncherProvider)(u);
    return Scaffold(
      body: SafeArea(
        child: diagnosis == null && remedy == null && escalate == null
            ? _Start(
                onBack: () => _back(context),
                onPhoto: () => unawaited(_takePhoto(context, ref)),
                onCall: () => unawaited(call(kccUri)),
              )
            : CropResult(
                diagnosis: diagnosis?.payload as Diagnosis?,
                remedy: remedy?.payload as Remedy?,
                escalate: escalate?.payload as Escalate?,
                speakCardId: (remedy ?? diagnosis)?.cardId,
                onCall: (phone) => unawaited(call(Uri(scheme: 'tel', path: phone))),
                onBack: () => _back(context),
              ),
      ),
    );
  }
}

/// Crop doctor, start state (design "Crop doctor, take a photo").
class _Start extends StatelessWidget {
  const _Start({required this.onBack, required this.onPhoto, required this.onCall});
  final VoidCallback onBack, onPhoto, onCall;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final crop = AgentStyle.crop;
    Widget step(String n, String text) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(n, style: TextStyle(height: 1.62, fontSize: 16, fontWeight: FontWeight.w700, color: crop.ink)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(height: 1.62, fontSize: 16))),
        ]);
    return CustomScrollView(slivers: [
      SliverFillRemaining(
        hasScrollBody: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Row(children: [
              CropBackButton(onBack),
              const SizedBox(width: 12),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: crop.tint, borderRadius: BorderRadius.circular(12)),
                child: Center(child: SvgPathIcon(SvgPathIcon.leaf, size: 22, color: crop.ink)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(l.homeCropDoctor,
                    style: const TextStyle(height: 1.62, fontSize: 26, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: BoxDecoration(color: crop.tint, borderRadius: BorderRadius.circular(24)),
            child: Column(children: [
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Center(
                    child: SvgPathIcon(SvgPathIcon.leaf, size: 52, color: crop.ink, strokeWidth: 1.8)),
              ),
              const SizedBox(height: 10),
              Text(l.cropStartTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(height: 1.62, fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(l.cropStartHint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(height: 1.62, fontSize: 16, color: SarathiColors.muted)),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onPhoto,
                  style: FilledButton.styleFrom(
                    backgroundColor: crop.ink,
                    minimumSize: const Size.fromHeight(68),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const SvgPathIcon(SvgPathIcon.camera, size: 28, color: Colors.white),
                    const SizedBox(width: 10),
                    Text(l.homeCropPhoto,
                        style: const TextStyle(height: 1.62, 
                            fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white)),
                  ]),
                ),
              ),
            ]),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: SarathiColors.surface,
              border: Border.all(color: SarathiColors.border),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(l.cropHowTitle, style: const TextStyle(height: 1.62, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              step('1', l.cropHow1),
              const SizedBox(height: 8),
              step('2', l.cropHow2),
              const SizedBox(height: 8),
              step('3', l.cropHow3),
            ]),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: OutlinedButton(
              onPressed: onCall,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                side: const BorderSide(color: SarathiColors.outline),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SvgPathIcon(SvgPathIcon.phone, size: 22, color: crop.ink, strokeWidth: 2.2),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(l.cropKccLine,
                      style: TextStyle(height: 1.62, fontSize: 18, fontWeight: FontWeight.w800, color: crop.ink)),
                ),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}
