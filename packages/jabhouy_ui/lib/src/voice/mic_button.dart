import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/src/theme/app_tokens.dart';
import 'package:jabhouy_ui/src/theme/text_theme.dart';
import 'package:jabhouy_ui/src/utils/snack_bar.dart';
import 'package:jabhouy_ui/src/voice/dictation.dart';
import 'package:jabhouy_ui/src/voice/speech_service.dart';
import 'package:jabhouy_ui/src/voice/spoken_numbers.dart';

/// Makes voice input available below it. The app puts one above the router
/// only when `Feature.voiceInput` is on, so no scope means no mic buttons.
class VoiceScope extends InheritedWidget {
  const VoiceScope({
    required this.service,
    required super.child,
    this.language,
    this.khmerOnly = false,
    this.panel = false,
    this.keepEmpty = true,
    this.numbers = normalizeSpokenNumbers,
    this.onWritten,
    this.notSent,
    this.beforeStart,
    super.key,
  });

  final SpeechService service;

  /// The app-wide language memory; see [VoiceLanguage].
  final VoiceLanguage? language;

  /// [service] knows no other language: no language tag.
  final bool khmerOnly;

  /// The words show in a small bar while they are said, and go into the
  /// field at the end; else straight into the field. The bar lies over the
  /// [VoiceBarArea] around the mic, or at the foot of the screen.
  final bool panel;

  /// See [DictationSession.keepEmpty].
  final bool keepEmpty;

  /// See [DictationSession.numbers]. The same function on every build, not
  /// a new closure: a change writes the last words again.
  final String Function(String words) numbers;

  /// See [DictationSession.onWritten].
  final ValueChanged<Duration>? onWritten;

  /// What to say when [service] lost the words; null for the usual one.
  final String? notSent;

  /// Asked at each tap on a mic; false when it should not listen now.
  final Future<bool> Function(BuildContext context)? beforeStart;

  static VoiceScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VoiceScope>();

  @override
  bool updateShouldNotify(VoiceScope old) =>
      service != old.service ||
      language != old.language ||
      panel != old.panel ||
      keepEmpty != old.keepEmpty ||
      numbers != old.numbers;
}

/// The field with its buttons, which the bar covers while the seller talks.
class VoiceBarArea extends StatefulWidget {
  const VoiceBarArea({required this.child, super.key});

  final Widget child;

  @override
  State<VoiceBarArea> createState() => _VoiceBarAreaState();
}

class _VoiceBarAreaState extends State<VoiceBarArea> {
  final link = LayerLink();

  @override
  Widget build(BuildContext context) =>
      CompositedTransformTarget(link: link, child: widget.child);
}

/// Mic for a free-text field (never a number field). Tap: the words go
/// into [controller] live, at the cursor, as they are said. Tap the red
/// stop when done; ✕ takes back this round only. While listening a ខ្មែរ /
/// EN tag switches the language. [onChanged] gets the field's text after
/// each change. Draws nothing without a [VoiceScope].
class MicButton extends StatefulWidget {
  const MicButton({
    required this.fieldLabel,
    required this.controller,
    this.onChanged,
    this.big = false,
    this.compact = false,
    this.maxLength,
    super.key,
  });

  /// What the field is, for screen readers.
  final String fieldLabel;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  /// A large dark round button, for a page where talking is a main way to
  /// write (the Notebook's write page), and easy to hit for everyone.
  final bool big;

  /// A search box: only the stop shows while listening, no ✕ or language.
  final bool compact;

