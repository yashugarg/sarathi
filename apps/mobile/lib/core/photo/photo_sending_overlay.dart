import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import 'photo_flow.dart';

/// Covers the whole app while a photo is being compressed, uploaded and handed to the live
/// session, so the farmer never stares at a frozen screen. Also reports a failed send.
class PhotoSendingOverlay extends ConsumerWidget {
  const PhotoSendingOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    ref.listen(photoFlowProvider, (prev, next) {
      if (next != PhotoStatus.failed) return;
      ref.read(photoFlowProvider.notifier).finish();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l10n.photoFailed)));
    });
    final sending = ref.watch(photoFlowProvider) == PhotoStatus.sending;
    final thumb = ref.watch(sendingPhotoProvider);
    return Stack(children: [
      Positioned.fill(child: child),
      if (sending)
        Positioned.fill(
          child: PopScope(
            canPop: false,
            child: ColoredBox(
              color: SarathiColors.ground.withValues(alpha: 0.94),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (thumb != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.memory(thumb,
                          width: 160, height: 160, fit: BoxFit.cover, gaplessPlayback: true,
                          errorBuilder: (_, __, ___) => const SizedBox(width: 160, height: 160)),
                    ),
                  const SizedBox(height: 24),
                  const SizedBox(
                      width: 36,
                      height: 36,
                      child: CircularProgressIndicator(strokeWidth: 3, color: SarathiColors.brand)),
                  const SizedBox(height: 16),
                  Text(l10n.photoSending,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: SarathiColors.ink,
                          decoration: TextDecoration.none)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}
