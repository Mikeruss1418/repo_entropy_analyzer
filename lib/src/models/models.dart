/// Domain models for the Repo Entropy Analyzer.
library;

// ---------------------------------------------------------------------------
// Git primitives
// ---------------------------------------------------------------------------

/// Represents a single git commit as it relates to a file.
class CommitInfo {
  /// The SHA-1 hash of the commit (e.g. `a1b2c3d`).
  final String hash;

  /// The author's email address.
  final String authorEmail;

  /// The commit timestamp.
  final DateTime date;

  const CommitInfo({
    required this.hash,
    required this.authorEmail,
    required this.date,
  });
}

// ---------------------------------------------------------------------------
// Analysis results
// ---------------------------------------------------------------------------

/// Aggregated history of changes for a single file.
class FileHistory {
  /// Path relative to the repository root (as returned by `git log`).
  final String path;

  /// All commits that touched this file, newest-first.
  final List<CommitInfo> commits;

  const FileHistory(this.path, this.commits);

  /// Number of times this file has been changed.
  int get changeCount => commits.length;
}

/// Risk assessment for a single file.
class RiskReport {
  final String filePath;

  /// Composite entropy score in the range 0–100.
  final int score;

  /// Human-readable risk level: `LOW`, `MEDIUM`, `HIGH`, or `CRITICAL`.
  final String riskLevel;

  const RiskReport(this.filePath, this.score, this.riskLevel);
}

// ---------------------------------------------------------------------------
// Insights models
// ---------------------------------------------------------------------------

/// A pair of files that change together unusually often.
class CoChangePattern {
  final String file1;
  final String file2;

  /// Jaccard similarity of the two files' commit sets (0.0–1.0).
  final double coChangeRate;

  /// Raw number of commits where both files changed.
  final int coChangeCount;

  const CoChangePattern(
    this.file1,
    this.file2,
    this.coChangeRate,
    this.coChangeCount,
  );
}

/// A file with high churn that is exclusively owned by one author —
/// a "bus-factor-1" situation.
class KnowledgeSilo {
  final String filePath;
  final String soleAuthor;
  final int changeCount;

  const KnowledgeSilo(this.filePath, this.soleAuthor, this.changeCount);
}
