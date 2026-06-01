import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../constants/currency_catalog.dart';
import '../models/sip_result.dart';

class ResultExportService {
  static String _money(String currencyCode, double value) {
    final formatter = NumberFormat.currency(
      symbol: currencySymbol(currencyCode),
      decimalDigits: 0,
    );
    return formatter.format(value);
  }

  static String buildSummaryText(SipResult result) {
    final buffer = StringBuffer()
      ..writeln('SIP Global Calculator Result')
      ..writeln(
          'Generated at: ${DateFormat.yMMMd().add_jm().format(DateTime.now())}')
      ..writeln('')
      ..writeln('Currency: ${result.currencyCode}')
      ..writeln(
          'Monthly SIP amount: ${_money(result.currencyCode, result.monthlyInvestment)}')
      ..writeln('Duration: ${result.durationYears} years')
      ..writeln(
          'Expected annual return: ${result.expectedAnnualReturn.toStringAsFixed(2)}%')
      ..writeln(
          'Annual SIP step-up: ${result.stepUpAnnualPercent.toStringAsFixed(2)}%')
      ..writeln('')
      ..writeln(
          'Total invested: ${_money(result.currencyCode, result.totalInvested)}')
      ..writeln(
          'Estimated returns: ${_money(result.currencyCode, result.estimatedReturns)}')
      ..writeln(
          'Estimated maturity value: ${_money(result.currencyCode, result.futureValue)}');

    if (result.inflationEnabled && result.inflationAdjustedValue != null) {
      buffer
        ..writeln(
            'Inflation rate used: ${result.inflationRate?.toStringAsFixed(2) ?? '-'}%')
        ..writeln(
            'Inflation-adjusted value: ${_money(result.currencyCode, result.inflationAdjustedValue!)}');
    }

    buffer
      ..writeln('')
      ..writeln(
          'Disclaimer: This is only an educational calculator. Returns are market-linked and not guaranteed.');
    return buffer.toString();
  }

  static Future<Uint8List> buildPdfBytes(SipResult result) async {
    final pdf = pw.Document();
    final generatedAt = DateFormat.yMMMd().add_jm().format(DateTime.now());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text('SIP Global Calculator Result',
              style:
                  pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Text('Generated at: $generatedAt'),
          pw.SizedBox(height: 18),
          _sectionTitle('Inputs'),
          _row('Currency', result.currencyCode),
          _row('Monthly SIP amount',
              _money(result.currencyCode, result.monthlyInvestment)),
          _row('Duration', '${result.durationYears} years'),
          _row('Expected annual return',
              '${result.expectedAnnualReturn.toStringAsFixed(2)}%'),
          _row('Annual SIP step-up',
              '${result.stepUpAnnualPercent.toStringAsFixed(2)}%'),
          pw.SizedBox(height: 14),
          _sectionTitle('Result Summary'),
          _row('Total invested',
              _money(result.currencyCode, result.totalInvested)),
          _row('Estimated returns',
              _money(result.currencyCode, result.estimatedReturns)),
          _row('Estimated maturity value',
              _money(result.currencyCode, result.futureValue)),
          if (result.inflationEnabled &&
              result.inflationAdjustedValue != null) ...[
            _row('Inflation rate used',
                '${result.inflationRate?.toStringAsFixed(2) ?? '-'}%'),
            _row('Inflation-adjusted value',
                _money(result.currencyCode, result.inflationAdjustedValue!)),
          ],
          pw.SizedBox(height: 14),
          _sectionTitle('Year-wise projection'),
          pw.Table.fromTextArray(
            headers: [
              'Year',
              'Invested',
              'Maturity',
              if (result.inflationEnabled) 'Inflation adjusted'
            ],
            data: result.yearlyPoints.map((point) {
              return [
                point.year.toString(),
                _money(result.currencyCode, point.totalInvested),
                _money(result.currencyCode, point.futureValue),
                if (result.inflationEnabled)
                  point.inflationAdjustedValue == null
                      ? '-'
                      : _money(
                          result.currencyCode, point.inflationAdjustedValue!),
              ];
            }).toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignment: pw.Alignment.centerLeft,
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'Disclaimer: This is only an educational calculator. Returns are market-linked and not guaranteed. This is not investment advice.',
            style: const pw.TextStyle(fontSize: 10),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _sectionTitle(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Text(text,
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
      );

  static pw.Widget _row(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
                width: 170,
                child: pw.Text(label,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
            pw.Expanded(child: pw.Text(value)),
          ],
        ),
      );

  static Future<void> sharePdf(SipResult result) async {
    final bytes = await buildPdfBytes(result);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'sip_result_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  static Future<void> shareText(SipResult result) async {
    await Share.share(buildSummaryText(result),
        subject: 'SIP Calculator Result');
  }
}
