import 'dart:io';
import 'dart:convert';
import 'package:path/path.dart' as p;

/// Performs all git operations required by the analyzer.
class GitService {
  // -------------------------------------------------------------------------
  // Git availability & repository detection
  // -------------------------------------------------------------------------

  /// Returns `true` if `git` is installed and reachable on `PATH`.
  Future<bool> checkGitInstalled() async {
    try {
      final result = await Process.run('git', ['--version']);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Walks up from [startPath] looking for a `.git` directory/file.
  /// Returns the absolute path to the repository root, or `null` if not found.
  Future<String?> findGitRoot(String startPath) async {
    final dir = Directory(startPath);
    if (!await dir.exists()) return null;

    var current = dir.absolute.path;
    while (true) {
      final gitPath = p.join(current, '.git');
      if (await Directory(gitPath).exists() || await File(gitPath).exists()) {
        return current;
      }
      final parent = Directory(current).parent;
      if (parent.path == current) return null; // reached filesystem root
      current = parent.path;
    }
  }

  /// Returns the name of the currently checked-out branch.
  Future<String> getCurrentBranch(String repoPath) async {
    final result = await _run(
      ['rev-parse', '--abbrev-ref', 'HEAD'],
      repoPath,
      'get current branch',
    );
    return result.trim();
  }

  // -------------------------------------------------------------------------
  // Diff
  // -------------------------------------------------------------------------

  /// Returns the list of files that differ between [target] and the current
  /// working tree (including staged and unstaged changes).
  Future<List<String>> getChangedFiles(String repoPath, String target) async {
    final output = await _run(
      ['diff', '--name-only', target],
      repoPath,
      'get changed files',
    );
    return output
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
  }

  // -------------------------------------------------------------------------
  // Log (streaming — preferred)
  // -------------------------------------------------------------------------

  /// Streams the git log as individual lines.
  ///
  /// The format is:
  /// ```
  /// COMMIT_START|<hash>|<author-email>|<iso-date>
  /// <file-path>
  /// <file-path>
  /// …
  /// ```
  ///
  /// Throws if the git process exits with a non-zero code.
  Stream<String> getRawLogStream(String repoPath, int limit) async* {
    final process = await Process.start(
      'git',
      [
        'log',
        '--no-merges',
        '--pretty=format:COMMIT_START|%H|%ae|%ad',
        '--date=iso',
        '--name-only',
        '-n',
        '$limit',
      ],
      workingDirectory: repoPath,
    );

    // Accumulate stderr in the background so we can surface it on failure.
    final stderrBuffer = StringBuffer();
    process.stderr
        .transform(systemEncoding.decoder)
        .listen(stderrBuffer.write);

    yield* process.stdout
        .transform(systemEncoding.decoder)
        .transform(const LineSplitter());

    final exitCode = await process.exitCode;
    if (exitCode != 0) {
      throw Exception(
        'git log failed (exit $exitCode): ${stderrBuffer.toString().trim()}',
      );
    }
  }

  // -------------------------------------------------------------------------
  // Private helpers
  // -------------------------------------------------------------------------

  /// Runs a git command and returns trimmed stdout, throwing on non-zero exit.
  Future<String> _run(
    List<String> args,
    String workingDirectory,
    String description,
  ) async {
    final result = await Process.run(
      'git',
      args,
      workingDirectory: workingDirectory,
    );
    if (result.exitCode != 0) {
      throw Exception(
        'Failed to $description: ${result.stderr.toString().trim()}',
      );
    }
    return result.stdout.toString();
  }
}
