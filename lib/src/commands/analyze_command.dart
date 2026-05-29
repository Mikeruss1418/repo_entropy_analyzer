import 'package:args/command_runner.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:repo_analyzer/rea.dart';

class AnalyzeCommand extends Command<int> with CliUtils {
  final Logger logger;

  AnalyzeCommand(this.logger) {
    argParser
      ..addOption(
        'last',
        abbr: 'l',
        defaultsTo: '50',
        help: 'Number of last commits to analyze.',
      )
      ..addOption(
        'top',
        abbr: 't',
        defaultsTo: '10',
        help: 'Number of results to show.',
      )
      ..addFlag(
        'weighted',
        negatable: false,
        help: 'Show a per-component score breakdown.',
      )
      ..addFlag('authors', negatable: false, help: 'Show unique author count.')
      ..addFlag(
        'no-filter',
        negatable: false,
        help: 'Include generated/ignored files in the results.',
      )
      ..addFlag('heatmap', negatable: false, help: 'Show ASCII heatmap bars.')
      ..addFlag(
        'trend',
        negatable: false,
        help: 'Show stability trend vs the previous period.',
      )
      ..addFlag(
        'verbose',
        negatable: false,
        help: 'Analyze ALL commits and show ALL files.',
      )
      ..addFlag(
        'insights',
        negatable: false,
        help: 'Show co-change patterns and knowledge silos.',
      )
      ..addOption(
        'export',
        allowed: ['html', 'json', 'both'],
        allowedHelp: {
          'html': 'Generate an HTML report.',
          'json': 'Generate a JSON data file.',
          'both': 'Generate both.',
        },
        help: 'Export report format.',
      )
      ..addOption(
        'output',
        abbr: 'o',
        defaultsTo: 'rea_report',
        help: 'Output file path (without extension).',
      )
      ..addFlag(
        'interactive',
        abbr: 'i',
        negatable: false,
        help: 'Inspect individual file histories interactively.',
      );
  }

  @override
  String get name => 'analyze';

  @override
  String get description => 'Analyze repository entropy and churn.';

