import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../../app/router.dart';
import '../../core/live/live_session.dart';
import '../../core/protocol/card_agent.dart';
import '../../core/protocol/messages.dart';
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
          unawaited(
            session.start(locale: Localizations.localeOf(context).languageCode),
          );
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

  /// The agent on the header chip: the one working now, else the latest card's, else Sarathi.
  String _activeAgent(LiveState s) {
    final working = s.agents.entries
        .where((e) => e.value == 'working')
        .map((e) => e.key);
    if (working.isNotEmpty) return working.first;
    return s.cards.isEmpty ? 'sarathi' : agentOfCard(s.cards.last.payload);
  }

  void _close(LiveSession session, bool active) {
    if (active) unawaited(session.end());
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s = ref.watch(liveSessionProvider);
    final session = ref.read(liveSessionProvider.notifier);
    final active =
        s.status != LiveStatus.idle && s.status != LiveStatus.degraded;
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
    final agent = _activeAgent(s);
    final answered = s.sarathi != null || s.cards.isNotEmpty;
    final confirming =
        s.cards.isNotEmpty && s.cards.last.payload is EntryConfirm;

    Widget orb(double size) => _OrbButton(
      size: size,
      status: s.status,
      holdToTalk: s.holdToTalk && active,
      onTap: () {
        if (s.status == LiveStatus.idle || s.status == LiveStatus.degraded) {
          unawaited(session.start(locale: locale));
        }
      },
      onPress: session.pressTalk,
      onRelease: session.releaseTalk,
    );

    return Scaffold(
      backgroundColor: SarathiColors.ground,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _RoundButton(
                    tooltip: l10n.orbEnd,
                    icon: Icons.close,
                    onPressed: () => _close(session, active),
                  ),
                  _AgentChip(agent: agent, label: l10n.orbAgentChip(agent)),
                  const CropPhotoButton(),
                ],
              ),
            ),
            Expanded(
              child: answered
                  ? ListView(
                      padding: const EdgeInsets.only(top: 20, bottom: 12),
                      children: [
                        if (s.farmer != null)
                          _FarmerBubble(
                            label: l10n.orbYouSaid,
                            text: s.farmer!.text,
                            dim: !s.farmer!.isFinal,
                          ),
                        if (s.sarathi != null)
                          _SarathiCaption(
                            label: l10n.agentSarathi,
                            text: s.sarathi!.text,
                          ),
                        if (s.sarathi?.cutOff ?? false)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                              l10n.orbCutOff,
                              style: const TextStyle(
                                fontSize: 16,
                                color: SarathiColors.muted,
                              ),
                            ),
                          ),
                        const SizedBox(height: 4),
                        CardStack(cards: s.cards),
                      ],
                    )
                  : _ListeningBody(
                      words: s.farmer,
                      speakingLabel: l10n.orbYouAreSpeaking,
                      hint: l10n.orbHint,
                      orb: orb(110),
                      label: _holdOr(s, active, l10n.orbHoldToTalk, label),
                    ),
            ),
            // NF-8: after an answer the status label only shows when something is wrong.
            if (answered &&
                (s.status == LiveStatus.degraded ||
                    s.status == LiveStatus.reconnecting ||
                    s.status == LiveStatus.connecting))
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700, color: SarathiColors.danger)),
              ),
            if (answered)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Row(
                  children: [
                    orb(confirming ? 64 : 72),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            confirming ? l10n.orbSayItToo : l10n.orbAskMore,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            confirming
                                ? l10n.orbConfirmExamples
                                : l10n.orbExampleFor(agent),
                            style: const TextStyle(
                              fontSize: 16,
                              color: SarathiColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            SwitchListTile(
              title: Text(
                l10n.orbHoldToTalkMode,
                style: const TextStyle(
                  fontSize: 16,
                  color: SarathiColors.muted,
                ),
              ),
              secondary: const Icon(
                Icons.touch_app,
                color: SarathiColors.muted,
              ),
              activeThumbColor: SarathiColors.marigold,
              value: s.holdToTalk,
              onChanged: session.setHoldToTalk,
            ),
            if (!answered)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: active ? () => unawaited(session.end()) : null,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 52),
                      backgroundColor: SarathiColors.surface,
                      textStyle: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.stop, color: SarathiColors.danger),
                    label: Text(l10n.orbEndTalk),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _holdOr(LiveState s, bool active, String hold, String label) =>
      s.holdToTalk && active ? hold : label;
}

