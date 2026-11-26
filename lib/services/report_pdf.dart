import 'dart:typed_data';
import 'report_service.dart';
import 'package:pdf/pdf.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

Future<Uint8List> buildDriverPdf(DriverReportData d) async {
  final f = DateFormat('yyyy-MM-dd');
  final doc = pw.Document();

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
        ),
      ),
      build: (ctx) => [
        pw.Text(
          'OdoLog Driver Report',
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          '${d.driverName}  |  ${f.format(d.from)} to ${f.format(d.to)}',
          style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 18),

        _heading('Summary'),
        _table(
          const ['Item', 'Amount'],
          [
            ['Total earnings', 'GHS ${d.totalEarnings.toStringAsFixed(2)}'],
            ['Total expenses', 'GHS ${d.totalExpenses.toStringAsFixed(2)}'],
            ['Net profit', 'GHS ${d.netProfit.toStringAsFixed(2)}'],
            [
              'Maintenance costs',
              'GHS ${d.totalMaintenance.toStringAsFixed(2)}',
            ],
            [
              'Net after maintenance',
              'GHS ${d.netAfterMaintenance.toStringAsFixed(2)}',
            ],
            ['Trips', '${d.trips.length}'],
            ['Distance', '${d.totalDistance.toStringAsFixed(1)} km'],
          ],
        ),

        _heading('Trips'),
        _table(
          const ['Date', 'From', 'To', 'Distance (km)', 'Earnings (GHS)'],
          [
            for (final t in d.trips)
              [
                '${t['date'] ?? ''}',
                '${t['startPoint'] ?? ''}',
                '${t['destination'] ?? ''}',
                '${t['distance'] ?? 0}',
                (t['earnings'] ?? 0).toDouble().toStringAsFixed(2),
              ],
          ],
        ),

        _heading('Expenses'),
        _table(
          const ['Date', 'Type', 'Amount (GHS)'],
          [
            for (final e in d.expenses)
              [
                '${e['date'] ?? ''}',
                '${e['type'] ?? ''}',
                (e['amount'] ?? 0).toDouble().toStringAsFixed(2),
              ],
          ],
        ),

        _heading('Maintenance'),
        _table(
          const ['Date', 'Service', 'Mileage (km)', 'Cost (GHS)'],
          [
            for (final m in d.maintenance)
              [
                '${m['serviceDate'] ?? ''}',
                '${m['serviceType'] ?? ''}',
                '${m['mileage'] ?? 0}',
                (m['cost'] ?? 0).toDouble().toStringAsFixed(2),
              ],
          ],
        ),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _heading(String text) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 20, bottom: 8),
  child: pw.Text(
    text,
    style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
  ),
);

pw.Widget _cell(String text, {bool bold = false}) => pw.Padding(
  padding: const pw.EdgeInsets.all(5),
  child: pw.Text(
    text,
    style: pw.TextStyle(
      fontSize: 9,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    ),
  ),
);

pw.Widget _table(
  List<String> headers,
  List<List<String>> rows, {
  Map<int, pw.TableColumnWidth>? widths,
}) {
  if (rows.isEmpty) {
    return pw.Text(
      'No records in this period.',
      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
    );
  }
  return pw.Table(
    defaultColumnWidth: const pw.FlexColumnWidth(1),
    columnWidths: widths,
    border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey300),
        children: [for (final h in headers) _cell(h, bold: true)],
      ),
      for (final r in rows)
        pw.TableRow(children: [for (final c in r) _cell(c)]),
    ],
  );
}

Future<Uint8List> buildOwnerPdf(OwnerReportData d) async {
  final f = DateFormat('yyyy-MM-dd');
  final doc = pw.Document();

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
        ),
      ),
      build: (ctx) => [
        pw.Text(
          'OdoLog Fleet Report',
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          '${d.ownerName}  |  ${f.format(d.from)} to ${f.format(d.to)}',
          style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 18),

        _heading('Fleet Summary'),
        _table(
          const ['Item', 'Amount'],
          [
            ['Drivers', '${d.drivers.length}'],
            ['Trips', '${d.totalTrips}'],
            ['Distance', '${d.totalDistance.toStringAsFixed(1)} km'],
            ['Total earnings', 'GHS ${d.fleetEarnings.toStringAsFixed(2)}'],
            ['Total expenses', 'GHS ${d.fleetExpenses.toStringAsFixed(2)}'],
            ['Net profit', 'GHS ${d.fleetNet.toStringAsFixed(2)}'],
            [
              'Maintenance costs',
              'GHS ${d.fleetMaintenance.toStringAsFixed(2)}',
            ],
            [
              'Net after maintenance',
              'GHS ${d.netAfterMaintenance.toStringAsFixed(2)}',
            ],
          ],
        ),

        _heading('Drivers'),
        _table(
          const [
            'Driver',
            'Current vehicle',
            'Trips',
            'Km',
            'Earnings (GHS)',
            'Expenses (GHS)',
            'Net (GHS)',
          ],
          [
            for (final dr in d.drivers)
              [
                dr.name,
                dr.currentVehicle,
                '${dr.trips}',
                dr.distance.toStringAsFixed(1),
                dr.earnings.toStringAsFixed(2),
                dr.expenses.toStringAsFixed(2),
                dr.net.toStringAsFixed(2),
              ],
          ],
          widths: {
            1: const pw.FlexColumnWidth(2.4),
            2: const pw.FlexColumnWidth(0.7),
            3: const pw.FlexColumnWidth(0.8),
          },
        ),

        _heading('Vehicle Assignment History'),
        _table(
          const ['Vehicle', 'Driver', 'From', 'To'],
          [
            for (final a in d.assignments) [a.vehicle, a.driver, a.from, a.to],
          ],
          widths: {0: const pw.FlexColumnWidth(2.6)},
        ),

        _heading('Earnings by Driver and Vehicle'),
        _table(
          const [
            'Driver',
            'Vehicle',
            'Trips',
            'Km',
            'Earnings (GHS)',
            'Expenses (GHS)',
            'Net (GHS)',
          ],
          [
            for (final p in d.pairings)
              [
                p.driver,
                p.vehicle,
                '${p.trips}',
                p.distance.toStringAsFixed(1),
                p.earnings.toStringAsFixed(2),
                p.expenses.toStringAsFixed(2),
                p.net.toStringAsFixed(2),
              ],
          ],
          widths: {
            1: const pw.FlexColumnWidth(2.4),
            2: const pw.FlexColumnWidth(0.7),
            3: const pw.FlexColumnWidth(0.8),
          },
        ),

        _heading('Maintenance Records'),
        _table(
          const [
            'Date',
            'Vehicle',
            'Service',
            'Cost (GHS)',
            'Driver at the time',
          ],
          [
            for (final m in d.maintenanceRows)
              [
                m.date,
                m.vehicle,
                m.service,
                m.cost.toStringAsFixed(2),
                m.driverAtTime,
              ],
          ],
          widths: {1: const pw.FlexColumnWidth(2.4)},
        ),

        _heading('Maintenance by Vehicle'),
        _table(
          const ['Vehicle', 'Services', 'Cost (GHS)'],
          [
            for (final v in d.vehicles)
              [v.label, '${v.records}', v.cost.toStringAsFixed(2)],
          ],
          widths: {0: const pw.FlexColumnWidth(2.6)},
        ),

        pw.SizedBox(height: 14),
        pw.Text(
          kTrackingNote,
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ],
    ),
  );

  return doc.save();
}
