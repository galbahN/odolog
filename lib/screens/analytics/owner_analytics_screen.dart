import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:odolog/screens/reports/owner_report_screen.dart';

class OwnerAnalyticsScreen extends StatefulWidget {
  const OwnerAnalyticsScreen({super.key});

  @override
  State<OwnerAnalyticsScreen> createState() => _OwnerAnalyticsScreenState();
}

class _DriverData {
  final String name;
  final Map<String, double> earningsByDate;
  final int trips;
  final double distance;
  final double expenses;

  _DriverData(
    this.name,
    this.earningsByDate, {
    this.trips = 0,
    this.distance = 0,
    this.expenses = 0,
  });

  double get earnings => earningsByDate.values.fold(0.0, (a, b) => a + b);
  double get net => earnings - expenses;
}

class _MaintenanceRecord {
  final String date;
  final String vehicle;
  final String service;
  final double cost;

  _MaintenanceRecord(this.date, this.vehicle, this.service, this.cost);
}

class _OwnerAnalyticsScreenState extends State<OwnerAnalyticsScreen> {
  String _period = 'weekly';
  bool _isLoading = true;
  String? _error;

  List<_DriverData> _drivers = [];
  Map<String, double> _maintenanceByDate = {};
  List<_MaintenanceRecord> _maintenanceRecords = [];

  static const _palette = [
    Color(0xFF4FC3F7),
    Color(0xFF66BB6A),
    Color(0xFFFFB74D),
    Color(0xFFCE93D8),
    Color(0xFFFFAB91),
    Color(0xFF80DEEA),
  ];

  int get _days => _period == 'weekly' ? 7 : 30;