  /// The field's limit in UTF-16 units; talking stops there.
  final int? maxLength;

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton> with WidgetsBindingObserver {
  DictationSession? _session;
  VoiceScope? _scope;
  final _panel = OverlayPortalController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = VoiceScope.maybeOf(context);
    final changed =
        scope?.service != _scope?.service ||
        scope?.language != _scope?.language ||
        scope?.panel != _scope?.panel ||
        scope?.keepEmpty != _scope?.keepEmpty;
    final newNumbers = scope?.numbers != _scope?.numbers;
    _scope = scope;
    if (changed) {
      _replaceSession();
    } else if (newNumbers) {
      // It may change the field, which cannot be done during a build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final numbers = _scope?.numbers;
        if (mounted && numbers != null) _session?.numbers = numbers;
      });
    }
  }

  @override
  void didUpdateWidget(MicButton old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller ||
        old.maxLength != widget.maxLength) {
      _replaceSession();
    }
  }

  void _replaceSession() {
    _session
      ?..removeListener(_changed)
      ..dispose();
    final scope = _scope;
    _session = scope == null
        ? null
        : (DictationSession(
            service: scope.service,
            controller: widget.controller,
            language: scope.khmerOnly ? null : scope.language,
            maxLength: widget.maxLength,
            numbers: scope.numbers,
            hold: scope.panel,
            keepEmpty: scope.keepEmpty,
            onChanged: (text) => widget.onChanged?.call(text),
            onProblem: _problem,
            onWritten: (took) => _scope?.onWritten?.call(took),
          )..addListener(_changed));
  }

  void _changed() {
    if (!mounted) return;
    final session = _session;
    final open = (_scope?.panel ?? false) && session != null && session.busy;
    if (open && !_panel.isShowing) {
      // The keyboard would leave no room for the words.
      FocusManager.instance.primaryFocus?.unfocus();
      _panel.show();
    } else if (!open && _panel.isShowing) {
      _panel.hide();
    }
    setState(() {});
  }

  void _problem(DictationProblem problem) {
    if (!mounted) return;
    final l10n = context.l10n;
    showErrorSnackBar(context, switch (problem) {
      DictationProblem.unavailable => l10n.voiceUnavailable,
      DictationProblem.languageMissing => l10n.voiceLanguageMissing,
      DictationProblem.notSent => _scope?.notSent ?? l10n.voiceNotSent,
    });
  }

  /// Leaving the app or a phone call: stop, keep what was said.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    // The question for the microphone lies over the app: it is still there.
    if (state == AppLifecycleState.inactive && (_session?.starting ?? false)) {
      return;
    }
    _session?.stop();
    _session?.quiet();
  }

  /// Turned, or another window size: the bar takes the field's new width.
  @override
  void didChangeMetrics() {
    if (!_panel.isShowing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session
      ?..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final ask = _scope?.beforeStart;
    if (ask != null && !await ask(context)) return;
    if (mounted) await _session?.start();
  }

  Widget _mic(DictationSession session) {
    final t = context.tokens;
    final service = _scope?.service;
    final early = service is EarlySpeechService ? service : null;
    final button = ExcludeFocus(
      // A press longer than half a second starts it too: else the tooltip or
      // the text field around the mic would take it, and nothing would happen.
      child: TooltipTheme(
        data: TooltipTheme.of(context)
            .copyWith(triggerMode: TooltipTriggerMode.manual),
        child: IconButton(
          tooltip: widget.fieldLabel,
          style: widget.big
              ? IconButton.styleFrom(
                  fixedSize: const Size.square(56),
                  backgroundColor: t.textPrimary,
                  foregroundColor: t.onPrimary,
                )
              : null,
          onPressed: _start,
          onLongPress: _start,
          icon: widget.big
              ? const Icon(Icons.mic_rounded, size: 30)
              : Icon(Icons.mic_none_rounded, color: t.textMuted),
        ),
      ),
    );
    if (early == null) return button;
    return Listener(
      onPointerDown: (_) => early.touch(),
      onPointerCancel: (_) => early.untouch(),
      child: button,
    );
  }

  Widget _languageTag(DictationSession session) {
    final t = context.tokens;
    final khmer = session.locale == VoiceLanguage.khmer;
    return Semantics(
      button: true,
      label: khmer ? 'ខ្មែរ → EN' : 'EN → ខ្មែរ',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSizes.radiusChip),
        onTap: () => session.switchLanguage(
          khmer ? VoiceLanguage.english : VoiceLanguage.khmer,
        ),
        child: Container(
          // A thumb-sized target around a small tag.
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: t.surfaceMuted,
              borderRadius: BorderRadius.circular(AppSizes.radiusChip),
            ),
            child: Text(
              khmer ? 'ខ្មែរ' : 'EN',
              style: AppTextTheme.hint.copyWith(
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session == null) return const SizedBox.shrink();
    if (_scope?.panel ?? false) {
      final busy = session.busy;
      final area = context.findAncestorStateOfType<_VoiceBarAreaState>();
      return PopScope(
        canPop: !busy,
        // Back takes back the round, not the page.
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !session.finishing) unawaited(session.cancel());
        },
        child: OverlayPortal(
          controller: _panel,
          overlayChildBuilder: (_) => _VoicePanel(
            session: session,
            area: area,
            language: _scope!.khmerOnly ? null : _languageTag(session),
          ),
          child: Visibility.maintain(visible: !busy, child: _mic(session)),
        ),
      );
    }
    final t = context.tokens;
    final l10n = context.l10n;
    if (session.finishing) {
      return SizedBox.square(
        dimension: widget.big ? 56 : 48,
        child: Padding(
          padding: EdgeInsets.all(widget.big ? 14 : 13),
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: t.textMuted,
          ),
        ),
      );
    }
    // Not a stop for the keyboard's Next key.
    if (!session.listening) {
      return _mic(session);
    }

    final stop = _StopButton(
      big: widget.big,
      tooltip: l10n.voiceListening,
      level: session.level,
      hearing: session.hearing,
      onPressed: session.stop,
    );
    if (widget.compact) return ExcludeFocus(child: stop);

    final khmerOnly = _scope?.khmerOnly ?? false;
    final tag = _languageTag(session);
    final cancel = IconButton(
      tooltip: MaterialLocalizations.of(context).cancelButtonLabel,
      onPressed: session.cancel,
      icon: Icon(Icons.close_rounded, color: t.textMuted),
    );
    return ExcludeFocus(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        // The big one sits at the start of a bar; the small one at the end
        // of a field, where the mic was.
        children: widget.big
            ? [stop, if (!khmerOnly) tag, cancel]
            : [if (!khmerOnly) tag, cancel, stop],
      ),
    );
  }
}

