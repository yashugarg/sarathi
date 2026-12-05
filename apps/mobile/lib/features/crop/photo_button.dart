import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/live/live_session.dart';
import '../../core/protocol/cards.dart';
import '../../core/photo/photo_flow.dart';

/// Camera button for the Orb app bar. While the server checks the photo it shows
/// "जाँच रहे हैं…", then opens the Diagnosis screen when the `diagnosis` Card arrives.
class CropPhotoButton extends ConsumerWidget {
  const CropPhotoButton({super.key, this.builder});

  /// Lets a screen draw the button its own way (the Talk control bar); the flow stays here.
  /// [checking] is true while the server looks at the photo.
  final Widget Function(BuildContext context, bool checking, VoidCallback onTap)? builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(photoFlowProvider);
    ref.listen(liveSessionProvider.select((s) => s.cards), (prev, cards) {
      if (ref.read(photoFlowProvider) != PhotoStatus.checking) return;
      if (cards.any((c) => c.payload is Diagnosis)) {
        ref.read(photoFlowProvider.notifier).finish();
        context.go(Routes.diagnosis);
      }
    });
    void take() => unawaited(ref
        .read(photoFlowProvider.notifier)
        .captureAndSend(locale: Localizations.localeOf(context).languageCode));
    if (builder != null) {
      if (status == PhotoStatus.failed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          ref.read(photoFlowProvider.notifier).finish();
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.photoFailed)));
        });
      }
      return builder!(context, status == PhotoStatus.checking, take);
    }
    if (status == PhotoStatus.checking) {
      const fg = SarathiColors.ink;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          SizedBox(
              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
          const SizedBox(width: 8),
          Text(l10n.photoChecking, style: TextStyle(fontSize: 16, color: fg)),
        ]),
      );
    }
    if (status == PhotoStatus.failed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        ref.read(photoFlowProvider.notifier).finish();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.photoFailed)));
      });
    }
    return IconButton(
      tooltip: l10n.photoTake,
      style: IconButton.styleFrom(
        fixedSize: const Size(48, 48),
        backgroundColor: SarathiColors.surface,
        foregroundColor: SarathiColors.ink,
        side: const BorderSide(color: SarathiColors.border),
      ),
      icon: const Icon(Icons.photo_camera),
      onPressed: () => unawaited(ref
          .read(photoFlowProvider.notifier)
          .captureAndSend(locale: Localizations.localeOf(context).languageCode)),
    );
  }
}
