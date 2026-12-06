import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n/gen/app_localizations.dart';
import '../../app/theme.dart';
import '../../app/router.dart';
import '../../core/live/live_session.dart';
import '../../core/protocol/card_agent.dart';
import '../../core/protocol/messages.dart';
import '../../core/ui/sarathi_ui.dart';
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
  final _scroll = ScrollController();
  int _shownCards = 0;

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
    _scroll.dispose();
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s = ref.watch(liveSessionProvider);
    final session = ref.read(liveSessionProvider.notifier);
    final active =
        s.status != LiveStatus.idle && s.status != LiveStatus.degraded;
    final locale = Localizations.localeOf(context).languageCode;
    final agent = _activeAgent(s);
    final replyText = s.sarathi?.text ?? '';
    final farmerText = s.farmer?.text ?? '';
    // Answer layout: Sarathi has replied (or a card is up) and the farmer is not mid-sentence.
    final answered = replyText.isNotEmpty ||
        (s.cards.isNotEmpty &&
            (s.farmer == null || s.farmer!.isFinal || s.status == LiveStatus.speaking));
    final glowing = s.status == LiveStatus.listening || s.status == LiveStatus.speaking;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    if (s.cards.length != _shownCards) {
      _shownCards = s.cards.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }

    final Widget content;
    if (s.status == LiveStatus.idle || s.status == LiveStatus.degraded) {
      content = _StartBody(
        message: s.status == LiveStatus.degraded
            ? (s.errorCode == 'mic_denied' ? l10n.orbMicDenied : l10n.orbDegraded)
            : l10n.orbHint,
        label: s.status == LiveStatus.degraded ? l10n.orbRetry : l10n.orbTapToTalk,
        onStart: () => unawaited(session.start(locale: locale)),
      );
    } else if (!answered) {
      content = _ListeningWords(
        words: s.farmer,
        placeholder: s.status == LiveStatus.listening && !s.paused ? l10n.orbSpeakPlaceholder : null,
      );
    } else {
      content = ListView(
        controller: _scroll,
        padding: const EdgeInsets.only(top: 28, bottom: 12),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (farmerText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      farmerText,
                      key: const ValueKey('talk-farmer'),
                      style: const TextStyle(
                          fontSize: 17, height: 1.4, color: SarathiColors.muted),
                    ),
                  ),
                if (replyText.isNotEmpty)
                  Text(
                    replyText,
                    key: const ValueKey('talk-reply'),
                    style: const TextStyle(
                        fontSize: 22, height: 1.4, fontWeight: FontWeight.w600),
                  ),
                if (s.sarathi?.cutOff ?? false)
                  Text(
                    l10n.orbCutOff,
                    style: const TextStyle(fontSize: 15, color: SarathiColors.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          CardStack(cards: s.cards),
        ],
      );
    }

    return Scaffold(
      backgroundColor: SarathiColors.ground,
      body: Stack(
        children: [
          Positioned(
            left: -60,
            right: -60,
            bottom: answered ? -190 : -150,
            height: 360,
            child: _Glow(
              opacity: answered ? 0.4 : 0.55,
              breathing: glowing && !s.paused && !reduceMotion,
              level: session.inputLevel,
              reduceMotion: reduceMotion,
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const SarathiMark(size: 28),
                          const SizedBox(width: 8),
                          Text(
                            l10n.agentSarathi,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      Flexible(child: _statusPill(l10n, s, agent)),
                    ],
                  ),
                ),
                Expanded(child: content),
                if (active)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _VoiceBars(
                      level: session.inputLevel,
                      paused: s.paused,
                      reduceMotion: reduceMotion,
                    ),
                  ),
                _ControlBar(
                  paused: s.paused,
                  canPause: active,
                  onPause: () => session.setPaused(!s.paused),
                  onEnd: () {
                    if (active) unawaited(session.end());
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(Routes.home);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The header pill: listening, or the active agent's tint with "{agent} · बोल रहा है / पूछ रहा है".
  Widget _statusPill(AppLocalizations l10n, LiveState s, String agent) {
    final lastCard = s.cards.isEmpty ? null : s.cards.last.payload;
    final asking = lastCard is EntryConfirm || lastCard is Clarify;
    final name = l10n.orbAgentChip(agent);
    final hasAgent = agent != 'sarathi';
    if (s.paused && s.status != LiveStatus.idle && s.status != LiveStatus.degraded) {
      return _Pill.dot(key: const ValueKey('pill-paused'), text: l10n.orbPaused);
    }
    switch (s.status) {
      case LiveStatus.idle:
        return _Pill.dot(key: const ValueKey('pill-idle'), text: l10n.orbTapToTalk, dot: SarathiColors.muted);
      case LiveStatus.connecting || LiveStatus.closing:
        return _Pill.dot(key: const ValueKey('pill-connecting'), text: l10n.orbConnecting);
      case LiveStatus.reconnecting:
        return _Pill.dot(key: const ValueKey('pill-reconnecting'), text: l10n.orbReconnecting, dot: SarathiColors.warn);
      case LiveStatus.degraded:
        return _Pill.dot(key: const ValueKey('pill-degraded'), text: l10n.orbOffline, dot: SarathiColors.danger);
      case LiveStatus.speaking:
        return hasAgent
            ? _Pill.agent(agent, l10n.orbAgentSpeaking(name))
            : _Pill.agent('sarathi', l10n.orbSpeaking);
      case LiveStatus.listening:
        if (hasAgent && s.agents.containsValue('working')) {
          return _Pill.agent(agent, l10n.orbAgentWorking(name));
        }
        if (hasAgent && asking) return _Pill.agent(agent, l10n.orbAgentAsking(name));
        return _Pill.dot(key: const ValueKey('pill-listening'), text: l10n.orbListening);
    }
  }
}

/// Header status pill (15/700). `dot` = white pill with a coloured dot; `agent` = agent tint and ink.
class _Pill extends StatelessWidget {
  const _Pill._({super.key, required this.text, required this.fg, required this.bg, this.border, this.leading});
  factory _Pill.dot({Key? key, required String text, Color dot = const Color(0xFF6E55B5)}) => _Pill._(
        key: key,
        text: text,
        fg: SarathiColors.brand,
        bg: SarathiColors.surface,
        border: SarathiColors.border,
        leading: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
      );
  factory _Pill.agent(String agent, String text) {
    final st = AgentStyle.of(agent);
    return _Pill._(
      key: ValueKey('agent-chip-$agent'),
      text: text,
      fg: st.ink,
      bg: st.tint,
      leading: Icon(st.icon, size: 16, color: st.ink),
    );
  }
  final String text;
  final Color fg, bg;
  final Color? border;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: border == null ? null : Border.all(color: border!),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            Flexible(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg, height: 1.3),
              ),
            ),
          ],
        ),
      );
}

