/// Public API for the Repo Entropy Analyzer library.
library repo_analyzer;

// Core services
export 'src/git_service.dart';
export 'src/analyzer.dart';
export 'src/filter_service.dart';
export 'src/config_loader.dart';
export 'src/metrics_engine.dart';
export 'src/insights_engine.dart';
export 'src/exporter.dart';
export 'src/visualizer.dart';

// Models (exportable for programmatic consumers)
export 'src/models/models.dart';

// Utils
export 'src/utils/version.dart';
export 'src/utils/cli_utils.dart';
