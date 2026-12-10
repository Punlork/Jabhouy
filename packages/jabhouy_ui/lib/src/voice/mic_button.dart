import 'package:flutter/material.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/src/theme/app_tokens.dart';
import 'package:jabhouy_ui/src/theme/text_theme.dart';
import 'package:jabhouy_ui/src/utils/snack_bar.dart';
import 'package:jabhouy_ui/src/voice/dictation.dart';
import 'package:jabhouy_ui/src/voice/speech_service.dart';

/// Makes voice input available below it. The app puts one above the router
/// only when `Feature.voiceInput` is on, so no scope means no mic buttons.
class VoiceScope extends InheritedWidget {
  const VoiceScope({
    required this.service,
    required super.child,
    this.language,
    super.key,
  });

  final SpeechService service;

  /// The app-wide language memory; see [VoiceLanguage].
  final VoiceLanguage? language;

  static VoiceScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VoiceScope>();

  @override
  bool updateShouldNotify(VoiceScope old) =>
      service != old.service || language != old.language;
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = VoiceScope.maybeOf(context);
    if (scope?.service != _scope?.service ||
        scope?.language != _scope?.language) {
      _scope = scope;
      _replaceSession();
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
            language: scope.language,
            maxLength: widget.maxLength,
            onChanged: (text) => widget.onChanged?.call(text),
            onProblem: _problem,
          )..addListener(_changed));
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _problem(DictationProblem problem) {
    if (!mounted) return;
    final l10n = context.l10n;
    showErrorSnackBar(context, switch (problem) {
      DictationProblem.unavailable => l10n.voiceUnavailable,
      DictationProblem.languageMissing => l10n.voiceLanguageMissing,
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

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session == null) return const SizedBox.shrink();
    final t = context.tokens;
    final l10n = context.l10n;
    // Not a stop for the keyboard's Next key.
    if (!session.listening) {
      return ExcludeFocus(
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
    }

    final stop = _StopButton(
      big: widget.big,
      tooltip: l10n.voiceListening,
      onPressed: session.stop,
    );
    if (widget.compact) return ExcludeFocus(child: stop);

    final khmer = session.locale == VoiceLanguage.khmer;
    final tag = Semantics(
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
        children: widget.big ? [stop, tag, cancel] : [tag, cancel, stop],
      ),
    );
  }
}

/// Red and gently pulsing while listening: tap to stop.
class _StopButton extends StatefulWidget {
  const _StopButton({
    required this.big,
    required this.tooltip,
    required this.onPressed,
  });

  final bool big;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  State<_StopButton> createState() => _StopButtonState();
}

class _StopButtonState extends State<_StopButton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.big ? 56.0 : 36.0;
    final red = context.tokens.dangerText;
    return IconButton(
      tooltip: widget.tooltip,
      onPressed: widget.onPressed,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tight(Size.square(widget.big ? 56 : 48)),
      icon: FadeTransition(
        opacity: Tween<double>(begin: 1, end: 0.6).animate(_pulse),
        child: Container(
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