/// What is being said, in a small bar: the sound as a wave, so it is plain
/// the mic works, and the words above it, on as many lines as they need.
/// Red stop (or a tap beside the bar) puts them into the field, ✕ drops
/// them, and the seller can hear the recording first.
class _VoicePanel extends StatelessWidget {
  const _VoicePanel({required this.session, this.area, this.language});

  final DictationSession session;

  /// What the bar covers; without one it is at the foot of the screen.
  final _VoiceBarAreaState? area;
  final Widget? language;

  @override
  Widget build(BuildContext context) {
    // The whole screen's: the page below has taken its own part out.
    final screen =
        Overlay.of(context).context
            .getInheritedWidgetOfExactType<MediaQuery>()
            ?.data ??
        MediaQuery.of(context);
    final box = area?.context.findRenderObject() as RenderBox?;
    final size = box != null && box.hasSize ? box.size : null;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: session.reviewing ? session.use : session.stop,
          ),
        ),
        if (area != null && size != null)
          Positioned(
            left: 0,
            top: 0,
            width: size.width,
            child: CompositedTransformFollower(
              link: area!.link,
              targetAnchor: Alignment.bottomLeft,
              followerAnchor: Alignment.bottomLeft,
              child: _bar(context, minHeight: size.height),
            ),
          )
        else
          Positioned(
            left: 12 + screen.viewPadding.left,
            right: 12 + screen.viewPadding.right,
            bottom:
                12 +
                math.max(screen.viewPadding.bottom, screen.viewInsets.bottom),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: _bar(context),
              ),
            ),
          ),
      ],
    );
  }

  Widget _bar(BuildContext context, {double minHeight = 0}) {
    final t = context.tokens;
    final l10n = context.l10n;
    final words = session.said;
    // Only when there is something to tell; the wave says the rest.
    final note = words.isNotEmpty
        ? null
        : session.reviewing
        ? l10n.voiceNoWords
        : session.finishing
        ? l10n.voiceWriting
        : !session.hearing
        ? l10n.voiceStarting
        : session.tooQuiet
        ? l10n.voiceTooQuiet
        : null;
    final wrong = session.reviewing || session.tooQuiet;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Material(
        color: t.surface,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: t.dividerStrong),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (words.isNotEmpty || note != null)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 132),
                // Reversed, so the newest words stay in view.
                child: SingleChildScrollView(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      note ?? words,
                      style: note == null
                          ? AppTextTheme.body.copyWith(color: t.textPrimary)
                          : AppTextTheme.hint.copyWith(
                              color: wrong ? t.dangerText : t.textMuted,
                            ),
                    ),
                  ),
                ),
              ),
            LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .cancelButtonLabel,
                    onPressed: session.finishing ? null : session.cancel,
                    icon: Icon(Icons.close_rounded, color: t.textMuted),
                  ),
                  if (session.listening) ?language,
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: _VoiceWave(session: session),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (session.canReplay)
                    _hear(context, label: box.maxWidth >= 480),
                  _end(context),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hear(BuildContext context, {required bool label}) {
    final t = context.tokens;
    final text = context.l10n.voiceHearMyself;
    final icon = Icon(
      session.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
    );
    final onPressed = session.finishing || !session.hearing
        ? null
        : session.playing
        ? session.quiet
        : session.listenBack;
    if (!label) {
      return IconButton(
        tooltip: text,
        color: t.textPrimary,
        onPressed: onPressed,
        icon: icon,
      );
    }
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: t.textPrimary,
        textStyle: AppTextTheme.label,
      ),
      onPressed: onPressed,
      icon: icon,
      label: Text(text),
    );
  }

  /// Red stop; then the words into the field, or again when there are none.
  Widget _end(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    if (session.finishing) {
      return SizedBox.square(
        dimension: 48,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: t.textMuted,
          ),
        ),
      );
    }
    if (session.listening) {
      return _StopButton(
        big: false,
        tooltip: l10n.voiceListening,
        level: session.level,
        hearing: session.hearing,
        onPressed: session.stop,
      );
    }
    final nothing = session.said.isEmpty;
    return IconButton.filled(
      style: IconButton.styleFrom(
        backgroundColor: t.textPrimary,
        foregroundColor: t.onPrimary,
      ),
      tooltip: nothing ? l10n.voiceRetry : l10n.voiceUse,
      onPressed: nothing
          ? () async {
              await session.cancel();
              await session.start();
            }
          : session.use,
      icon: Icon(nothing ? Icons.mic_rounded : Icons.check_rounded),
    );
  }
}