/// While the farmer speaks: their words large (26/600); the newest, not-yet-final chunk is grey.
class _ListeningWords extends StatelessWidget {
  const _ListeningWords({required this.words, this.placeholder});
  final Utterance? words;

  /// Muted hint shown until the first word arrives, so the middle is never blank.
  final String? placeholder;

  @override
  Widget build(BuildContext context) {
    final w = words;
    if (w == null || w.text.isEmpty) {
      if (placeholder == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 120),
        child: Center(
          child: Text(
            placeholder!,
            key: const ValueKey('talk-placeholder'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 26,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: Color(0xFF9A96B0),
            ),
          ),
        ),
      );
    }
    final cut = (w.text.length - w.pending.length).clamp(0, w.text.length);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, 120),
      child: Center(
        child: SingleChildScrollView(
          reverse: true,
          child: Text.rich(
            key: const ValueKey('talk-live-words'),
            TextSpan(children: [
              TextSpan(text: w.text.substring(0, cut)),
              TextSpan(
                text: w.text.substring(cut),
                style: const TextStyle(color: Color(0xFF9A96B0)),
              ),
            ]),
            style: const TextStyle(
              fontSize: 26,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: SarathiColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// Before the session starts (or after it failed): one clear way to start.
class _StartBody extends StatelessWidget {
  const _StartBody({required this.message, required this.label, required this.onStart});
  final String message, label;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 120),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, height: 1.4, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onStart,
              style: FilledButton.styleFrom(
                minimumSize: const Size(64, 54),
                textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              icon: const Icon(Icons.mic, size: 24),
              label: Text(label),
            ),
          ],
        ),
      );
}

/// The blurred blue-purple-rose glow at the bottom; breathes while listening or speaking.
class _Glow extends StatefulWidget {
  const _Glow({
    required this.opacity,
    required this.breathing,
    required this.level,
    required this.reduceMotion,
  });
  final double opacity;
  final bool breathing;

  /// Farmer's voice level 0..1: brightens (and, with motion allowed, swells) the glow.
  final ValueListenable<double> level;
  final bool reduceMotion;

  @override
  State<_Glow> createState() => _GlowState();
}