  List<DateTime> get _dateRange {
    final now = DateTime.now();
    return List.generate(
      _days,
      (i) => now.subtract(Duration(days: _days - 1 - i)),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

    Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final ownerUid = FirebaseAuth.instance.currentUser!.uid;
      final db = FirebaseFirestore.instance;
      final startStr = DateFormat('yyyy-MM-dd')
          .format(DateTime.now().subtract(Duration(days: _days - 1)));

      // Drivers in this owner's fleet
      final driversSnap =
          await db.collection('users').where('ownerId', isEqualTo: ownerUid).get();

      final drivers = <_DriverData>[];
      for (final d in driversSnap.docs) {
        final tripsSnap = await db
            .collection('trips')
            .where('driverId', isEqualTo: d.id)
            .where('date', isGreaterThanOrEqualTo: startStr)
            .get();

        final expensesSnap = await db
            .collection('expenses')
            .where('driverId', isEqualTo: d.id)
            .where('date', isGreaterThanOrEqualTo: startStr)
            .get();

        final byDate = <String, double>{};
        var distance = 0.0;
        for (final t in tripsSnap.docs) {
          final data = t.data();
          final date = data['date'] as String;
          byDate[date] =
              (byDate[date] ?? 0) + (data['earnings'] ?? 0).toDouble();
          distance += (data['distance'] ?? 0).toDouble();
        }

        var expenses = 0.0;
        for (final e in expensesSnap.docs) {
          expenses += (e.data()['amount'] ?? 0).toDouble();
        }

        drivers.add(
          _DriverData(
            (d.data()['name'] ?? 'Driver') as String,
            byDate,
            trips: tripsSnap.docs.length,
            distance: distance,
            expenses: expenses,
          ),
        );
      }
      drivers.sort((a, b) => b.earnings.compareTo(a.earnings));

      // Maintenance across the owner's vehicles
      final vehiclesSnap =
          await db.collection('vehicles').where('ownerId', isEqualTo: ownerUid).get();
      final vehicleLabels = {
        for (final v in vehiclesSnap.docs)
          v.id:
              '${v.data()['year'] ?? ''} ${v.data()['make'] ?? ''} ${v.data()['model'] ?? ''} (${v.data()['plate'] ?? ''})'
                  .trim(),
      };
      // whereIn supports up to 30 values; fine for now
      final vehicleIds = vehiclesSnap.docs.map((d) => d.id).take(30).toList();

      final cost = <String, double>{};
      final records = <_MaintenanceRecord>[];
      if (vehicleIds.isNotEmpty) {
        final mSnap = await db
            .collection('maintenance')
            .where('vehicleId', whereIn: vehicleIds)
            .get();
        for (final m in mSnap.docs) {
          final data = m.data();
          final date = data['serviceDate'] as String?;
          // Filtered here instead of in the query to avoid needing another index
          if (date == null || date.compareTo(startStr) < 0) continue;
          final c = (data['cost'] ?? 0).toDouble();
          cost[date] = (cost[date] ?? 0) + c;
          records.add(
            _MaintenanceRecord(
              date,
              vehicleLabels[data['vehicleId']] ?? 'Vehicle',
              (data['serviceType'] ?? 'Service') as String,
              c,
            ),
          );
        }
      }
      records.sort((a, b) => b.date.compareTo(a.date));

      if (!mounted) return;
      setState(() {
        _drivers = drivers;
        _maintenanceByDate = cost;
        _maintenanceRecords = records;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  double _earningsOn(_DriverData d, DateTime date) =>
      d.earningsByDate[DateFormat('yyyy-MM-dd').format(date)] ?? 0;

  // Weekly view: one point per day. Monthly view: one point per 6 days.
  List<double> get _maintenanceBuckets {
    final bucketSize = _period == 'weekly' ? 1 : 6;
    final range = _dateRange;
    final bucketCount = (range.length / bucketSize).ceil();
    final buckets = List<double>.filled(bucketCount, 0);
    for (var i = 0; i < range.length; i++) {
      final key = DateFormat('yyyy-MM-dd').format(range[i]);
      buckets[i ~/ bucketSize] += _maintenanceByDate[key] ?? 0;
    }
    return buckets;
  }

  List<String> get _maintenanceLabels {
    final bucketSize = _period == 'weekly' ? 1 : 6;
    final range = _dateRange;
    final count = (range.length / bucketSize).ceil();
    return List.generate(
      count,
      (i) => DateFormat('d/M').format(range[i * bucketSize]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Fleet Analytics',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share, color: Color(0xFF4FC3F7)),
            tooltip: 'Export report',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const OwnerReportScreen()),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF4FC3F7)),
            )
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              ),
            )
          : _buildContent(),
    );
  }

    Widget _buildContent() {
    final totalEarnings =
        _drivers.fold<double>(0, (total, d) => total + d.earnings);
    final totalMaintenance =
        _maintenanceByDate.values.fold<double>(0, (a, b) => a + b);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: ['weekly', 'monthly'].map((p) {
              final selected = _period == p;
              return GestureDetector(
                onTap: () {
                  setState(() => _period = p);
                  _loadData();
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF4FC3F7).withValues(alpha: 0.15)
                        : const Color(0xFF1A2E42),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFF4FC3F7)
                          : Colors.transparent,
                    ),
                  ),
                  child: Text(
                    p == 'weekly' ? 'Last 7 Days' : 'Last 30 Days',
                    style: TextStyle(
                      color: selected
                          ? const Color(0xFF4FC3F7)
                          : Colors.white54,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                      fontSize: 13,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 24),

          Row(
            children: [
              Expanded(
                child: _SummaryCard(
                  label: 'Fleet Earnings',
                  value: 'GHS ${totalEarnings.toStringAsFixed(2)}',
                  color: const Color(0xFF66BB6A),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryCard(
                  label: 'Maintenance',
                  value: 'GHS ${totalMaintenance.toStringAsFixed(2)}',
                  color: const Color(0xFFFFB74D),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryCard(
                  label: 'Drivers',
                  value: '${_drivers.length}',
                  color: const Color(0xFF4FC3F7),
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),
          _sectionTitle('Driver Earnings Comparison (GHS)'),

          if (_drivers.isEmpty)
            const _EmptyCard('Add drivers to your fleet to compare them')
          else
            _LineChartCard(
              labels:
                  _dateRange.map((d) => DateFormat('d/M').format(d)).toList(),
              tooltipLabels: _dateRange
                  .map((d) => DateFormat('EEE d MMM').format(d))
                  .toList(),
              series: [
                for (var i = 0; i < _drivers.length; i++)
                  _Series(
                    name: _drivers[i].name,
                    color: _palette[i % _palette.length],
                    values: _dateRange
                        .map((d) => _earningsOn(_drivers[i], d))
                        .toList(),
                  ),
              ],
            ),

          if (_drivers.isNotEmpty) ...[
            const SizedBox(height: 28),
            _sectionTitle('Drivers in This Period'),
            for (final d in _drivers)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A2E42),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Earned ${d.earnings.toStringAsFixed(2)}  |  Spent ${d.expenses.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${d.trips} trip${d.trips == 1 ? '' : 's'}  |  ${d.distance.toStringAsFixed(1)} km',
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'GHS ${d.net.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: d.net >= 0
                            ? const Color(0xFF66BB6A)
                            : Colors.redAccent,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
          ],

          const SizedBox(height: 28),
          _sectionTitle('Maintenance Costs (GHS)'),

          if (totalMaintenance == 0)
            const _EmptyCard('No maintenance costs in this period')
          else
            _LineChartCard(
              labels: _maintenanceLabels,
              series: [
                _Series(
                  name: 'Maintenance',
                  color: const Color(0xFFFFB74D),
                  values: _maintenanceBuckets,
                ),
              ],
            ),

          if (_maintenanceRecords.isNotEmpty) ...[
            const SizedBox(height: 28),
            _sectionTitle('Maintenance Records'),
            for (final r in _maintenanceRecords)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A2E42),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.service,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            r.vehicle,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            r.date,
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'GHS ${r.cost.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: Color(0xFFFFB74D),
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
          ],

          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

Widget _sectionTitle(String text) => Padding(
  padding: const EdgeInsets.only(bottom: 16),
  child: Text(
    text,
    style: const TextStyle(
      color: Colors.white,
      fontSize: 16,
      fontWeight: FontWeight.w700,
    ),
  ),
);

class _Series {
  final String name;
  final Color color;
  final List<double> values;
  const _Series({
    required this.name,
    required this.color,
    required this.values,
  });
}

class _LineChartCard extends StatelessWidget {
  final List<String> labels;
  final List<String>? tooltipLabels;
  final List<_Series> series;

  const _LineChartCard({
    required this.labels,
    required this.series,
    this.tooltipLabels,
  });

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  static String _compact(double v) {
    if (v >= 1000) {
      final k = v / 1000;
      return '${k.toStringAsFixed(k == k.roundToDouble() ? 0 : 1)}k';
    }
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final all = series.expand((s) => s.values);
    final maxValue = all.isEmpty ? 0.0 : all.reduce((a, b) => a > b ? a : b);
    final tips = tooltipLabels ?? labels;

    if (maxValue == 0) {
      return const _EmptyCard('No data in this period');
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2E42),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: maxValue * 1.2,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: Colors.white10, strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 38,
                      getTitlesWidget: (value, meta) {
                        if (value == meta.max) return const SizedBox();
                        return Text(
                          _compact(value),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 10,
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: labels.length > 7 ? 5 : 1,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= labels.length) {
                          return const SizedBox();
                        }
                        return Text(
                          labels[i],
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 10,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => const Color(0xFF0D1B2A),
                    getTooltipItems: (touched) {
                      return [
                        for (var i = 0; i < touched.length; i++)
                          LineTooltipItem(
                            i == 0 ? '${tips[touched[i].x.toInt()]}\n' : '',
                            const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                            children: [
                              TextSpan(
                                text:
                                    '${series[touched[i].barIndex].name}: ${_fmt(touched[i].y)}',
                                style: TextStyle(
                                  color: series[touched[i].barIndex].color,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                      ];
                    },
                  ),
                ),
                lineBarsData: [
                  for (var i = 0; i < series.length; i++)
                    LineChartBarData(
                      spots: [
                        for (var j = 0; j < series[i].values.length; j++)
                          FlSpot(j.toDouble(), series[i].values[j]),
                      ],
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: series[i].color,
                      barWidth: 2.5,
                      dotData: FlDotData(
                        show: true,
                        checkToShowDot: (spot, barData) => spot.y > 0,
                        getDotPainter: (spot, percent, bar, index) =>
                            FlDotCirclePainter(
                              radius: 3,
                              color: series[i].color,
                              strokeWidth: 0,
                            ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              for (final s in series)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: s.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${s.name}: ${_fmt(s.values.fold(0.0, (a, b) => a + b))}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Tap a point for the exact value',
            style: TextStyle(color: Colors.white24, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2E42),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final String message;
  const _EmptyCard(this.message);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2E42),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Center(
        child: Text(message, style: const TextStyle(color: Colors.white38)),
      ),
    );
  }
}