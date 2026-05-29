import 'dart:io';
import 'package:glob/glob.dart';

/// Decides which files should be excluded from entropy analysis.
class FilterService {
  /// Built-in patterns for generated Flutter/Dart files.
  static const _builtinPatterns = [
    '**.g.dart',
    '**.freezed.dart',
    '**.mocks.dart',
    '**generated_plugin_registrant.dart',
    '**.gr.dart', // auto_route
    '**.config.dart', // injectable
  ];

  /// Weight assigned to each file extension.
  /// A weight of `0.0` means the file is always ignored.
  static const _extensionWeights = {
    '.dart': 1.0,
    '.yaml': 0.5,
    '.yml': 0.5,
    '.json': 0.5,
    '.md': 0.1,
    '.txt': 0.1,
    '.png': 0.05,
    '.jpg': 0.05,
    '.svg': 0.05,
    '.lock': 0.0,
  };

  final List<Glob> _ignoreGlobs;
  final bool enableFiltering;

  FilterService({
    List<String> customIgnorePatterns = const [],
    this.enableFiltering = true,
  }) : _ignoreGlobs = [
          if (true) ..._builtinPatterns.map(Glob.new),
          ...customIgnorePatterns.map(Glob.new),
        ];

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Returns `true` if [path] should be excluded from analysis.
  bool shouldIgnoreFile(String path) {
    if (!enableFiltering) return false;
    if (getFileWeight(path) == 0.0) return true;
    return _ignoreGlobs.any((g) => g.matches(path));
  }

  /// Returns the importance weight (0.0–1.0) of a file based on its extension.
  double getFileWeight(String path) {
    for (final entry in _extensionWeights.entries) {
      if (path.endsWith(entry.key)) return entry.value;
    }
    return 0.3; // default for unknown extensions (e.g. .ts, .kt, .swift)
  }

  /// Applies the file-extension weight to [baseScore].
  int applyWeight(int baseScore, String path) =>
      (baseScore * getFileWeight(path)).round();

  // -------------------------------------------------------------------------
  // .gitignore loading
  // -------------------------------------------------------------------------

  /// Reads `.gitignore` from [gitRoot] and returns its non-comment patterns.
  static Future<List<String>> loadGitIgnore(String gitRoot) async {
    final file = File('$gitRoot/.gitignore');
    if (!await file.exists()) return const [];

    try {
      final lines = await file.readAsLines();
      return lines
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('#'))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
