import 'package:mason_logger/mason_logger.dart';

/// Shared CLI formatting helpers used by multiple commands.
///
/// Import as a mixin: `class MyCommand extends Command<int> with CliUtils`.
mixin CliUtils {
  // ---------------------------------------------------------------------------
  // ANSI stripping
  // ---------------------------------------------------------------------------

  /// Strips ANSI color escape codes from [s] to get the printable length.
  int _visibleLength(String s) =>
      s.replaceAll(RegExp(r'\x1B\[[0-9;]*m'), '').length;

  // ---------------------------------------------------------------------------
  // Padding helpers  (ANSI-aware)
  // ---------------------------------------------------------------------------

  /// Right-pads [s] to [width] printable characters.
  /// Handles strings that already contain ANSI color codes.
  String padRight(String s, int width) {
    final padding = width - _visibleLength(s);
    return padding <= 0 ? s : '$s${' ' * padding}';
  }

  /// Left-pads [s] to [width] printable characters.
  String padLeft(String s, int width) {
    final padding = width - _visibleLength(s);
    return padding <= 0 ? s : '${' ' * padding}$s';
  }

  // ---------------------------------------------------------------------------
  // Truncation
  // ---------------------------------------------------------------------------

  /// Truncates [s] to at most [max] characters, adding a `…` prefix if cut.
  String truncate(String s, int max) {
    if (s.length <= max) return s;
    return '...${s.substring(s.length - (max - 3))}';
  }

  // ---------------------------------------------------------------------------
  // Colorization
  // ---------------------------------------------------------------------------

  /// Returns [score] wrapped in the appropriate ANSI color for its range:
  /// - ≥ 80 → red (critical)
  /// - ≥ 60 → yellow (high)
  /// - ≥ 40 → cyan (medium)
  /// - <  40 → green (low)
  String colorizeScore(int score) {
    final s = score.toString();
    if (score >= 80) return lightRed.wrap(s)!;
    if (score >= 60) return lightYellow.wrap(s)!;
    if (score >= 40) return lightCyan.wrap(s)!;
    return lightGreen.wrap(s)!;
  }

  /// Returns [risk] label wrapped in the appropriate ANSI color.
  String colorizeRisk(String risk) {
    switch (risk) {
      case 'CRITICAL':
        return lightRed.wrap(risk)!;
      case 'HIGH':
        return lightYellow.wrap(risk)!;
      case 'MEDIUM':
        return lightCyan.wrap(risk)!;
      case 'LOW':
        return lightGreen.wrap(risk)!;
      default:
        return risk;
    }
  }
}
