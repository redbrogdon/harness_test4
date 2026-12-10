import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../themes/design_tokens.dart';

/// Accessible themed text input using `ColorScheme.outline` for WCAG 1.4.11
/// (`>= 3:1`) resting borders and [AppDesignTokens] corner geometry.
final class const AppTextField({
  /// Accessible label describing the field.
  required final String label,

  /// Optional placeholder text shown when empty.
  final String? hintText,

  /// Optional supporting guidance displayed below the field.
  final String? helperText,

  /// Optional validation error message; activates error border styling.
  final String? errorText,

  /// Optional leading icon inside the input box.
  final IconData? prefixIcon,

  /// Optional custom trailing widget inside the input box.
  final Widget? suffixIcon,

  /// Optional controller bound to the underlying [TextField].
  final TextEditingController? controller,

  /// Optional focus node controlling keyboard focus.
  final FocusNode? focusNode,

  /// Whether the input requests focus automatically when mounted.
  final bool autofocus = false,

  /// Whether the input accepts interaction.
  final bool enabled = true,

  /// Whether the input is read-only (useful for showcase previews).
  final bool readOnly = false,

  /// Minimum number of visible lines for multi-line inputs.
  final int? minLines,

  /// Maximum number of visible text lines.
  final int? maxLines = 1,

  /// Optional keyboard type (e.g., [TextInputType.multiline]).
  final TextInputType? keyboardType,

  /// Text capitalization behavior for soft keyboards.
  final TextCapitalization textCapitalization = TextCapitalization.sentences,

  /// Optional input formatters applied as the user types or pastes.
  final List<TextInputFormatter>? inputFormatters,

  /// Optional change callback.
  final ValueChanged<String>? onChanged,

  /// Optional submit callback.
  final ValueChanged<String>? onSubmitted,

  /// Optional keyboard action button type.
  final TextInputAction? textInputAction,
  super.key,
}) extends StatelessWidget {
  /// Creates an [AppTextField].
  this;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);
    final double stroke = tokens.borderWidth >= 1.5 ? tokens.borderWidth : 1.0;
    final BorderRadius radius = BorderRadius.circular(tokens.radiusMd);

    final Widget? resolvedSuffixIcon;
    if (suffixIcon != null) {
      resolvedSuffixIcon = suffixIcon;
    } else if (errorText != null) {
      resolvedSuffixIcon = ExcludeSemantics(
        child: Icon(Icons.error_outline, size: 20, color: scheme.error),
      );
    } else {
      resolvedSuffixIcon = null;
    }

    return TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      enabled: enabled,
      readOnly: readOnly,
      minLines: minLines,
      maxLines: maxLines,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: textInputAction,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        helperText: helperText,
        errorText: errorText,
        errorMaxLines: 2,
        helperMaxLines: 2,
        filled: true,
        fillColor: enabled
            ? scheme.surfaceContainerLowest
            : scheme.surfaceContainerLow,
        prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 20) : null,
        suffixIcon: resolvedSuffixIcon,
        errorStyle: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: scheme.error),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.outline, width: stroke),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.outline, width: stroke),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.outlineVariant, width: stroke),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.primary, width: stroke + 1.0),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.error, width: stroke),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.error, width: stroke + 1.0),
        ),
      ),
    );
  }
}