/// The sound of the round: the newest at the end while listening; all of
/// it, and how far it has played, after that.
class _VoiceWave extends StatefulWidget {
  const _VoiceWave({required this.session});

  final DictationSession session;

  @override
  State<_VoiceWave> createState() => _VoiceWaveState();
}

class _VoiceWaveState extends State<_VoiceWave>
    with SingleTickerProviderStateMixin {
  late final _played = AnimationController(vsync: this);

  @override
  void didUpdateWidget(_VoiceWave old) {
    super.didUpdateWidget(old);
    final playing = widget.session.playing;
    if (playing && !_played.isAnimating) {
      _played.duration =
          VoiceLevels.every * math.max(1, widget.session.levels.all.length);
      unawaited(_played.forward(from: 0));
    } else if (!playing) {
      _played.value = 0;
    }
  }

  @override
  void dispose() {
    _played.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final session = widget.session;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _BarsPainter(
            levels: session.levels,
            played: _played,
            whole: !session.listening,
            color: session.listening ? t.dangerText : t.textPrimary,
            still: t.dividerStrong,
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.levels,
    required this.played,
    required this.whole,
    required this.color,
    required this.still,
  }) : super(repaint: Listenable.merge([levels, played]));

  final VoiceLevels levels;
  final Animation<double> played;

  /// All of the round, else its last seconds.
  final bool whole;
  final Color color;
  final Color still;

  static const _bar = 3.0;
  static const _step = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final n = size.width ~/ _step;
    final all = levels.all;
    final paint = Paint()
      ..strokeWidth = _bar
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < n; i++) {
      var level = 0.0;
      var on = false;
      if (whole) {
        if (all.isNotEmpty) {
          final from = i * all.length ~/ n;
          final to = math.max(from + 1, (i + 1) * all.length ~/ n);
          level = all.sublist(from, to).reduce(math.max);
          on = i < played.value * n;
        }
      } else {
        final at = all.length - n + i;
        if (at >= 0) {
          level = all[at];
          on = true;
        }
      }
      // A quiet room is under 0.1: that stays a dot.
      final height =
          _bar + (size.height - 2 * _bar) * ((level - 0.1) / 0.75).clamp(0, 1);
      final x = i * _step + _step / 2;
      canvas.drawLine(
        Offset(x, (size.height - height + _bar) / 2),
        Offset(x, (size.height + height - _bar) / 2),
        paint..color = on ? color : still,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.levels != levels ||
      old.whole != whole ||
      old.color != color ||
      old.still != still;
}

/// Red while listening, with rings rippling out like a sound wave: they
/// reach further the louder the voice, so it is plain the phone hears.
/// Tap to stop.
class _StopButton extends StatefulWidget {
  const _StopButton({
    required this.big,
    required this.tooltip,
    required this.level,
    required this.hearing,
    required this.onPressed,
  });

  final bool big;
  final String tooltip;

  /// The voice's loudness, 0 to 1.
  final ValueListenable<double> level;

  /// Grey until the microphone is on: red means talk.
  final bool hearing;
  final VoidCallback onPressed;

  @override
  State<_StopButton> createState() => _StopButtonState();
}

class _StopButtonState extends State<_StopButton>
    with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  /// The loudness eased, so the rings swell and settle instead of jumping.
  double _loud = 0;

  @override
  void initState() {
    super.initState();
    _wave.addListener(_ease);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "Remove animations" in the phone's settings: one still ring.
    if (MediaQuery.disableAnimationsOf(context)) {
      _wave
        ..stop()
        ..value = 0.5;
    } else if (!_wave.isAnimating) {
      unawaited(_wave.repeat());
    }
  }

  void _ease() {
    final target = widget.level.value;
    // Up fast, down slowly, like a level meter.
    _loud += (target - _loud) * (target > _loud ? 0.35 : 0.08);
  }

  @override
  void dispose() {
    _wave
      ..removeListener(_ease)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.big ? 56.0 : 36.0;
    final red = widget.hearing
        ? context.tokens.dangerText
        : context.tokens.textMuted;
    return CustomPaint(
      painter: _WavePainter(
        wave: _wave,
        loud: () => _loud,
        color: red,
        radius: size / 2,
        reach: widget.big ? 22 : 12,
      ),
      child: IconButton(
        tooltip: widget.tooltip,
        onPressed: widget.onPressed,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints.tight(Size.square(widget.big ? 56 : 48)),
        icon: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: red, shape: BoxShape.circle),
          child: Icon(
            Icons.stop_rounded,
            color: Colors.white,
            size: widget.big ? 30 : 22,
          ),
        ),
      ),
    );
  }
}

