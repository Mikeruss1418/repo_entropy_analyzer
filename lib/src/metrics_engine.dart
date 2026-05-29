import 'models/models.dart';

/// Calculates entropy and risk scores for files in a repository.
class MetricsEngine {
  // -------------------------------------------------------------------------
  // Risk scoring
  // -------------------------------------------------------------------------

  /// Calculates a [RiskReport] for every [FileHistory] and returns the list
  /// sorted by score descending (highest risk first).
  List<RiskReport> calculateRisk(List<FileHistory> histories) {
    final reports = histories
        .map((h) => RiskReport(h.path, _entropyScore(h), _riskLevel(_entropyScore(h))))
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    return reports;
  }

  // -------------------------------------------------------------------------
  // Directory aggregation
  // -------------------------------------------------------------------------

  /// Aggregates average risk scores by logical directory.
  ///
  /// Rules:
  /// - Files directly under `lib/` are grouped as `lib/<next-segment>`.
  /// - All other files are grouped by their top-level directory.
  /// - Files with no directory component go into `(root)`.
  Map<String, int> calculateDirectoryRisk(List<RiskReport> reports) {
    final buckets = <String, List<int>>{};

    for (final report in reports) {
      final dir = _dirBucket(report.filePath);
      buckets.putIfAbsent(dir, () => []).add(report.score);
    }

    final averaged = buckets.map((dir, scores) {
      final avg = scores.reduce((a, b) => a + b) / scores.length;
      return MapEntry(dir, avg.round());
    });

    return Map.fromEntries(
      averaged.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
    );
  }

  // -------------------------------------------------------------------------
  // Internal calculations
  // -------------------------------------------------------------------------

  /// Composite entropy score (0–100) made up of three components:
  ///
  /// | Component        | Max pts | Rationale                              |
  /// |------------------|---------|----------------------------------------|
  /// | Raw churn        |      50 | Each change = 2 pts, capped at 50      |
  /// | Recency          |      30 | Recent changes decay slower            |
  /// | Author diversity |      20 | >3 authors signals a conflict zone     |
  int _entropyScore(FileHistory history) {
    if (history.commits.isEmpty) return 0;

    // 1. Raw churn (base score)
    final churnScore = (history.changeCount * 2).clamp(0, 50);

    // 2. Temporal decay (recency)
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
    final recencyScore = recency.clamp(0, 30);

    // 3. Author diversity (bus factor)
    final uniqueAuthors =
        history.commits.map((c) => c.authorEmail).toSet().length;
    final authorScore = uniqueAuthors > 3
        ? 20
        : uniqueAuthors > 1
            ? 5
            : 0;

    return (churnScore + recencyScore + authorScore).round().clamp(0, 100);
  }

  String _riskLevel(int score) {
    if (score >= 80) return 'CRITICAL';
    if (score >= 60) return 'HIGH';
    if (score >= 40) return 'MEDIUM';
    return 'LOW';
  }

  String _dirBucket(String filePath) {
    final parts = filePath.split('/');
    if (parts.length == 1) return '(root)';

    final top = parts.first;
    if (top == 'lib' && parts.length > 2) return 'lib/${parts[1]}';
    return top;
  }
}
