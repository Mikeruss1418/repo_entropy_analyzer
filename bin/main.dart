import 'package:repo_analyzer/src/commands/command_runner.dart';

/// Entry point for the `rea` executable.
///
/// Exit codes are propagated to the shell via [runReaAndExit], which calls
/// `dart:io exit()` — this is intentional for a CLI tool.
Future<void> main(List<String> arguments) async {
  await runReaAndExit(arguments);
}