/// Round white 48 dp button of the Talk header (close, camera).
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      fixedSize: const Size(48, 48),
      backgroundColor: SarathiColors.surface,
      foregroundColor: SarathiColors.ink,
      side: const BorderSide(color: SarathiColors.border),
    ),
    icon: Icon(icon),
  );
}

/// Nothing answered yet: the farmer's live words, then the big mic.
class _ListeningBody extends StatelessWidget {
  const _ListeningBody({
    required this.words,
    required this.speakingLabel,
    required this.hint,
    required this.orb,
    required this.label,
  });
  final Utterance? words;
  final String speakingLabel, hint, label;
  final Widget orb;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverFillRemaining(
        hasScrollBody: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
              child: words == null
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          words!.text,
                          style: TextStyle(
                            fontSize: 30,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            // The part still being heard is dim until the transcript is final.
                            color: words!.isFinal
                                ? SarathiColors.ink
                                : SarathiColors.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          speakingLabel,
                          style: const TextStyle(
                            fontSize: 16,
                            color: SarathiColors.muted,
                          ),
                        ),
                      ],
                    ),
            ),
            const Spacer(),
            orb,
            const SizedBox(height: 14),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                hint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  color: SarathiColors.muted,
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    ],
  );
}

/// What the farmer said, as a chat bubble on the right; dim while still a partial transcript.
class _FarmerBubble extends StatelessWidget {
  const _FarmerBubble({
    required this.label,
    required this.text,
    required this.dim,
  });
  final String label, text;
  final bool dim;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 320),
      margin: const EdgeInsets.only(bottom: 12, left: 40, right: 20),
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
          Text(
            label,
            style: const TextStyle(fontSize: 16, color: SarathiColors.muted),
          ),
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
    padding: const EdgeInsets.only(bottom: 12, left: 20, right: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 16, color: SarathiColors.muted),
        ),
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

/// The active agent in its own tint and ink; plain "सारथी" in brand violet when none is active.
class _AgentChip extends StatelessWidget {
  const _AgentChip({required this.agent, required this.label});
  final String agent, label;

  @override
  Widget build(BuildContext context) {
    if (agent == 'sarathi') {
      return Text(
        label,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: SarathiColors.brand,
        ),
      );
    }
    final style = AgentStyle.of(agent);
    return Container(
      key: ValueKey('agent-chip-$agent'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: style.tint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 18, color: style.ink),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: style.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// The mic orb: two soft rings pulse around it while listening/speaking. In hold-to-talk mode,
/// press and hold sends activity.start / activity.end.
class _OrbButton extends StatefulWidget {
  const _OrbButton({
    required this.size,
    required this.status,
    required this.holdToTalk,
    required this.onTap,
    required this.onPress,
    required this.onRelease,
  });
  final double size;
  final LiveStatus status;
  final bool holdToTalk;
  final VoidCallback onTap, onPress, onRelease;

  @override
  State<_OrbButton> createState() => _OrbButtonState();
}

class _OrbButtonState extends State<_OrbButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  bool get _pulsing =>
      widget.status == LiveStatus.listening ||
      widget.status == LiveStatus.speaking;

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
      LiveStatus.reconnecting ||
      LiveStatus.connecting => const Color(0xFF7A6BC0),
      _ => null,
    };
    final size = widget.size;
    // Big orb (listening) has two rings; the small one (answer) has a single halo.
    final big = size > 100;
    final inner = big ? size * 1.45 : size;
    final outer = big ? size * 1.9 : size + 16;
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: widget.holdToTalk ? (_) => widget.onPress() : null,
      onTapUp: widget.holdToTalk ? (_) => widget.onRelease() : null,
      onTapCancel: widget.holdToTalk ? widget.onRelease : null,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) => Container(
          width: outer + 16 * _pulse.value,
          height: outer + 16 * _pulse.value,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: SarathiColors.ringOuter,
          ),
          child: Container(
            width: inner,
            height: inner,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: big ? SarathiColors.ringInner : SarathiColors.ringOuter,
            ),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: flat,
                gradient: flat == null ? SarathiColors.brandGradient : null,
              ),
              child: Icon(
                widget.holdToTalk ? Icons.touch_app : Icons.mic,
                size: size * 0.4,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
