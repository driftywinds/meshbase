import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';
import '../theme/meshbase_theme.dart';

/// Monospace text for the terminal screens.
TextStyle terminalStyle(
  BuildContext context, {
  Color? color,
  double size = 13.5,
}) => TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: MeshbaseTheme.emojiFallback,
  fontSize: size,
  height: 1.45,
  color: color ?? context.palette.textPrimary,
);

/// A scrolling terminal log that stays pinned to the newest line.
///
/// [revision] changes whenever the content grows (a new line, or a reply that
/// arrived for an existing line); the log then scrolls to the end unless the
/// reader has scrolled well away from it.
class TerminalLog extends StatefulWidget {
  const TerminalLog({
    required this.itemCount,
    required this.itemBuilder,
    required this.revision,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final int revision;

  @override
  State<TerminalLog> createState() => _TerminalLogState();
}

class _TerminalLogState extends State<TerminalLog> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _toEnd(animate: false);
  }

  @override
  void didUpdateWidget(TerminalLog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _toEnd(animate: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toEnd({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      if (animate && position.maxScrollExtent - position.pixels > 240) return;
      final end = position.maxScrollExtent;
      if (animate) {
        _scroll.animateTo(
          end,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(end);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: ListView.builder(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.symmetric(
          horizontal: MeshbaseSpace.md,
          vertical: MeshbaseSpace.md,
        ),
        itemCount: widget.itemCount,
        itemBuilder: widget.itemBuilder,
      ),
    );
  }
}

/// One command and its reply: `> command` in the accent colour, the reply
/// beneath it as plain output. An optional [time] sits in a dim gutter.
class TerminalEntry extends StatelessWidget {
  const TerminalEntry({
    required this.command,
    this.reply,
    this.pending = false,
    this.time,
    this.isReply = false,
    super.key,
  });

  /// The command text, without the prompt.
  final String command;

  /// Output shown under the command.
  final String? reply;

  /// A command still waiting for its reply.
  final bool pending;

  /// Dim time stamp in the left gutter.
  final String? time;

  /// The entry is output only (no prompt): [command] is printed as is.
  final bool isReply;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text.rich(
          TextSpan(
            children: <InlineSpan>[
              if (!isReply)
                TextSpan(
                  text: '> ',
                  style: terminalStyle(
                    context,
                    color: context.palette.accent,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              TextSpan(text: command),
            ],
          ),
          style: terminalStyle(
            context,
            color: isReply
                ? context.palette.textPrimary
                : context.palette.onAccentContainer,
          ),
        ),
        if (pending)
          Text(
            '…',
            style: terminalStyle(context, color: context.palette.textSecondary),
          )
        else if (reply != null)
          Text(reply!, style: terminalStyle(context)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: time == null
          ? body
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 46,
                  child: Text(
                    time!,
                    style: terminalStyle(
                      context,
                      color: context.palette.textSecondary,
                      size: 11.5,
                    ),
                  ),
                ),
                Expanded(child: body),
              ],
            ),
    );
  }
}

/// The empty terminal: a dim prompt and a line saying what to do.
class TerminalEmpty extends StatelessWidget {
  const TerminalEmpty({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(MeshbaseSpace.xl),
      child: Align(
        alignment: Alignment.topLeft,
        child: Text.rich(
          TextSpan(
            children: <InlineSpan>[
              TextSpan(
                text: '> ',
                style: terminalStyle(context, color: context.palette.accent),
              ),
              TextSpan(text: text),
            ],
          ),
          style: terminalStyle(context, color: context.palette.textSecondary),
        ),
      ),
    );
  }
}

/// The prompt line at the bottom of a terminal screen: `>` then a bare
/// monospace field and a Send action. [footnote] (a byte counter, say) takes
/// room only when it is set.
class TerminalInput extends StatelessWidget {
  const TerminalInput({
    required this.controller,
    required this.hint,
    required this.canSend,
    required this.onSubmit,
    this.enabled = true,
    this.footnote,
    this.footnoteColor,
    this.maxBytes,
    super.key,
  });

  final TextEditingController controller;
  final String hint;
  final bool canSend;
  final bool enabled;
  final VoidCallback onSubmit;
  final String? footnote;
  final Color? footnoteColor;

  /// UTF-8 byte budget for [controller]'s text (the CLI command limit). When
  /// set, a compact `used / max B` counter is always shown, the near-limit
  /// copy warns with `N B left — shorten to send` (or over), and the Send
  /// action is disabled while the text is over budget. Text is never
  /// truncated.
  final int? maxBytes;

  @override
  Widget build(BuildContext context) {
    const none = InputBorder.none;
    final maxBytes = this.maxBytes;
    final usedBytes = maxBytes == null
        ? 0
        : utf8.encode(controller.text).length;
    final tooLong = maxBytes != null && usedBytes > maxBytes;
    final remaining = maxBytes == null ? 0 : maxBytes - usedBytes;
    // Near-but-not-at the ceiling earns the shortened warning; exactly at
    // the ceiling the compact readout still tells the whole budget.
    final nearLimit = maxBytes != null && remaining > 0 && remaining <= 60;
    final counterText = maxBytes == null
        ? null
        : tooLong
        ? Strings.bytesOverShorten(-remaining)
        : nearLimit
        ? Strings.bytesLeftShorten(remaining)
        : Strings.messageByteCounter(usedBytes, maxBytes);
    return ColoredBox(
      color: context.palette.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MeshbaseSpace.md,
            MeshbaseSpace.xs,
            MeshbaseSpace.xs,
            MeshbaseSpace.xs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    '>',
                    style: terminalStyle(
                      context,
                      color: context.palette.accent,
                      size: 16,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: MeshbaseSpace.sm),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      enabled: enabled,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.send,
                      style: terminalStyle(context, size: 14.5),
                      cursorColor: context.palette.accent,
                      decoration: InputDecoration(
                        hintText: hint,
                        hintStyle: terminalStyle(
                          context,
                          color: context.palette.textSecondary,
                          size: 14.5,
                        ),
                        isDense: true,
                        filled: false,
                        border: none,
                        enabledBorder: none,
                        focusedBorder: none,
                        disabledBorder: none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                      ),
                      onSubmitted: (_) => onSubmit(),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: context.palette.accent,
                      disabledForegroundColor: context.palette.textSecondary,
                    ),
                    onPressed: canSend && !tooLong ? onSubmit : null,
                    child: const Text(Strings.sendAction),
                  ),
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: (counterText == null && footnote == null)
                    ? const SizedBox(width: double.infinity)
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            left: MeshbaseSpace.lg,
                            bottom: MeshbaseSpace.xs,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (counterText != null)
                                Text(
                                  counterText,
                                  key: const ValueKey<String>(
                                    'terminal-byte-counter',
                                  ),
                                  style: terminalStyle(
                                    context,
                                    color: tooLong
                                        ? context.palette.danger
                                        : nearLimit
                                        ? context.palette.warning
                                        : context.palette.textSecondary,
                                    size: 11.5,
                                  ),
                                ),
                              if (footnote != null)
                                Text(
                                  footnote!,
                                  style: terminalStyle(
                                    context,
                                    color:
                                        footnoteColor ??
                                        context.palette.textSecondary,
                                    size: 11.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
