// CivilConnect Accessible Text Field with Animated Focus & Error States

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/civilconnect_tokens.dart';

class CivilConnectTextField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? hintText;
  final IconData? prefixIcon;
  final Widget? customPrefix;
  final Widget? suffixWidget;
  final bool obscureText;
  final bool showVisibilityToggle;
  final VoidCallback? onToggleVisibility;
  final TextInputType keyboardType;
  final TextCapitalization textCapitalization;
  final int? maxLength;
  final bool readOnly;
  final bool enabled;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;
  final String? errorText;
  final String? suffixText;
  final TextAlign textAlign;
  final TextStyle? inputStyle;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;

  const CivilConnectTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hintText,
    this.prefixIcon,
    this.customPrefix,
    this.suffixWidget,
    this.obscureText = false,
    this.showVisibilityToggle = false,
    this.onToggleVisibility,
    this.keyboardType = TextInputType.text,
    this.textCapitalization = TextCapitalization.none,
    this.maxLength,
    this.readOnly = false,
    this.enabled = true,
    this.onTap,
    this.onChanged,
    this.errorText,
    this.suffixText,
    this.textAlign = TextAlign.start,
    this.inputStyle,
    this.inputFormatters,
    this.autofillHints,
    this.textInputAction,
  });

  @override
  State<CivilConnectTextField> createState() => _CivilConnectTextFieldState();
}

class _CivilConnectTextFieldState extends State<CivilConnectTextField> {
  final FocusNode _focusNode = FocusNode();
  bool _hasFocus = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted && _hasFocus != _focusNode.hasFocus) {
      setState(() => _hasFocus = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final focusDuration = CivilConnectMotion.effectiveDuration(
      context,
      CivilConnectDurations.inputFocus,
    );

    final Color borderColor = hasError
        ? CivilConnectColors.error
        : (_hasFocus
            ? CivilConnectColors.carbonBlack
            : CivilConnectColors.borderColor);

    final Color bgColor = !widget.enabled
        ? CivilConnectColors.lightNeutral
        : (_hasFocus
            ? CivilConnectColors.pureWhite
            : CivilConnectColors.warmWhite);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label.isNotEmpty) ...[
          Text(
            widget.label,
            style: CivilConnectTypography.formLabel(
              color: hasError
                  ? CivilConnectColors.error
                  : CivilConnectColors.carbonBlack,
            ),
          ),
          const SizedBox(height: 6),
        ],
        AnimatedContainer(
          duration: focusDuration,
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 56),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius:
                BorderRadius.circular(CivilConnectRadius.inputField),
            border: Border.all(
              color: borderColor,
              width: (_hasFocus || hasError) ? 2.0 : 1.2,
            ),
            boxShadow: (_hasFocus && !hasError)
                ? [
                    BoxShadow(
                      color: CivilConnectColors.signatureYellow
                          .withValues(alpha: 0.45),
                      blurRadius: 0,
                      spreadRadius: 2.5,
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: TextField(
            controller: widget.controller,
            focusNode: _focusNode,
            obscureText: widget.obscureText,
            keyboardType: widget.keyboardType,
            textCapitalization: widget.textCapitalization,
            maxLength: widget.maxLength,
            readOnly: widget.readOnly,
            enabled: widget.enabled,
            onTap: widget.onTap,
            onChanged: widget.onChanged,
            textAlign: widget.textAlign,
            inputFormatters: widget.inputFormatters,
            autofillHints: widget.autofillHints,
            textInputAction: widget.textInputAction,
            style: widget.inputStyle ??
                CivilConnectTypography.body(
                  color: widget.enabled
                      ? CivilConnectColors.carbonBlack
                      : CivilConnectColors.secondaryText,
                  weight: FontWeight.w500,
                ),
            decoration: InputDecoration(
              counterText: '',
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              isDense: false,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 16,
              ),
              hintText: widget.hintText,
              hintStyle: CivilConnectTypography.body(
                color: CivilConnectColors.secondaryText.withValues(alpha: 0.75),
                weight: FontWeight.w400,
              ),
              suffixText: widget.suffixText,
              suffixStyle: CivilConnectTypography.supporting(
                color: CivilConnectColors.secondaryText,
                weight: FontWeight.w600,
              ),
              prefixIcon: widget.customPrefix ??
                  (widget.prefixIcon != null
                      ? Icon(
                          widget.prefixIcon,
                          size: 20,
                          color: _hasFocus
                              ? CivilConnectColors.carbonBlack
                              : CivilConnectColors.secondaryText,
                        )
                      : null),
              suffixIcon: widget.showVisibilityToggle
                  ? IconButton(
                      onPressed: widget.onToggleVisibility,
                      tooltip:
                          widget.obscureText ? 'Show password' : 'Hide password',
                      icon: AnimatedSwitcher(
                        duration: CivilConnectMotion.effectiveDuration(
                          context,
                          const Duration(milliseconds: 180),
                        ),
                        transitionBuilder: (child, anim) =>
                            ScaleTransition(scale: anim, child: child),
                        child: Icon(
                          widget.obscureText
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          key: ValueKey(widget.obscureText),
                          color: _hasFocus
                              ? CivilConnectColors.carbonBlack
                              : CivilConnectColors.secondaryText,
                          size: 20,
                        ),
                      ),
                    )
                  : widget.suffixWidget,
            ),
          ),
        ),
        AnimatedSize(
          duration: focusDuration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: hasError
              ? Padding(
                  padding: const EdgeInsets.only(top: 6, left: 2),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 15,
                        color: CivilConnectColors.error,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          widget.errorText!,
                          style: CivilConnectTypography.supporting(
                            color: CivilConnectColors.error,
                            weight: FontWeight.w600,
                            size: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
