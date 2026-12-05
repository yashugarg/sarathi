import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/live/live_session.dart';
import '../crop/photo_button.dart';
import 'card_stack.dart';

class OrbScreen extends ConsumerStatefulWidget {
  const OrbScreen({super.key, this.autostart = false});

  /// Opened by the talk widget or `sarathi://talk`: start the session without a tap.
  final bool autostart;

  @override
  ConsumerState<OrbScreen> createState() => _OrbScreenState();
}

class _OrbScreenState extends ConsumerState<OrbScreen> {
  StreamSubscription? _nav;

  @override
  void initState() {
    super.initState();
    // R-7: `navigate` from the server routes through the sarathi://screen/<name> mapping.
    if (widget.autostart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final session = ref.read(liveSessionProvider.notifier);
        if (ref.read(liveSessionProvider).status == LiveStatus.idle) {
          unawaited(session.start(locale: Localizations.localeOf(context).languageCode));
        }
      });
    }
    _nav = ref.read(liveSessionProvider.notifier).navigations.listen((n) {
      if (!mounted) return;
      final uri = Uri(scheme: 'sarathi', host: 'screen', path: '/${n.screen}');
      context.go(uri.toString());
    });
  }

  @override
  void dispose() {
    _nav?.cancel();
    super.dispose();
  }

  String _agentName(AppLocalizations l10n, String agent) => switch (agent) {
    'mandi' => l10n.agentMandi,
    'hisaab' => l10n.agentHisaab,
    'crop' => l10n.agentCrop,
    _ => l10n.agentSarathi,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s = ref.watch(liveSessionProvider);
    final session = ref.read(liveSessionProvider.notifier);
    final working = s.agents.entries.where((e) => e.value == 'working').map((e) => e.key);
    final active = s.status != LiveStatus.idle && s.status != LiveStatus.degraded;
    final label = switch (s.status) {
      LiveStatus.idle => l10n.orbTapToTalk,
      LiveStatus.connecting => l10n.orbConnecting,
      LiveStatus.listening => l10n.orbListening,
      LiveStatus.speaking => l10n.orbSpeaking,
      LiveStatus.closing => l10n.orbConnecting,
      LiveStatus.reconnecting => l10n.orbReconnecting,
      LiveStatus.degraded =>
        s.errorCode == 'mic_denied' ? l10n.orbMicDenied : l10n.orbDegraded,
    };
    final locale = Localizations.localeOf(context).languageCode;

    return Scaffold(
      backgroundColor: SarathiColors.ground,
      appBar: AppBar(
        backgroundColor: SarathiColors.ground,
        foregroundColor: SarathiColors.ink,
        titleTextStyle: Theme.of(context).textTheme.titleLarge?.copyWith(color: SarathiColors.ink),
        title: Text(l10n.orbTitle),
        actions: [
          const CropPhotoButton(),
          if (active)
            IconButton(
              tooltip: l10n.orbEnd,
              icon: const Icon(Icons.close),
              onPressed: () {
                unawaited(session.end());
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final a in working)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _AgentChip(
                        style: AgentStyle.of(a),
                        label: l10n.orbAgentWorking(_agentName(l10n, a)),
                      ),
                    ),
                  if (s.farmer != null)
                    _FarmerBubble(
                      label: l10n.orbYouSaid,
                      text: s.farmer!.text,
                      dim: !s.farmer!.isFinal,
                    ),
                  if (s.sarathi != null)
                    _SarathiCaption(label: l10n.agentSarathi, text: s.sarathi!.text),
                  if (s.sarathi?.cutOff ?? false)
                    Text(l10n.orbCutOff,
                        style: const TextStyle(fontSize: 16, color: SarathiColors.muted)),
                  const SizedBox(height: 8),
                  CardStack(cards: s.cards),
                ],
              ),
            ),
            _OrbButton(
              status: s.status,
              label: label,
              holdToTalk: s.holdToTalk && active,
              holdLabel: l10n.orbHoldToTalk,
              onTap: () {
                if (s.status == LiveStatus.idle || s.status == LiveStatus.degraded) {
                  unawaited(session.start(locale: locale));
                }
              },
              onPress: session.pressTalk,
              onRelease: session.releaseTalk,
            ),
            SwitchListTile(
              title: Text(l10n.orbHoldToTalkMode,
                  style: const TextStyle(fontSize: 16, color: SarathiColors.muted)),
              secondary: const Icon(Icons.touch_app, color: SarathiColors.muted),
              activeThumbColor: SarathiColors.marigold,
              value: s.holdToTalk,
              onChanged: session.setHoldToTalk,
            ),
          ],
        ),
      ),
    );
  }
}