/// Three rings leaving the button one after another, and a soft glow that
/// grows with the voice. Painted around the button, outside its box.
class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.wave,
    required this.loud,
    required this.color,
    required this.radius,
    required this.reach,
  }) : super(repaint: wave);

  final Animation<double> wave;
  final double Function() loud;
  final Color color;
  final double radius;

  /// How far past the button the rings go at full voice.
  final double reach;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final level = loud();
    // Rings still move in a quiet room, so it never looks frozen.
    final far = reach * (0.45 + 0.55 * level);
    canvas.drawCircle(
      center,
      radius + far * 0.35 * level,
      Paint()..color = color.withValues(alpha: 0.18),
    );
    for (var i = 0; i < 3; i++) {
      final p = (wave.value + i / 3) % 1;
      canvas.drawCircle(
        center,
        radius + far * p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * (1 - p) + 0.5
          ..color = color.withValues(alpha: 0.55 * (1 - p)),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.color != color || old.radius != radius || old.reach != reach;
}

/// The bordered search box the pickers use, with a [MicButton] that fills
/// it. Owns its controller so a stateless sheet can use it.
class MicSearchField extends StatefulWidget {
  const MicSearchField({
    required this.hintText,
    required this.onChanged,
    super.key,
  });

  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  State<MicSearchField> createState() => _MicSearchFieldState();
}

class _MicSearchFieldState extends State<MicSearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      onChanged: widget.onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: widget.hintText,
        prefixIcon: Icon(Icons.search_rounded, color: context.tokens.textMuted),
        suffixIcon: MicButton(
          fieldLabel: widget.hintText,
          controller: _controller,
          onChanged: widget.onChanged,
          compact: true,
        ),
      ),
    );
  }
}
