import 'models/models.dart';

/// Visual helpers for terminal output: heatbars, stability trends, and
/// weighted component breakdown.
class Visualizer {
  // -------------------------------------------------------------------------
  // ASCII heatbar
  // -------------------------------------------------------------------------

  /// Generates an ASCII progress-bar representation of [score] (0–100).
  ///
  /// Example output: `[##########----------] 50%`
  static String generateHeatBar(int score, {int width = 20}) {
    final filled = (score / 100 * width).round().clamp(0, width);
    final empty = width - filled;
    return '[${'#' * filled}${'-' * empty}] $score%';
  }

  // -------------------------------------------------------------------------
  // Stability trend
  // -------------------------------------------------------------------------

  /// Compares [recentScores] (e.g. last N commits) with [previousScores]
  /// (e.g. last 2N commits) and returns a human-readable trend label.
  static String calculateStabilityTrend(
    Map<String, int> recentScores,
    Map<String, int> previousScores,
  ) {
    if (recentScores.isEmpty || previousScores.isEmpty) return '→ Stable';

    final recentAvg =
        recentScores.values.reduce((a, b) => a + b) / recentScores.length;
    final prevAvg =
        previousScores.values.reduce((a, b) => a + b) / previousScores.length;
    final diff = recentAvg - prevAvg;

    if (diff > 5) return 'Volatile ↑ (getting worse)';
    if (diff < -5) return 'Improving ↓ (getting better)';
    return '→ Stable';
  }

  // -------------------------------------------------------------------------
  // Weighted component breakdown
  // -------------------------------------------------------------------------

  /// Returns a human-readable breakdown of the three score components for
  /// side-by-side display in the `--weighted` column.
  ///
  /// The component values are kept consistent with [MetricsEngine]'s formula.
  static String calculateWeightedComponents(
    RiskReport report,
    FileHistory history,
  ) {
    final churn = (history.changeCount * 2).clamp(0, 50);

    final now = DateTime.now();
    var recency = 0.0;
    for (final commit in history.commits) {
      final age = now.difference(commit.date).inDays;
      if (age <= 7) {
        recency += 3.0;
      } else if (age <= 30) {
        recency += 1.0;
      } else {
        recency += 0.1;
      }
    }
    final recencyScore = recency.clamp(0, 30).round();

    final authors = history.commits.map((c) => c.authorEmail).toSet().length;
    final authorScore = authors > 3
        ? 20
        : authors > 1
            ? 5
            : 0;

    return 'Churn:${_pad(churn, 3)}  '
        'Recency:${_pad(recencyScore, 3)}  '
        'Authors:${_pad(authorScore, 3)}';
  }

  // -------------------------------------------------------------------------
  // Internal
  // -------------------------------------------------------------------------

  static String _pad(int value, int width) =>
      value.toString().padLeft(width, ' ');
}
