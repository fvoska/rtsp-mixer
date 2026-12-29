import 'package:flutter/material.dart';

import 'setup_style.dart';

/// One question of a form: the name above, and what is wrong below.
class SetupField extends StatefulWidget {
  const SetupField({
    super.key,
    required this.style,
    required this.label,
    required this.hint,
    required this.controller,
    this.focusNode,
    this.error,
    this.validator,
    this.onSubmitted,
    this.onChanged,
    this.enabled = true,
    this.autofocus = false,
    this.secret = false,
    this.last = false,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
  });

  final SetupStyle style;
  final String label;
  final String hint;
  final TextEditingController controller;
  final FocusNode? focusNode;

  /// Said by the other side, after the form itself was fine.
  final String? error;
  final FormFieldValidator<String>? validator;
  final VoidCallback? onSubmitted;
  final VoidCallback? onChanged;
  final bool enabled;
  final bool autofocus;
  final bool secret;
  final bool last;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;

  @override
  State<SetupField> createState() => _SetupFieldState();
}

class _SetupFieldState extends State<SetupField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final hidden = widget.secret && !_shown;
    OutlineInputBorder border(Color? color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(style.keyRadius),
          borderSide: color == null
              ? BorderSide.none
              : BorderSide(color: color, width: width),
        );
    final field = TextFormField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      obscureText: hidden,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: widget.keyboardType,
      textCapitalization: widget.capitalization,
      textInputAction:
          widget.last ? TextInputAction.done : TextInputAction.next,
      validator: widget.validator,
      onChanged: (_) => widget.onChanged?.call(),
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      cursorColor: style.fieldInk,
      style: style.body(17, color: style.fieldInk, height: 1.3),
      decoration: InputDecoration(
        filled: true,
        fillColor: style.field,
        hoverColor: Colors.transparent,
        hintText: widget.hint,
        hintStyle: style.body(17, color: style.fieldHint, height: 1.3),
        contentPadding: EdgeInsets.fromLTRB(
            16, 16, widget.secret ? 56 : 16, 16),
        border: border(style.fieldBorder, 1),
        enabledBorder: border(style.fieldBorder, 1),
        disabledBorder: border(style.fieldBorder, 1),
        focusedBorder: border(style.link, 3),
        errorBorder: border(style.error, 2),
        focusedErrorBorder: border(style.error, 3),
        errorText: widget.error,
        errorMaxLines: 8,
        errorStyle: style.body(15, color: style.error),
      ),
    );
    return Stack(
      children: [
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.label, style: _labelStyle),
              const SizedBox(height: 6),
              field,
            ],
          ),
        ),
        if (widget.secret)
          Positioned.fill(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Pushes the key down by exactly the label's height.
                ExcludeSemantics(
                  child: Visibility(
                    visible: false,
                    maintainState: true,
                    maintainAnimation: true,
                    maintainSize: true,
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(widget.label, style: _labelStyle),
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: IconButton(
                    tooltip: hidden ? 'Show the key' : 'Hide the key',
                    color: style.fieldInk,
                    onPressed: () => setState(() => _shown = !_shown),
                    icon: Icon(hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  TextStyle get _labelStyle => widget.style.label(16).copyWith(
        fontWeight: widget.style.isToy ? FontWeight.w800 : FontWeight.w500,
      );
}
