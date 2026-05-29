import 'package:args/command_runner.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:repo_analyzer/rea.dart';

class DiffCommand extends Command<int> with CliUtils {
  final Logger logger;

  DiffCommand(this.logger) {
    argParser
      ..addOption(
        'last',
        abbr: 'l',
        defaultsTo: '50',
        help: 'Number of commits to use as the risk-history baseline.',
      )
      ..addFlag(
        'no-filter',
        negatable: false,
        help: 'Include generated/ignored files in the results.',
      );
  }

  @override
  String get name => 'diff';

  @override
  String get description =>
      'Compare current work against a target branch to surface entropy risks.';

  @override
  Future<int> run() async {
    final targetBranch =
        argResults!.rest.isNotEmpty ? argResults!.rest.first : 'staging';
    final int lastCommits =
        int.tryParse(argResults!['last'] as String? ?? '50') ?? 50;
    final bool noFilter = argResults!['no-filter'] as bool;

    final gitService = GitService();

    // ---- 1. Validate -------------------------------------------------------
    if (!await gitService.checkGitInstalled()) {
      logger.err('Git is not installed or not in the system PATH.');
      return ExitCode.unavailable.code;
    }

    final gitRoot = await gitService.findGitRoot('.');
    if (gitRoot == null) {
      logger.err('Not a git repository.');
      return ExitCode.usage.code;
    }

    // ---- 2. Load config (same as analyze, so no surprise behaviour) --------
    final config = await ConfigLoader.loadConfig(gitRoot);
    final gitIgnorePatterns = await FilterService.loadGitIgnore(gitRoot);

    logger.info('Comparing current work against "$targetBranch"…');

    // ---- 3. Get changed files ----------------------------------------------
    List<String> changedFiles;
    try {
      changedFiles =
          await gitService.getChangedFiles(gitRoot, targetBranch);
      if (changedFiles.isEmpty) {
        logger.success('✓ No changes detected against $targetBranch.');
        return ExitCode.success.code;
      }
      logger.info('Detected ${changedFiles.length} modified file(s).');
    } catch (e) {
      logger.err('Could not compute diff against "$targetBranch": $e');
      logger.info(
        'Tip: make sure "$targetBranch" exists locally or as a remote ref.',
      );
      return ExitCode.software.code;
    }

    // ---- 4. Analyze risk ---------------------------------------------------
    final progress = logger.progress('Calculating entropy risks…');
    final filterService = FilterService(
      enableFiltering: !noFilter,
      customIgnorePatterns: [
        ...?config?.ignorePatterns,
        ...gitIgnorePatterns,
      ],
    );

    final analyzer = Analyzer(filterService: filterService);
    final metricsEngine = MetricsEngine();

    try {
      final logStream = gitService.getRawLogStream(gitRoot, lastCommits);
      final fileHistories = await analyzer.analyzeStream(logStream);
      final riskReports = metricsEngine.calculateRisk(fileHistories);
      progress.complete();

      // ---- 5. Filter to only the changed files ----------------------------
      final changedSet = changedFiles.toSet();
      final dangerousChanges =
          riskReports.where((r) => changedSet.contains(r.filePath)).toList();

      if (dangerousChanges.isEmpty) {
        logger.success(
          '✓ Safe! None of your changed files are in the high-entropy list.',
        );
        return ExitCode.success.code;
      }

      // ---- 6. Print warning table -----------------------------------------
      logger.warn('⚠️  SAFETY WARNING ⚠️');
      logger.warn(
        'You are modifying high-entropy files. Proceed with caution!\n',
      );

      final header =
          '${padRight('File', 40)}${padRight('Score', 10)}${padRight('Risk', 10)}${padRight('Changes', 10)}';
      logger.info(header);
      logger.info('─' * 70);

      final historyByPath = {for (final h in fileHistories) h.path: h};
      var criticalFound = false;

      for (final report in dangerousChanges) {
        final history = historyByPath[report.filePath];
        final changeCount = history?.changeCount ?? 0;
        final scoreStr = colorizeScore(report.score);
        final riskStr = colorizeRisk(report.riskLevel);

        final line =
            padRight(truncate(report.filePath, 38), 40) +
            padRight(scoreStr, 10 + (scoreStr.length - report.score.toString().length)) +
            padRight(riskStr, 10 + (riskStr.length - report.riskLevel.length)) +
            padRight(changeCount.toString(), 10);

        logger.info(line);
        if (report.score >= 80) criticalFound = true;
      }

      if (criticalFound) {
        logger.info('');
        logger.alert(
          '🛑 STOP! You are modifying CRITICAL hotspots (score ≥ 80).',
        );
        logger.info(
          'Double-check your logic and ensure tests cover these changes.',
        );
      }

      return ExitCode.success.code;
    } catch (e, st) {
      progress.fail();
      logger.err('Risk analysis failed: $e');
      logger.detail(st.toString());
      return ExitCode.software.code;
    }
  }
}