  @override
  Future<int> run() async {
    // ---- 1. Parse args -------------------------------------------------------
    final bool verbose = argResults!['verbose'] as bool;
    final int lastCommits =
        verbose ? 999999 : (int.tryParse(argResults!['last'] as String) ?? 50);
    final int topCount =
        verbose ? 999999 : (int.tryParse(argResults!['top'] as String) ?? 10);

    final bool showWeighted = argResults!['weighted'] as bool;
    final bool showAuthors = argResults!['authors'] as bool;
    final bool noFilter = argResults!['no-filter'] as bool;
    final bool showHeatmap = argResults!['heatmap'] as bool;
    final bool showTrend = argResults!['trend'] as bool;
    final bool showInsights = argResults!['insights'] as bool;
    final String? exportFormat = argResults!['export'] as String?;
    final String outputPath = argResults!['output'] as String;

    // ---- 2. Resolve path -----------------------------------------------------
    final path =
        argResults!.rest.isNotEmpty ? argResults!.rest.first : '.';

    final gitService = GitService();

    // ---- 3. Validate ---------------------------------------------------------
    final gitCheckProgress = logger.progress('Checking git installation');
    if (!await gitService.checkGitInstalled()) {
      gitCheckProgress.fail('Git is not installed or not in the system PATH.');
      return ExitCode.unavailable.code;
    }

    final gitRoot = await gitService.findGitRoot(path);
    if (gitRoot == null) {
      gitCheckProgress.fail("'$path' is not inside a git repository.");
      return ExitCode.usage.code;
    }
    gitCheckProgress.complete('Git check passed');

    // ---- 4. Load config ------------------------------------------------------
    final configProgress = logger.progress('Loading configuration');
    final config = await ConfigLoader.loadConfig(gitRoot);
    final gitIgnorePatterns = await FilterService.loadGitIgnore(gitRoot);
    configProgress.complete();

    // ---- 5. Analyze ----------------------------------------------------------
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
      final analyzeProgress = logger.progress(
        'Analyzing last $lastCommits commits in $gitRoot',
      );

      // Use the streaming path (non-deprecated).
      final logStream = gitService.getRawLogStream(gitRoot, lastCommits);
      final fileHistories = await analyzer.analyzeStream(logStream);
      final riskReports = metricsEngine.calculateRisk(fileHistories);
      analyzeProgress.complete('Analyzed ${fileHistories.length} files.');

      // ---- 6. Optional: stability trend ------------------------------------
      if (showTrend && lastCommits >= 50) {
        try {
          final prevStream =
              gitService.getRawLogStream(gitRoot, lastCommits * 2);
          final prevHistories = await analyzer.analyzeStream(prevStream);
          final prevReports = metricsEngine.calculateRisk(prevHistories);

          final recentScores = {
            for (final r in riskReports) r.filePath: r.score,
          };
          final prevScores = {
            for (final r in prevReports) r.filePath: r.score,
          };

          final trend =
              Visualizer.calculateStabilityTrend(recentScores, prevScores);
          logger.info('Stability Trend: $trend');
        } catch (e) {
          logger.detail('Could not calculate trend: $e');
        }
      }

      // ---- 7. Directory risk summary ---------------------------------------
      final dirRisks = metricsEngine.calculateDirectoryRisk(riskReports);
      if (dirRisks.isNotEmpty) {
        logger.info('');
        logger.info(styleBold.wrap('📂 Directory Risk Summary:')!);
        logger.info('─' * 52);
        for (final entry in dirRisks.entries) {
          logger.info(
            '  • ${padRight(entry.key, 35)} ${colorizeScore(entry.value)}',
          );
        }
      }

      // ---- 8. File table ---------------------------------------------------
      logger.info('');
      logger.info(styleBold.wrap('🔥 Top $topCount High-Risk Files:')!);
      logger.info('─' * 52);

      // Build header
      var header =
          '${padRight('File', 40)}${padRight('Score', 10)}${padRight('Risk', 10)}${padRight('Changes', 10)}';
      if (showHeatmap) header += padRight('Heatmap', 35);
      if (showAuthors) header += padRight('Authors', 10);
      if (showWeighted) header += padRight('Breakdown', 35);
      logger.info(header);
      logger.info('─' * 52);

      // Build history lookup once — O(n) not O(n²)
      final historyByPath = {for (final h in fileHistories) h.path: h};

      for (final report in riskReports.take(topCount)) {
        final history = historyByPath[report.filePath];
        if (history == null) continue;
        logger.info(
          _formatReportLine(report, history, showHeatmap, showAuthors, showWeighted),
        );
      }

      // ---- 9. Insights -----------------------------------------------------
      if (showInsights) {
        _showInsights(fileHistories);
      }

      // ---- 10. Export ------------------------------------------------------
      if (exportFormat != null) {
        final exportProgress = logger.progress('Generating export(s)…');
        try {
          if (exportFormat == 'html' || exportFormat == 'both') {
            await Exporter.generateHtml(
              riskReports,
              fileHistories,
              '$outputPath.html',
            );
          }
          if (exportFormat == 'json' || exportFormat == 'both') {
            await Exporter.generateJson(
              riskReports,
              fileHistories,
              '$outputPath.json',
            );
          }
          exportProgress.complete('Exported → $outputPath.*');
        } catch (e) {
          exportProgress.fail('Export failed: $e');
        }
      }

      // ---- 11. Interactive mode -------------------------------------------
      if (argResults!['interactive'] == true) {
        logger.info('');
        _runInteractiveMode(riskReports, fileHistories);
      }

      return ExitCode.success.code;
    } catch (e, st) {
      logger.err('Analysis failed: $e');
      logger.detail(st.toString());
      return ExitCode.software.code;
    }
  }

  // -------------------------------------------------------------------------
  // Interactive mode
  // -------------------------------------------------------------------------

  void _runInteractiveMode(
    List<RiskReport> reports,
    List<FileHistory> histories,
  ) {
    if (reports.isEmpty) return;

    final historyByPath = {for (final h in histories) h.path: h};
    final choices = [
      ...reports.take(20).map((r) => r.filePath),
      '── Exit ──',
    ];

    while (true) {
      final choice = logger.chooseOne(
        'Select a file to inspect:',
        choices: choices,
      );
      if (choice == '── Exit ──') break;

      final history = historyByPath[choice];
      if (history == null) continue;

      logger.info('');
      logger.info(styleBold.wrap('📄 $choice')!);
      logger.info('Changes : ${history.changeCount}');

      final authors = history.commits.map((c) => c.authorEmail).toSet();
      logger.info('Authors : ${authors.join(', ')}');

      logger.info('Recent commits:');
      for (final commit in history.commits.take(5)) {
        logger.info(
          '  ${commit.date.toString().substring(0, 10)}  ${commit.authorEmail}  [${commit.hash.substring(0, 7)}]',
        );
      }
      logger.info('');
    }
  }

  // -------------------------------------------------------------------------
  // Formatting helpers
  // -------------------------------------------------------------------------

  String _formatReportLine(
    RiskReport report,
    FileHistory history,
    bool showHeatmap,
    bool showAuthors,
    bool showWeighted,
  ) {
    final scoreStr = colorizeScore(report.score);
    final riskStr = colorizeRisk(report.riskLevel);

    // Adjust widths to account for invisible ANSI characters.
    var line = padRight(truncate(report.filePath, 38), 40) +
        padRight(scoreStr, 10 + (scoreStr.length - report.score.toString().length)) +
        padRight(riskStr, 10 + (riskStr.length - report.riskLevel.length)) +
        padRight(history.changeCount.toString(), 10);

    if (showHeatmap) {
      line += padRight(Visualizer.generateHeatBar(report.score), 45);
    }
    if (showAuthors) {
      final count =
          history.commits.map((c) => c.authorEmail).toSet().length.toString();
      line += padRight(count, 10);
    }
    if (showWeighted) {
      line += Visualizer.calculateWeightedComponents(report, history);
    }
    return line;
  }

  void _showInsights(List<FileHistory> fileHistories) {
    logger.info('');
    logger.info('═' * 51);
    logger.info('📊 DEEP INSIGHTS');
    logger.info('═' * 51);

    final insightsEngine = InsightsEngine();

    final coChangePatterns = insightsEngine.analyzeCoChange(fileHistories);
    if (coChangePatterns.isNotEmpty) {
      logger.info('');
      logger.info('🔗 Co-Change Patterns (files that change together):');
      for (final p in coChangePatterns.take(10)) {
        final pct = (p.coChangeRate * 100).toStringAsFixed(0);
        logger.info('  • ${truncate(p.file1, 35)}');
        logger.info('    ↔ ${truncate(p.file2, 35)}');
        logger.info('    Co-changed $pct% of the time (${p.coChangeCount}×)\n');
      }
    }

    final silos = insightsEngine.findKnowledgeSilos(fileHistories);
    if (silos.isNotEmpty) {
      logger.info('');
      logger.info('⚠️  Knowledge Silos (bus-factor risk):');
      for (final s in silos.take(10)) {
        logger.info('  • ${truncate(s.filePath, 40)}');
        logger.info(
          '    ${s.changeCount} changes by ONLY: ${s.soleAuthor}',
        );
        logger.info('    ⚠️  If this person leaves, knowledge is lost!\n');
      }
    }
    logger.info('═' * 51);
  }
}
