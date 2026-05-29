import 'models/models.dart';

/// Detects higher-level patterns such as co-change coupling and knowledge silos.
class InsightsEngine {
  // -------------------------------------------------------------------------
  // Co-change analysis
  // -------------------------------------------------------------------------

  /// Returns pairs of files that frequently change in the same commit,
  /// sorted by co-change rate descending.
  ///
  /// Only pairs with a Jaccard similarity > 70 % **and** at least 3 joint
  /// changes are returned to avoid noise from one-off refactors.
  List<CoChangePattern> analyzeCoChange(List<FileHistory> histories) {
    // Build a map from commit-hash → set of files changed in that commit.
    // Using the real git hash avoids the author+date collision bug.
    final commitFiles = <String, Set<String>>{};
    for (final history in histories) {
      for (final commit in history.commits) {
        commitFiles.putIfAbsent(commit.hash, () => {}).add(history.path);
      }
    }

    // Count how many commits each (file1, file2) pair shares.
    final pairCounts = <String, Map<String, int>>{};
    for (final files in commitFiles.values) {
      if (files.length < 2) continue;
      final sorted = files.toList()..sort();
      for (var i = 0; i < sorted.length; i++) {
        for (var j = i + 1; j < sorted.length; j++) {
          final f1 = sorted[i];
          final f2 = sorted[j];
          pairCounts.putIfAbsent(f1, () => {})[f2] =
              (pairCounts[f1]![f2] ?? 0) + 1;
        }
      }
    }

    // Build a change-count lookup for Jaccard calculation.
    final changeCounts = {for (final h in histories) h.path: h.changeCount};

    final patterns = <CoChangePattern>[];
    for (final f1 in pairCounts.keys) {
      for (final MapEntry(:key, :value) in pairCounts[f1]!.entries) {
        final f2 = key;
        final coCount = value;
        final total1 = changeCounts[f1] ?? 0;
        final total2 = changeCounts[f2] ?? 0;
        final union = total1 + total2 - coCount;
        if (union <= 0) continue;

        final rate = coCount / union;
        if (rate > 0.7 && coCount >= 3) {
          patterns.add(CoChangePattern(f1, f2, rate, coCount));
        }
      }
    }

    patterns.sort((a, b) => b.coChangeRate.compareTo(a.coChangeRate));
    return patterns;
  }

  // -------------------------------------------------------------------------
  // Knowledge silo detection
  // -------------------------------------------------------------------------

  /// Returns files with > 10 changes that have been touched by exactly one
  /// author — high bus-factor risk.
  List<KnowledgeSilo> findKnowledgeSilos(List<FileHistory> histories) {
    final silos = <KnowledgeSilo>[];

    for (final history in histories) {
      final authors = history.commits.map((c) => c.authorEmail).toSet();
      if (history.changeCount > 10 && authors.length == 1) {
        silos.add(KnowledgeSilo(history.path, authors.first, history.changeCount));
      }
    }

    silos.sort((a, b) => b.changeCount.compareTo(a.changeCount));
    return silos;
  }
}
