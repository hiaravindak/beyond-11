import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_constants.dart';
import '../../matches/domain/cricket_match.dart';
import '../domain/delivery_event.dart';
import '../domain/innings_state.dart';

class ScorecardExportException implements Exception {
  const ScorecardExportException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ScorecardPartnership {
  const ScorecardPartnership({
    required this.batters,
    required this.runs,
    required this.balls,
  });

  final String batters;
  final int runs;
  final int balls;
}

/// Generates and exports A4-formatted BEYOND 11 cricket match scorecard PDFs.
abstract final class ScorecardPdfService {
  static final _navy = PdfColor.fromInt(0xFF101D32);
  static final _gold = PdfColor.fromInt(0xFFC6A15B);
  static final _ivory = PdfColor.fromInt(0xFFF4F1E8);
  static final _slate = PdfColor.fromInt(0xFF26364B);
  static final _muted = PdfColor.fromInt(0xFF5A6577);
  static final _border = PdfColor.fromInt(0xFFD8D4C8);

  static String buildFilename(CricketMatch match) {
    final safeOpponent = match.opponent
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final datePart = DateFormat('yyyy-MM-dd').format(match.matchDate);
    return 'BEYOND_11_vs_${safeOpponent.isEmpty ? 'Match' : safeOpponent}_$datePart.pdf';
  }

  static List<ScorecardPartnership> computePartnerships(
    List<DeliveryEvent> events,
  ) {
    final sorted = [...events]
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));
    final result = <ScorecardPartnership>[];
    var runs = 0;
    var balls = 0;
    var pair = <String>{};

