import 'package:flutter/services.dart';

/// Formats local-time display strings and normalizes single-line title input.
abstract final class TodoFormatting {
  static const List<String> _monthNames = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Formats a UTC [timestamp] into a concise local-time string such as
  /// `Dec 10, 2026 • 2:30 PM`.
  static String formatLocalTimestamp(DateTime timestamp) {
    final DateTime local = timestamp.toLocal();
    final String month = _monthNames[local.month - 1];
    final int hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final String minute = local.minute.toString().padLeft(2, '0');
    final String period = local.hour >= 12 ? 'PM' : 'AM';
    return '$month ${local.day}, ${local.year} • $hour12:$minute $period';
  }

  /// Collapses line breaks and tabs inside [notes] into spaces for single-line
  /// preview rendering in task list cards.
  static String formatNotesPreview(String notes) {
    return notes.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
  }
}

/// [TextInputFormatter] that collapses pasted `\r`, `\n`, and `\t` runs into
/// single spaces so single-line task titles never retain hidden control chars.
final class SingleLineTitleFormatter extends TextInputFormatter {
  /// Creates a [SingleLineTitleFormatter].
  const SingleLineTitleFormatter();

  static final RegExp _lineBreakOrTab = RegExp(r'[\r\n\t]+');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!_lineBreakOrTab.hasMatch(newValue.text)) {
      return newValue;
    }

    final String collapsed = newValue.text.replaceAll(_lineBreakOrTab, ' ');
    final int clampedOffset = newValue.selection.extentOffset.clamp(
      0,
      collapsed.length,
    );
    return TextEditingValue(
      text: collapsed,
      selection: TextSelection.collapsed(offset: clampedOffset),
    );
  }
}
