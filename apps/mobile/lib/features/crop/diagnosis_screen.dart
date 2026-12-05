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
import 'photo_flow.dart';

/// Renders a Card; the app's ProviderScope overrides this with the card registry
/// (see `app/card_wiring.dart`).
final cropCardBuilderProvider = Provider<Widget Function(BuildContext, CardMessage)>(
  (ref) => (context, card) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Text(card.payload.speak, style: const TextStyle(fontSize: 16)),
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

  static bool _isCropCard(CardMessage c) {
    final p = c.payload;
    return p is Diagnosis || p is Remedy || p is Escalate || p is Notice;
  }

  Future<void> _takePhoto(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(photoFlowProvider.notifier);
    await notifier.captureAndSend(locale: Localizations.localeOf(context).languageCode);
    // The orb screen hosts the live session where Sarathi asks its follow-up questions.
    if (context.mounted && ref.read(photoFlowProvider) == PhotoStatus.checking) context.go(Routes.orb);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final cards = ref.watch(liveSessionProvider.select((s) => s.cards)).where(_isCropCard).toList();
    final build = ref.watch(cropCardBuilderProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.diagnosisTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final c in cards) KeyedSubtree(key: ValueKey(c.cardId), child: build(context, c)),
            if (cards.isEmpty)
              // Crop doctor's empty state: one big, obvious action (design "Agent 3 · Crop doctor").
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AgentStyle.crop.tint,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Icon(AgentStyle.crop.icon, color: AgentStyle.crop.ink, size: 40),
                  ),
                  const SizedBox(height: 12),
                  Text(l10n.photoPrompt,
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(l10n.cropPhotoHint,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, color: SarathiColors.muted)),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    icon: const Icon(Icons.photo_camera, size: 32),
                    label: Text(l10n.photoTake, style: const TextStyle(fontSize: 20)),
                    style: FilledButton.styleFrom(
                      backgroundColor: AgentStyle.crop.ink,
                      minimumSize: const Size.fromHeight(72),
                    ),
                    onPressed: () => unawaited(_takePhoto(context, ref)),
                  ),
                ]),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.call),
              label: Text(l10n.kccCall, style: const TextStyle(fontSize: 17)),
              style: FilledButton.styleFrom(
                backgroundColor: AgentStyle.crop.ink,
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: () => unawaited(ref.read(callLauncherProvider)(kccUri)),
            ),
            const SizedBox(height: 8),
            // C-5: the diagnosis is an estimate; an expert confirms it.
            Text(l10n.cropDisclaimer,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: SarathiColors.muted)),
          ],
        ),
      ),
    );
  }
}