    for (final e in sorted) {
      pair.add(e.strikerName);
      pair.add(e.nonStrikerName);
      runs += e.totalRunsOnBall;
      if (e.isLegalDelivery) balls += 1;
      if (e.isWicket) {
        result.add(
          ScorecardPartnership(
            batters: pair.join(' & '),
            runs: runs,
            balls: balls,
          ),
        );
        runs = 0;
        balls = 0;
        pair = <String>{};
      }
    }
    if (pair.isNotEmpty && (runs > 0 || balls > 0)) {
      result.add(
        ScorecardPartnership(
          batters: '${pair.join(' & ')}*',
          runs: runs,
          balls: balls,
        ),
      );
    }
    return result;
  }

  static Future<Uint8List> buildPdfBytes({
    required CricketMatch match,
    required InningsComputedState firstInnings,
    required List<DeliveryEvent> firstInningsEvents,
    InningsComputedState? secondInnings,
    List<DeliveryEvent> secondInningsEvents = const [],
  }) async {
    final doc = pw.Document(
      title: '${AppConstants.appName} vs ${match.opponent} Scorecard',
      author: AppConstants.appName,
    );

    final dateStr =
        DateFormat('EEE, dd MMM yyyy | hh:mm a').format(match.matchDate);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _border, width: 0.7)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                '${AppConstants.appName} Cricket Club - Official Match Scorecard',
                style: pw.TextStyle(fontSize: 8.5, color: _muted),
              ),
              pw.Text(
                'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  color: _slate,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        build: (ctx) => [
          // Header Banner
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: _navy,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _gold, width: 1.5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      AppConstants.appName,
                      style: pw.TextStyle(
                        color: _gold,
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1.4,
                      ),
                    ),
                    pw.Text(
                      '${match.status.label.toUpperCase()} | ${match.overs} OVERS',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  '${AppConstants.appName} vs ${match.opponent}',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  '${match.title} | $dateStr | ${match.venue}',
                  style: const pw.TextStyle(
                    color: PdfColors.grey300,
                    fontSize: 9.5,
                  ),
                ),
                if (match.tossWinner != null &&
                    match.tossWinner!.isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Toss: ${match.tossWinner} (${match.tossDecision ?? 'elected'})',
                    style: pw.TextStyle(color: _gold, fontSize: 9.5),
                  ),
                ],
                if (match.resultSummary != null &&
                    match.resultSummary!.isNotEmpty) ...[
                  pw.SizedBox(height: 8),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: pw.BoxDecoration(
                      color: _gold,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      match.resultSummary!,
                      style: pw.TextStyle(
                        color: _navy,
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
                if (match.playerOfTheMatchName != null &&
                    match.playerOfTheMatchName!.isNotEmpty) ...[
                  pw.SizedBox(height: 6),
                  pw.Text(
                    'Player of the Match: ${match.playerOfTheMatchName}',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          ..._buildInningsSection(
            innings: firstInnings,
            events: firstInningsEvents,
          ),

          if (secondInnings != null) ...[
            pw.SizedBox(height: 18),
            ..._buildInningsSection(
              innings: secondInnings,
              events: secondInningsEvents,
            ),
          ],
        ],
      ),
    );

    return doc.save();
  }

  static List<pw.Widget> _buildInningsSection({
    required InningsComputedState innings,
    required List<DeliveryEvent> events,
  }) {
    final partnerships = computePartnerships(events);
    return [
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: pw.BoxDecoration(
          color: _ivory,
          border: pw.Border(
            left: pw.BorderSide(color: _gold, width: 3),
          ),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'INNINGS ${innings.inningsNumber} - ${innings.battingTeamName.toUpperCase()}',
              style: pw.TextStyle(
                color: _navy,
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.Text(
              '${innings.totalRuns}/${innings.wickets} (${innings.oversString} / ${innings.maxOvers} Ov | CRR ${innings.currentRunRate.toStringAsFixed(2)})',
              style: pw.TextStyle(
                color: _navy,
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
      pw.SizedBox(height: 8),

      // Batting Table
      if (innings.batters.isEmpty)
        pw.Text(
          'No batting deliveries recorded.',
          style: pw.TextStyle(fontSize: 9.5, color: _muted),
        )
      else
        pw.Table(
          border: pw.TableBorder(
            horizontalInside: pw.BorderSide(color: _border, width: 0.5),
            bottom: pw.BorderSide(color: _border, width: 0.8),
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(3.2),
            1: pw.FlexColumnWidth(3.0),
            2: pw.FixedColumnWidth(28),
            3: pw.FixedColumnWidth(28),
            4: pw.FixedColumnWidth(24),
            5: pw.FixedColumnWidth(24),
            6: pw.FixedColumnWidth(36),
          },
          children: [
            pw.TableRow(
              decoration: pw.BoxDecoration(color: _slate),
              children: [
                _cellHeader('Batter', alignLeft: true),
                _cellHeader('Dismissal', alignLeft: true),
                _cellHeader('R'),
                _cellHeader('B'),
                _cellHeader('4s'),
                _cellHeader('6s'),
                _cellHeader('SR'),
              ],
            ),
            ...innings.batters.map(
              (b) => pw.TableRow(
                children: [
                  _cellBody(b.playerName, alignLeft: true, bold: true),
                  _cellBody(b.dismissalText, alignLeft: true, muted: true),
                  _cellBody('${b.runs}', bold: true),
                  _cellBody('${b.balls}'),
                  _cellBody('${b.fours}'),
                  _cellBody('${b.sixes}'),
                  _cellBody(b.strikeRate.toStringAsFixed(1)),
                ],
              ),
            ),
          ],
        ),
      pw.SizedBox(height: 6),
      pw.Text(
        'Extras: ${innings.extras.total} (W ${innings.extras.wides}, NB ${innings.extras.noBalls}, B ${innings.extras.byes}, LB ${innings.extras.legByes})',
        style: pw.TextStyle(fontSize: 9, color: _slate),
      ),

      // Fall of Wickets
      if (innings.fallOfWickets.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        pw.Text(
          'Fall of Wickets: ${innings.fallOfWickets.map((f) => '${f.wicketNumber}-${f.score} (${f.batterName}, ${f.overString})').join('  |  ')}',
          style: pw.TextStyle(fontSize: 8.5, color: _muted),
        ),
      ],

      // Bowling Table
      if (innings.bowlers.isNotEmpty) ...[
        pw.SizedBox(height: 10),
        pw.Table(
          border: pw.TableBorder(
            horizontalInside: pw.BorderSide(color: _border, width: 0.5),
            bottom: pw.BorderSide(color: _border, width: 0.8),
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(4.5),
            1: pw.FixedColumnWidth(36),
            2: pw.FixedColumnWidth(28),
            3: pw.FixedColumnWidth(32),
            4: pw.FixedColumnWidth(28),
            5: pw.FixedColumnWidth(40),
          },
          children: [
            pw.TableRow(
              decoration: pw.BoxDecoration(color: _slate),
              children: [
                _cellHeader('Bowler', alignLeft: true),
                _cellHeader('O'),
                _cellHeader('M'),
                _cellHeader('R'),
                _cellHeader('W'),
                _cellHeader('Econ'),
              ],
            ),
            ...innings.bowlers.map(
              (b) => pw.TableRow(
                children: [
                  _cellBody(b.playerName, alignLeft: true, bold: true),
                  _cellBody(b.oversString),
                  _cellBody('${b.maidens}'),
                  _cellBody('${b.runsConceded}'),
                  _cellBody('${b.wickets}', bold: true),
                  _cellBody(b.economyRate.toStringAsFixed(2)),
                ],
              ),
            ),
          ],
        ),
      ],

      // Partnerships
      if (partnerships.isNotEmpty) ...[
        pw.SizedBox(height: 8),
        pw.Text(
          'Partnerships: ${partnerships.map((p) => '${p.batters} ${p.runs}(${p.balls})').join('  |  ')}',
          style: pw.TextStyle(fontSize: 8.5, color: _slate),
        ),
      ],
    ];
  }

  static pw.Widget _cellHeader(String text, {bool alignLeft = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      child: pw.Text(
        text,
        textAlign: alignLeft ? pw.TextAlign.left : pw.TextAlign.right,
        style: pw.TextStyle(
          color: PdfColors.white,
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  static pw.Widget _cellBody(
    String text, {
    bool alignLeft = false,
    bool bold = false,
    bool muted = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      child: pw.Text(
        text,
        textAlign: alignLeft ? pw.TextAlign.left : pw.TextAlign.right,
        style: pw.TextStyle(
          color: muted ? _muted : _navy,
          fontSize: 8.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  /// Saves the scorecard PDF to device storage and triggers native share.
  static Future<File> exportAndShare({
    required CricketMatch match,
    required InningsComputedState firstInnings,
    required List<DeliveryEvent> firstInningsEvents,
    InningsComputedState? secondInnings,
    List<DeliveryEvent> secondInningsEvents = const [],
  }) async {
    try {
      final bytes = await buildPdfBytes(
        match: match,
        firstInnings: firstInnings,
        firstInningsEvents: firstInningsEvents,
        secondInnings: secondInnings,
        secondInningsEvents: secondInningsEvents,
      );

      final dir = await getApplicationDocumentsDirectory();
      final filename = buildFilename(match);
      final file = File('${dir.path}${Platform.pathSeparator}$filename');
      await file.writeAsBytes(bytes, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: '${AppConstants.appName} vs ${match.opponent} — Match Scorecard',
        ),
      );
      return file;
    } catch (e) {
      throw ScorecardExportException('Failed to export scorecard PDF: $e');
    }
  }
}
