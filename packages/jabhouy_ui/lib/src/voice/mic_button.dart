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
    this.numbers = normalizeSpokenNumbers,
    this.onWritten,
    this.notSent,
    super.key,
  });

  final SpeechService service;

  /// The app-wide language memory; see [VoiceLanguage].
  final VoiceLanguage? language;

  /// [service] knows no other language: no language tag.
  final bool khmerOnly;

  /// The words show in a panel over the page while they are said, and go
  /// into the field at the end; else straight into the field.
  final bool panel;

  /// See [DictationSession.numbers]. The same function on every build, not
  /// a new closure: a change writes the last words again.
  final String Function(String words) numbers;

  /// See [DictationSession.onWritten].
  final ValueChanged<Duration>? onWritten;

  /// What to say when [service] lost the words; null for the usual one,
  /// about the computer.
  final String? notSent;

  static VoiceScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VoiceScope>();

  @override
  bool updateShouldNotify(VoiceScope old) =>
      service != old.service ||
      language != old.language ||
      panel != old.panel ||
      numbers != old.numbers;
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
        scope?.panel != _scope?.panel;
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
            onChanged: (text) => widget.onChanged?.call(text),
            onProblem: _problem,
            onWritten: (took) => _scope?.onWritten?.call(took),
          )..addListener(_changed));
  }

  void _changed() {
    if (!mounted) return;
    final session = _session;
    final open =
        (_scope?.panel ?? false) &&
        session != null &&
        (session.listening || session.finishing);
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
    if (state != AppLifecycleState.resumed) _session?.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session
      ?..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  Widget _mic(DictationSession session) {
    final t = context.tokens;
    final service = _scope?.service;
    final early = service is EarlySpeechService ? service : null;
    final button = ExcludeFocus(
      child: IconButton(
        tooltip: widget.fieldLabel,
        style: widget.big
            ? IconButton.styleFrom(
                fixedSize: const Size.square(56),
                backgroundColor: t.textPrimary,
                foregroundColor: t.onPrimary,
              )
            : null,
        onPressed: session.start,
        icon: widget.big
            ? const Icon(Icons.mic_rounded, size: 30)
            : Icon(Icons.mic_none_rounded, color: t.textMuted),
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
      final busy = session.listening || session.finishing;
      return PopScope(
        canPop: !busy,
        // Back takes back the round, not the page.
        onPopInvokedWithResult: (popped, _) {
          if (!popped && session.listening) unawaited(session.cancel());
        },
        child: OverlayPortal(
          controller: _panel,
          overlayChildBuilder: (_) => _VoicePanel(
            session: session,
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

/// What is being said, over the page: the words as they come, on as many
/// lines as they need. Red stop (or a tap beside it) puts them into the
/// field, ✕ drops them.
class _VoicePanel extends StatelessWidget {
  const _VoicePanel({required this.session, this.language});

  final DictationSession session;
  final Widget? language;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    // The whole screen's: the page below has taken its own part out.
    final screen =
        Overlay.of(context).context
            .getInheritedWidgetOfExactType<MediaQuery>()
            ?.data ??
        MediaQuery.of(context);
    final words = session.said;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: session.stop,
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.35)),
          ),
        ),
        Positioned(
          left: 12 + screen.viewPadding.left,
          right: 12 + screen.viewPadding.right,
          bottom:
              12 +
              math.max(screen.viewPadding.bottom, screen.viewInsets.bottom),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Material(
                color: t.surface,
                elevation: 8,
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: 64,
                          maxHeight: screen.size.height * 0.4,
                        ),
                        // Reversed, so the newest words stay in view.
                        child: SingleChildScrollView(
                          reverse: true,
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              words.isEmpty ? l10n.voiceListening : words,
                              style: AppTextTheme.body.copyWith(
                                fontSize: 20,
                                height: 1.6,
                                color: words.isEmpty
                                    ? t.textMuted
                                    : t.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          IconButton(
                            tooltip: MaterialLocalizations.of(context)
                                .cancelButtonLabel,
                            onPressed: session.listening
                                ? session.cancel
                                : null,
                            icon: Icon(Icons.close_rounded, color: t.textMuted),
                          ),
                          ?language,
                          const Spacer(),
                          if (session.finishing)
                            SizedBox.square(
                              dimension: 56,
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: t.textMuted,
                                ),
                              ),
                            )
                          else
                            _StopButton(
                              big: true,
                              tooltip: l10n.voiceListening,
                              level: session.level,
                              hearing: session.hearing,
                              onPressed: session.stop,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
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