class _GlowState extends State<_Glow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_Glow old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.breathing && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.breathing && _c.isAnimating) {
      _c.animateTo(0, duration: const Duration(milliseconds: 400));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // The blurred shape is cached in its own layer; only opacity and scale change per frame.
  static final _shape = RepaintBoundary(
    child: ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60, tileMode: TileMode.decal),
      child: const DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(999)),
          gradient: LinearGradient(
            colors: [Color(0xFF3A6FC4), Color(0xFF6E55B5), Color(0xFFA84D63)],
          ),
        ),
        child: SizedBox.expand(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: Listenable.merge([_c, widget.level]),
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_c.value);
              final v = widget.level.value;
              return Opacity(
                key: const ValueKey('talk-glow'),
                opacity: (widget.opacity + 0.1 * t + 0.3 * v).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 1 + 0.06 * t + (widget.reduceMotion ? 0 : 0.14 * v),
                  child: child,
                ),
              );
            },
            child: _shape,
          ),
        ),
      );
}

/// Seven bars in the brand gradient that follow the farmer's voice level (a short rolling
/// history, newest in the middle-out order). Flat at a low resting height when paused or silent.
class _VoiceBars extends StatefulWidget {
  const _VoiceBars({required this.level, required this.paused, required this.reduceMotion});
  final ValueListenable<double> level;
  final bool paused, reduceMotion;

  @override
  State<_VoiceBars> createState() => _VoiceBarsState();
}

class _VoiceBarsState extends State<_VoiceBars> {
  static const _n = 7;
  static const _colors = [
    Color(0xFF3A6FC4),
    Color(0xFF4F62BB),
    Color(0xFF6E55B5),
    Color(0xFF8A52A0),
    Color(0xFF9E4F82),
    Color(0xFFA84D63),
    Color(0xFFA84D63),
  ];
  final _history = List<double>.filled(_n, 0, growable: true);

  @override
  void initState() {
    super.initState();
    widget.level.addListener(_onLevel);
  }

  @override
  void didUpdateWidget(_VoiceBars old) {
    super.didUpdateWidget(old);
    if (old.level != widget.level) {
      old.level.removeListener(_onLevel);
      widget.level.addListener(_onLevel);
    }
  }

  @override
  void dispose() {
    widget.level.removeListener(_onLevel);
    super.dispose();
  }

  void _onLevel() {
    setState(() {
      _history.removeAt(0);
      _history.add(widget.paused ? 0 : widget.level.value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dur = widget.reduceMotion ? Duration.zero : const Duration(milliseconds: 90);
    return ExcludeSemantics(
      child: SizedBox(
        key: const ValueKey('talk-voice-bars'),
        height: 32,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < _n; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              AnimatedContainer(
                key: ValueKey('voice-bar-$i'),
                duration: dur,
                width: 6,
                height: widget.paused ? 6 : 6 + 26 * _history[i],
                decoration: BoxDecoration(
                  color: _colors[i].withValues(alpha: widget.paused ? 0.35 : 1),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Fixed bottom bar: photo, pause/resume the mic, end. Three 64 dp circles with 15/700 labels.
class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.paused,
    required this.canPause,
    required this.onPause,
    required this.onEnd,
  });
  final bool paused, canPause;
  final VoidCallback onPause, onEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final inset = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(28, 0, 28, (34 - inset).clamp(12.0, 34.0) + inset),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CropPhotoButton(
            builder: (context, checking, onTap) => _RoundControl(
              key: const ValueKey('talk-photo'),
              semantics: l10n.photoTake,
              label: checking ? l10n.photoChecking : l10n.orbPhotoShort,
              icon: Icons.photo_camera_outlined,
              spinner: checking,
              onTap: checking ? null : onTap,
            ),
          ),
          _RoundControl(
            key: const ValueKey('talk-pause'),
            semantics: paused ? l10n.orbResume : l10n.orbPause,
            label: paused ? l10n.orbResume : l10n.orbPause,
            icon: paused ? Icons.mic : Icons.pause,
            onTap: canPause ? onPause : null,
          ),
          _RoundControl(
            key: const ValueKey('talk-end'),
            semantics: l10n.orbEndTalk,
            label: l10n.orbEnd,
            icon: Icons.close,
            danger: true,
            onTap: onEnd,
          ),
        ],
      ),
    );
  }
}

class _RoundControl extends StatelessWidget {
  const _RoundControl({
    super.key,
    required this.semantics,
    required this.label,
    required this.icon,
    required this.onTap,
    this.danger = false,
    this.spinner = false,
  });
  final String semantics, label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool danger, spinner;

  @override
  Widget build(BuildContext context) {
    final fg = danger ? Colors.white : SarathiColors.ink;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          enabled: onTap != null,
          label: semantics,
          excludeSemantics: true,
          child: Material(
            color: danger ? const Color(0xFFC0392B) : const Color(0xEBFFFFFF),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 64,
                height: 64,
                child: Center(
                  child: spinner
                      ? SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
                        )
                      : Icon(icon, size: 26, color: fg),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: SarathiColors.ink),
        ),
      ],
    );
  }
}
