## 0.1.0
- **Production Grade Architecture & Stability Refactor**
- **Bug Fixes:**
  - Fixed deprecated `getRawLog` usage by moving to a non-blocking stream-based approach (`getRawLogStream`).
  - Fixed git commit tracking collisions by relying on true Git SHA (`%H`) instead of the unstable `authorEmail` + `date` composite key.
  - Eliminated silent swallowing of git exit codes during parsing.
  - Resolved crash-inducing unhandled `StateError` instances in the `exporter.dart` module on filtered files.
- **Features:**
  - Replaced the brittle home-brewed `.rea.yaml` parser with the official `yaml` package.
  - Added JSON payload enhancements providing exact tool versions, critical-count, and high-risk-counts.
  - Interactive mode now displays the short commit SHA.
- **Code Quality & Testing:**
  - Full domain model extraction ensuring clear separation of concerns (SOC).
  - Vastly reduced code duplication by employing a standard `CliUtils` mixin.
  - Replaced placeholder unit test with a comprehensive test suite (35+ unit tests across all libraries) utilizing `mocktail`.
  - Stricter CI pipeline integration including `dart format`, `dart analyze`, `dart test`, and automated native cross-compilation for releases.
- **Docker:**
  - Pinned a lightweight `alpine:3.19` base image in the `Dockerfile`.
  - Added build-time smoke testing.

## 0.0.4
- Added Phase 3: Diff Analysis
    - Feature comparison with target branch
    - by default compares with staging branch
    - rea diff == default cmd{diff with branch name 'staging'}
    - rea diff <branch_name> == cmd{diff with branch name <branch_name>}

## 0.0.3
- Added Phase 2: Metrics Calculation
    - by default analyzes last 50 commits
    - shows top 10 most changed files default
    - shows total files changed
    - shows entropy calculation
    - use dart run bin/main.dart -h to know about the cmds if running locally
    - use rea -h to know about the cmds if installed globally

## 0.0.2
- Added Phase 1: Core Analysis
    - by default analyzes last 50 commits
    - shows top 5 most changed files
    - shows total files changed
    - shows entropy
    - can pass number of last commits to analyze using --last option
