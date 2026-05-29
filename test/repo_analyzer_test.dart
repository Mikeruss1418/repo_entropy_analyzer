import 'package:test/test.dart';
import 'package:repo_analyzer/rea.dart';

void main() {
  // ==========================================================================
  // Analyzer
  // ==========================================================================
  group('Analyzer', () {
    const analyzer = Analyzer();

    Future<List<FileHistory>> parseLog(String log) {
      final lines = Stream.fromIterable(log.split('\n'));
      return analyzer.analyzeStream(lines);
    }

    test('parses a single commit with one file', () async {
      const log = 'COMMIT_START|abc123|alice@example.com|2024-01-15 10:00:00 +0000\n'
          'lib/main.dart';

      final histories = await parseLog(log);
      expect(histories, hasLength(1));
      expect(histories.first.path, 'lib/main.dart');
      expect(histories.first.changeCount, 1);
      expect(histories.first.commits.first.hash, 'abc123');
      expect(histories.first.commits.first.authorEmail, 'alice@example.com');
    });

    test('parses multiple commits for the same file', () async {
      const log = 'COMMIT_START|aaa|alice@example.com|2024-01-15 10:00:00 +0000\n'
          'lib/main.dart\n'
          'COMMIT_START|bbb|bob@example.com|2024-01-16 10:00:00 +0000\n'
          'lib/main.dart';

      final histories = await parseLog(log);
      final main = histories.firstWhere((h) => h.path == 'lib/main.dart');
      expect(main.changeCount, 2);
      expect(main.commits.map((c) => c.authorEmail).toSet(),
          {'alice@example.com', 'bob@example.com'});
    });

    test('groups different files separately', () async {
      const log = 'COMMIT_START|aaa|alice@example.com|2024-01-15 10:00:00 +0000\n'
          'lib/a.dart\n'
          'lib/b.dart';

      final histories = await parseLog(log);
      expect(histories, hasLength(2));
      expect({histories[0].path, histories[1].path}, {'lib/a.dart', 'lib/b.dart'});
    });

    test('ignores malformed COMMIT_START lines', () async {
      const log = 'COMMIT_START|only_two_parts\nlib/main.dart';
      final histories = await parseLog(log);
      // No commit was set, so the file line is skipped.
      expect(histories, isEmpty);
    });

    test('skips empty lines', () async {
      const log = 'COMMIT_START|abc|alice@example.com|2024-01-15 10:00:00 +0000\n'
          '\n'
          'lib/main.dart\n'
          '\n';
      final histories = await parseLog(log);
      expect(histories, hasLength(1));
    });

    test('filters files via FilterService', () async {
      final filteredAnalyzer = Analyzer(
        filterService: FilterService(
          customIgnorePatterns: ['**/*.g.dart'],
        ),
      );
      const log = 'COMMIT_START|abc|alice@example.com|2024-01-15 10:00:00 +0000\n'
          'lib/foo.g.dart\n'
          'lib/bar.dart';

      final histories = await filteredAnalyzer
          .analyzeStream(Stream.fromIterable(log.split('\n')));
      expect(histories.map((h) => h.path), ['lib/bar.dart']);
    });
  });

  // ==========================================================================
  // MetricsEngine
  // ==========================================================================
  group('MetricsEngine', () {
    final engine = MetricsEngine();

    CommitInfo makeCommit({
      String hash = 'abc',
      String email = 'dev@example.com',
      int daysAgo = 0,
    }) =>
        CommitInfo(
          hash: hash,
          authorEmail: email,
          date: DateTime.now().subtract(Duration(days: daysAgo)),
        );

    test('returns 0 score for a file with no commits', () {
      final reports = engine.calculateRisk([const FileHistory('lib/a.dart', [])]);
      expect(reports.first.score, 0);
      expect(reports.first.riskLevel, 'LOW');
    });

    test('recent high-churn file scores CRITICAL', () {
      final commits = List.generate(
        30,
        (i) => makeCommit(hash: 'h$i', daysAgo: i),
      );
      final reports =
          engine.calculateRisk([FileHistory('lib/hot.dart', commits)]);
      expect(reports.first.score, greaterThanOrEqualTo(80));
      expect(reports.first.riskLevel, 'CRITICAL');
    });

    test('old low-churn file scores LOW', () {
      final commits = [makeCommit(hash: 'old', daysAgo: 365)];
      final reports =
          engine.calculateRisk([FileHistory('lib/stable.dart', commits)]);
      expect(reports.first.riskLevel, 'LOW');
    });

    test('results are sorted by score descending', () {
      final highChurn = List.generate(
        25,
        (i) => makeCommit(hash: 'h$i', daysAgo: i),
      );
      final lowChurn = [makeCommit(hash: 'x', daysAgo: 200)];
      final reports = engine.calculateRisk([
        FileHistory('lib/hot.dart', highChurn),
        FileHistory('lib/cold.dart', lowChurn),
      ]);
      expect(reports.first.filePath, 'lib/hot.dart');
    });

    test('more than 3 authors adds author-diversity penalty', () {
      final singleAuthorCommits =
          List.generate(5, (i) => makeCommit(hash: 'h$i', email: 'a@x.com'));
      final multiAuthorCommits = [
        makeCommit(hash: 'm1', email: 'a@x.com'),
        makeCommit(hash: 'm2', email: 'b@x.com'),
        makeCommit(hash: 'm3', email: 'c@x.com'),
        makeCommit(hash: 'm4', email: 'd@x.com'),
      ];

      final reports = engine.calculateRisk([
        FileHistory('lib/single.dart', singleAuthorCommits),
        FileHistory('lib/multi.dart', multiAuthorCommits),
      ]);

      final single =
          reports.firstWhere((r) => r.filePath == 'lib/single.dart');
      final multi =
          reports.firstWhere((r) => r.filePath == 'lib/multi.dart');

      // multi has 4 authors → +20 author penalty
      expect(multi.score, greaterThan(single.score));
    });

    test('score is clamped to 0–100', () {
      final massive = List.generate(
        200,
        (i) => makeCommit(hash: 'h$i', daysAgo: 0),
      );
      final reports =
          engine.calculateRisk([FileHistory('lib/massive.dart', massive)]);
      expect(reports.first.score, lessThanOrEqualTo(100));
      expect(reports.first.score, greaterThanOrEqualTo(0));
    });
  });

  // ==========================================================================
  // FilterService
  // ==========================================================================
  group('FilterService', () {
    final filter = FilterService();

    test('filters .g.dart files', () {
      expect(filter.shouldIgnoreFile('lib/foo.g.dart'), isTrue);
    });

    test('filters .freezed.dart files', () {
      expect(filter.shouldIgnoreFile('lib/models.freezed.dart'), isTrue);
    });

    test('filters .lock files by extension weight', () {
      expect(filter.shouldIgnoreFile('pubspec.lock'), isTrue);
    });

    test('does not filter normal .dart files', () {
      expect(filter.shouldIgnoreFile('lib/main.dart'), isFalse);
    });

    test('does not filter when enableFiltering is false', () {
      final noFilter = FilterService(enableFiltering: false);
      expect(noFilter.shouldIgnoreFile('lib/foo.g.dart'), isFalse);
    });

    test('respects custom ignore patterns', () {
      final custom =
          FilterService(customIgnorePatterns: ['**/generated/**']);
      expect(
          custom.shouldIgnoreFile('lib/generated/router.dart'), isTrue);
    });

    test('correct weight for known extensions', () {
      expect(filter.getFileWeight('lib/a.dart'), 1.0);
      expect(filter.getFileWeight('pubspec.yaml'), 0.5);
      expect(filter.getFileWeight('README.md'), 0.1);
    });

    test('returns default weight for unknown extensions', () {
      expect(filter.getFileWeight('module.kt'), 0.3);
    });
  });

  // ==========================================================================
  // InsightsEngine
  // ==========================================================================
  group('InsightsEngine', () {
    final engine = InsightsEngine();

    CommitInfo commit(String hash, String email) => CommitInfo(
          hash: hash,
          authorEmail: email,
          date: DateTime(2024, 1, 1),
        );

    test('detects co-change pattern between two files', () {
      // Both files appear in commits h1–h5 together.
      final sharedCommits =
          List.generate(5, (i) => commit('h$i', 'dev@x.com'));
      final histories = [
        FileHistory('lib/a.dart', sharedCommits),
        FileHistory('lib/b.dart', sharedCommits),
      ];

      final patterns = engine.analyzeCoChange(histories);
      expect(patterns, isNotEmpty);
      expect(patterns.first.coChangeCount, 5);
    });

    test('does not report pattern below minimum count', () {
      final sharedCommits =
          List.generate(2, (i) => commit('h$i', 'dev@x.com'));
      final histories = [
        FileHistory('lib/a.dart', sharedCommits),
        FileHistory('lib/b.dart', sharedCommits),
      ];

      final patterns = engine.analyzeCoChange(histories);
      expect(patterns, isEmpty); // < 3 joint commits
    });

    test('detects knowledge silo for high-churn single-author file', () {
      final commits = List.generate(
        15,
        (i) => commit('h$i', 'expert@x.com'),
      );
      final histories = [FileHistory('lib/critical.dart', commits)];
      final silos = engine.findKnowledgeSilos(histories);

      expect(silos, hasLength(1));
      expect(silos.first.soleAuthor, 'expert@x.com');
    });

    test('does not flag low-churn file as silo', () {
      final commits =
          List.generate(5, (i) => commit('h$i', 'dev@x.com'));
      final silos =
          engine.findKnowledgeSilos([FileHistory('lib/small.dart', commits)]);
      expect(silos, isEmpty);
    });

    test('does not flag multi-author file as silo', () {
      final commits = [
        commit('h1', 'alice@x.com'),
        commit('h2', 'bob@x.com'),
        ...List.generate(10, (i) => commit('h${i + 3}', 'alice@x.com')),
      ];
      final silos =
          engine.findKnowledgeSilos([FileHistory('lib/shared.dart', commits)]);
      expect(silos, isEmpty);
    });
  });

  // ==========================================================================
  // ConfigLoader
  // ==========================================================================
  group('ReaConfig', () {
    test('fromMap with all fields', () {
      final config = ReaConfig.fromMap({
        'last_commits': 100,
        'enable_colors': false,
      });
      expect(config.lastCommits, 100);
      expect(config.enableColors, isFalse);
    });

    test('fromMap uses defaults for missing fields', () {
      final config = ReaConfig.fromMap({});
      expect(config.lastCommits, 50);
      expect(config.enableColors, isTrue);
      expect(config.ignorePatterns, isEmpty);
    });

    test('merge preserves base when other has defaults', () {
      const base = ReaConfig(lastCommits: 200);
      const other = ReaConfig(); // all defaults
      final merged = base.merge(other);
      expect(merged.lastCommits, 200);
    });
  });

  // ==========================================================================
  // Visualizer
  // ==========================================================================
  group('Visualizer', () {
    test('generateHeatBar length is consistent', () {
      final bar = Visualizer.generateHeatBar(50);
      // Format: [<20 chars>] 50% → check it contains expected parts
      expect(bar, contains('['));
      expect(bar, contains(']'));
      expect(bar, contains('50%'));
    });

    test('generateHeatBar at 0 is all dashes', () {
      final bar = Visualizer.generateHeatBar(0);
      expect(bar, contains('--------------------'));
    });

    test('generateHeatBar at 100 is all hashes', () {
      final bar = Visualizer.generateHeatBar(100);
      expect(bar, contains('####################'));
    });

    test('calculateStabilityTrend detects improvement', () {
      final trend = Visualizer.calculateStabilityTrend(
        {'a': 30},
        {'a': 80},
      );
      expect(trend, contains('Improving'));
    });

    test('calculateStabilityTrend detects worsening', () {
      final trend = Visualizer.calculateStabilityTrend(
        {'a': 90},
        {'a': 20},
      );
      expect(trend, contains('Volatile'));
    });

    test('calculateStabilityTrend returns stable for empty input', () {
      final trend = Visualizer.calculateStabilityTrend({}, {});
      expect(trend, contains('Stable'));
    });
  });
}
