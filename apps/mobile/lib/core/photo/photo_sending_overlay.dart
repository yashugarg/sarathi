import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import 'photo_flow.dart';

/// Covers the whole app while a photo is being compressed, uploaded and handed to the live
/// session, so the farmer never stares at a frozen screen. Also reports a failed send.
class PhotoSendingOverlay extends ConsumerStatefulWidget {
  const PhotoSendingOverlay({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PhotoSendingOverlay> createState() => _PhotoSendingOverlayState();
}

/// Sits above the Router, so Android back is caught as a binding observer. It registers before
/// the Router's own dispatcher does, so it sees back first and only claims it while sending.
class _PhotoSendingOverlayState extends ConsumerState<PhotoSendingOverlay> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    if (ref.read(photoFlowProvider) != PhotoStatus.sending) return false;
    ref.read(photoFlowProvider.notifier).cancelSending();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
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
          child: AbsorbPointer(
            child: ColoredBox(
              color: SarathiColors.ground.withValues(alpha: 0.94),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (thumb != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.memory(thumb,
                          width: 160, height: 160, fit: BoxFit.cover, gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const SizedBox(width: 160, height: 160)),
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