/// What the farmer said, as a chat bubble on the right; dim while still a partial transcript.
class _FarmerBubble extends StatelessWidget {
  const _FarmerBubble({required this.label, required this.text, required this.dim});
  final String label, text;
  final bool dim;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          margin: const EdgeInsets.only(top: 8, bottom: 12, left: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: SarathiColors.brandHalo,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 16, color: SarathiColors.muted)),
              Text(
                text,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: dim ? SarathiColors.muted : SarathiColors.ink,
                ),
              ),
            ],
          ),
        ),
      );
}

/// Sarathi's spoken reply, as large captions on the left.
class _SarathiCaption extends StatelessWidget {
  const _SarathiCaption({required this.label, required this.text});
  final String label, text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12, right: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 16, color: SarathiColors.muted)),
            Text(
              text,
              style: const TextStyle(
                fontSize: 22,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: SarathiColors.ink,
              ),
            ),
          ],
        ),
      );
}

/// "मंडी एजेंट काम कर रहा है" in that agent's colour.
class _AgentChip extends StatelessWidget {
  const _AgentChip({required this.style, required this.label});
  final AgentStyle style;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: style.tint, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: style.ink),
            ),
            const SizedBox(width: 8),
            Icon(style.icon, size: 18, color: style.ink),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: style.ink)),
          ],
        ),
      );
}

/// The orb: pulses while listening/speaking. In hold-to-talk mode, press and hold sends
/// activity.start / activity.end.
class _OrbButton extends StatefulWidget {
  const _OrbButton({
    required this.status,
    required this.label,
    required this.holdToTalk,
    required this.holdLabel,
    required this.onTap,
    required this.onPress,
    required this.onRelease,
  });
  final LiveStatus status;
  final String label, holdLabel;
  final bool holdToTalk;
  final VoidCallback onTap, onPress, onRelease;

  @override
  State<_OrbButton> createState() => _OrbButtonState();
}

class _OrbButtonState extends State<_OrbButton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  bool get _pulsing =>
      widget.status == LiveStatus.listening || widget.status == LiveStatus.speaking;

  @override
  void didUpdateWidget(_OrbButton old) {
    super.didUpdateWidget(old);
    if (_pulsing && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!_pulsing && _pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The Home mic's gradient; connecting and degraded are quiet variants on the light ground.
    final flat = switch (widget.status) {
      LiveStatus.degraded => const Color(0xFFC25B5B),
      LiveStatus.reconnecting || LiveStatus.connecting => const Color(0xFF7A6BC0),
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          GestureDetector(
            onTap: widget.onTap,
            onTapDown: widget.holdToTalk ? (_) => widget.onPress() : null,
            onTapUp: widget.holdToTalk ? (_) => widget.onRelease() : null,
            onTapCancel: widget.holdToTalk ? widget.onRelease : null,
            child: AnimatedBuilder(
              animation: _pulse,
              // Two halo rings around the mic grow with the pulse.
              builder: (context, _) => Container(
                width: 150 + 16 * _pulse.value,
                height: 150 + 16 * _pulse.value,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                    shape: BoxShape.circle, color: SarathiColors.ringOuter),
                child: Container(
                  width: 112,
                  height: 112,
                  alignment: Alignment.center,
                  decoration:
                      const BoxDecoration(shape: BoxShape.circle, color: SarathiColors.ringInner),
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: flat,
                      gradient: flat == null ? SarathiColors.brandGradient : null,
                    ),
                    child: Icon(
                      widget.holdToTalk ? Icons.touch_app : Icons.mic,
                      size: 38,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(widget.holdToTalk ? widget.holdLabel : widget.label,
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w700, color: SarathiColors.ink),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
