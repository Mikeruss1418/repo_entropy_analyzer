import 'dart:io';
import 'package:yaml/yaml.dart';

/// Configuration loaded from an optional `.rea.yaml` file in the repo root.
class ReaConfig {
  /// Default number of commits to analyze when `--last` is not provided.
  final int lastCommits;

  /// Additional glob patterns to exclude on top of the built-ins.
  final List<String> ignorePatterns;

  /// File extensions to include (empty = include everything not otherwise
  /// filtered).
  final List<String> extensions;

  /// Whether to emit ANSI color codes (default: `true`).
  final bool enableColors;

  const ReaConfig({
    this.lastCommits = 50,
    this.ignorePatterns = const [],
    this.extensions = const [],
    this.enableColors = true,
  });

  factory ReaConfig.fromMap(Map<dynamic, dynamic> map) {
    List<String> asList(dynamic v) =>
        (v is YamlList) ? v.map((e) => e.toString()).toList() : const [];

    return ReaConfig(
      lastCommits: (map['last_commits'] as int?) ?? 50,
      ignorePatterns: asList(map['ignore']),
      extensions: asList(map['extensions']),
      enableColors: (map['enable_colors'] as bool?) ?? true,
    );
  }

  /// Returns a copy of this config with fields overridden by [other] where
  /// [other] contains non-default values. Useful for merging CLI flags.
  ReaConfig merge(ReaConfig other) => ReaConfig(
        lastCommits: other.lastCommits != 50 ? other.lastCommits : lastCommits,
        ignorePatterns: [...ignorePatterns, ...other.ignorePatterns],
        extensions: other.extensions.isNotEmpty ? other.extensions : extensions,
        enableColors: other.enableColors,
      );
}

/// Loads and parses `.rea.yaml` configuration files.
class ConfigLoader {
  /// Attempts to load `.rea.yaml` from [repoPath].
  ///
  /// Returns `null` if the file does not exist.
  /// Logs a warning and returns `null` if the file is malformed.
  static Future<ReaConfig?> loadConfig(String repoPath) async {
    final file = File('$repoPath/.rea.yaml');
    if (!await file.exists()) return null;

    try {
      final content = await file.readAsString();
      final dynamic doc = loadYaml(content);

      if (doc == null) return const ReaConfig(); // empty file → defaults
      if (doc is! Map) {
        stderr.writeln(
          'Warning: .rea.yaml must be a YAML mapping — using defaults.',
        );
        return const ReaConfig();
      }

      return ReaConfig.fromMap(doc);
    } catch (e) {
      stderr.writeln('Warning: Failed to parse .rea.yaml: $e');
      return null;
    }
  }
}
