import 'models/models.dart';
import 'filter_service.dart';

/// Parses git log output into structured [FileHistory] objects.
class Analyzer {
  final FilterService? filterService;

  const Analyzer({this.filterService});

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Consumes a [Stream] of raw log lines (preferred path — memory-efficient).
  ///
  /// Expected line format produced by `GitService.getRawLogStream`:
  /// ```
  /// COMMIT_START|<sha1>|<author-email>|<iso-date>
  /// path/to/changed/file.dart
  /// another/file.ts
  /// ```
  Future<List<FileHistory>> analyzeStream(Stream<String> logStream) async {
    final fileCommits = <String, List<CommitInfo>>{};
    CommitInfo? currentCommit;

    await for (final line in logStream) {
      _processLine(line.trim(), fileCommits, (c) => currentCommit = c,
          () => currentCommit);
    }

    return _buildHistories(fileCommits);
  }

  // -------------------------------------------------------------------------
  // Internal parsing
  // -------------------------------------------------------------------------

  void _processLine(
    String line,
    Map<String, List<CommitInfo>> fileCommits,
    void Function(CommitInfo?) setCommit,
    CommitInfo? Function() getCommit,
  ) {
    if (line.isEmpty) return;

    if (line.startsWith('COMMIT_START|')) {
      // Format: COMMIT_START|<hash>|<email>|<iso-date>
      final parts = line.split('|');
      if (parts.length >= 4) {
        final hash = parts[1];
        final email = parts[2];
        // Parts 3+ may contain timezone info with a '+' / '-' that split on '|' won't break.
        final dateStr = parts.sublist(3).join('|');
        final date = DateTime.tryParse(dateStr) ?? DateTime.now();
        setCommit(CommitInfo(hash: hash, authorEmail: email, date: date));
      }
    } else {
      final commit = getCommit();
      if (commit == null) return;

      // Skip if the file should be filtered.
      if (filterService != null && filterService!.shouldIgnoreFile(line)) {
        return;
      }

      fileCommits.putIfAbsent(line, () => []).add(commit);
    }
  }

  List<FileHistory> _buildHistories(
    Map<String, List<CommitInfo>> fileCommits,
  ) =>
      fileCommits.entries.map((e) => FileHistory(e.key, e.value)).toList();
}
