import 'dart:io';
import 'dart:convert';
import 'models/models.dart';
import 'templates/html_template.dart';
import 'utils/version.dart';

/// Writes analysis results to disk as HTML or JSON.
class Exporter {
  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Generates an HTML risk report at [outputPath].
  static Future<void> generateHtml(
    List<RiskReport> reports,
    List<FileHistory> histories,
    String outputPath,
  ) async {
    final html = _buildHtmlReport(reports, histories);
    await File(outputPath).writeAsString(html);
  }

  /// Generates a machine-readable JSON report at [outputPath].
  static Future<void> generateJson(
    List<RiskReport> reports,
    List<FileHistory> histories,
    String outputPath,
  ) async {
    // Build a fast lookup so we don't do O(n²) linear scans.
    final historyByPath = {for (final h in histories) h.path: h};

    final files = reports.map((report) {
      final history = historyByPath[report.filePath];
      final uniqueAuthors =
          history?.commits.map((c) => c.authorEmail).toSet() ?? {};

      return {
        'file': report.filePath,
        'score': report.score,
        'risk_level': report.riskLevel,
        'change_count': history?.changeCount ?? 0,
        'unique_authors': uniqueAuthors.length,
        'authors': uniqueAuthors.toList(),
        'first_change': history?.commits.isNotEmpty == true
            ? history!.commits.last.date.toIso8601String()
            : null,
        'last_change': history?.commits.isNotEmpty == true
            ? history!.commits.first.date.toIso8601String()
            : null,
      };
    }).toList();

    final payload = {
      'generated_at': DateTime.now().toIso8601String(),
      'rea_version': kReaVersion,
      'total_files': reports.length,
      'critical_files': reports.where((r) => r.score >= 80).length,
      'high_risk_files':
          reports.where((r) => r.score >= 60 && r.score < 80).length,
      'files': files,
    };

    await File(outputPath)
        .writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
  }

  // -------------------------------------------------------------------------
  // Internal helpers
  // -------------------------------------------------------------------------

  static String _buildHtmlReport(
    List<RiskReport> reports,
    List<FileHistory> histories,
  ) {
    final historyByPath = {for (final h in histories) h.path: h};

    final rows = reports.map((report) {
      final history = historyByPath[report.filePath];
      final uniqueAuthors =
          history?.commits.map((c) => c.authorEmail).toSet().length ?? 0;
      final changeCount = history?.changeCount ?? 0;
      final riskClass = report.riskLevel.toLowerCase();

      return '''
        <tr class="risk-$riskClass">
          <td>${_escapeHtml(report.filePath)}</td>
          <td>${report.score}</td>
          <td><span class="risk-badge risk-$riskClass">${report.riskLevel}</span></td>
          <td>$changeCount</td>
          <td>$uniqueAuthors</td>
        </tr>''';
    }).join('\n');

    final generatedAt = DateTime.now().toString().split('.').first;
    final criticalCount = reports.where((r) => r.score >= 80).length;
    final highCount =
        reports.where((r) => r.score >= 60 && r.score < 80).length;

    return htmlReportTemplate
        .replaceAll('{{GENERATED_AT}}', generatedAt)
        .replaceAll('{{TOTAL_FILES}}', reports.length.toString())
        .replaceAll('{{CRITICAL_COUNT}}', criticalCount.toString())
        .replaceAll('{{HIGH_COUNT}}', highCount.toString())
        .replaceAll('{{ROWS}}', rows)
        .replaceAll('{{VERSION}}', kReaVersion);
  }

  static String _escapeHtml(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}
