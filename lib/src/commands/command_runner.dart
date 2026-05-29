import 'dart:io';
import 'package:args/command_runner.dart';
import 'package:mason_logger/mason_logger.dart';
import '../utils/version.dart';
import 'analyze_command.dart';
import 'diff_command.dart';

class ReaCommandRunner extends CommandRunner<int> {
  final Logger logger;

  ReaCommandRunner({Logger? logger})
      : logger = logger ?? Logger(),
        super('rea', 'Repo Entropy Analyzer — find hotspots in your codebase.') {
    addCommand(AnalyzeCommand(this.logger));
    addCommand(DiffCommand(this.logger));

    argParser
      ..addFlag(
        'version',
        abbr: 'v',
        negatable: false,
        help: 'Print the current version.',
      )
      ..addFlag(
        'verbose',
        negatable: false,
        help: 'Enable verbose/debug logging.',
      );
  }

  @override
  Future<int> run(Iterable<String> args) async {
    try {
      final topLevel = parse(args);

      if (topLevel['verbose'] == true) {
        logger.level = Level.verbose;
      }

      if (topLevel['version'] == true) {
        logger.info('Repo Entropy Analyzer $kReaVersion');
        return ExitCode.success.code;
      }

      // Default to 'analyze' when no sub-command is specified.
      if (topLevel.command == null) {
        final isHelpRequest =
            args.contains('--help') || args.contains('-h');
        if (isHelpRequest) {
          // Let CommandRunner handle it naturally.
          final helpResult = await super.run(args);
          return helpResult ?? ExitCode.success.code;
        }

        // If the first positional arg is not a known command, prepend 'analyze'.
        final commandNames = commands.keys.toSet();
        final firstArg = args.firstOrNull;
        if (firstArg == null || !commandNames.contains(firstArg)) {
          return await run(['analyze', ...args]);
        }
      }

      final result = await super.run(args);
      return result ?? ExitCode.success.code;
    } on UsageException catch (e) {
      logger.err(e.message);
      logger.info('');
      logger.info(e.usage);
      return ExitCode.usage.code;
    } catch (e, st) {
      logger.err(e.toString());
      logger.detail(st.toString());
      return ExitCode.software.code;
    }
  }
}

/// Convenience wrapper used by `bin/main.dart` to propagate the exit code.
Future<Never> runReaAndExit(List<String> arguments) async {
  final exitCode = await ReaCommandRunner().run(arguments);
  exit(exitCode);
}
