import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class DriverReportData {
  final String driverName;
  final DateTime from;
  final DateTime to;
  final List<Map<String, dynamic>> trips;
  final List<Map<String, dynamic>> expenses;
  final List<Map<String, dynamic>> maintenance;

  DriverReportData({
    required this.driverName,
    required this.from,
    required this.to,
    required this.trips,
    required this.expenses,
    required this.maintenance,
  });

  double _sum(List<Map<String, dynamic>> rows, String key) =>
      rows.fold(0.0, (total, r) => total + (r[key] ?? 0).toDouble());

  double get totalEarnings => _sum(trips, 'earnings');
  double get totalDistance => _sum(trips, 'distance');
  double get totalExpenses => _sum(expenses, 'amount');
  double get totalMaintenance => _sum(maintenance, 'cost');
  double get netProfit => totalEarnings - totalExpenses;
  double get netAfterMaintenance => netProfit - totalMaintenance;
}

Future<DriverReportData> fetchDriverReport(DateTime from, DateTime to) async {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final db = FirebaseFirestore.instance;
  final fromStr = DateFormat('yyyy-MM-dd').format(from);
  final toStr = DateFormat('yyyy-MM-dd').format(to);

  final userDoc = await db.collection('users').doc(uid).get();
  final name = (userDoc.data()?['name'] ?? 'Driver') as String;

  final tripsSnap = await db
      .collection('trips')
      .where('driverId', isEqualTo: uid)
      .where('date', isGreaterThanOrEqualTo: fromStr)
      .where('date', isLessThanOrEqualTo: toStr)
      .get();

  final expensesSnap = await db
      .collection('expenses')
      .where('driverId', isEqualTo: uid)
      .where('date', isGreaterThanOrEqualTo: fromStr)
      .where('date', isLessThanOrEqualTo: toStr)
      .get();

  // Maintenance: this driver's assigned vehicles, filtered by date in Dart
  // (avoids needing another Firestore index)
  final vehiclesSnap = await db
      .collection('vehicles')
      .where('assignedDriverId', isEqualTo: uid)
      .get();
  final vehicleIds = vehiclesSnap.docs.map((d) => d.id).take(30).toList();

  final maintenance = <Map<String, dynamic>>[];
  if (vehicleIds.isNotEmpty) {
    final mSnap = await db
        .collection('maintenance')
        .where('vehicleId', whereIn: vehicleIds)
        .get();
    for (final m in mSnap.docs) {
      final data = m.data();
      final date = data['serviceDate'] as String?;
      if (date == null) continue;
      if (date.compareTo(fromStr) < 0 || date.compareTo(toStr) > 0) continue;
      maintenance.add(data);
    }
  }

  int byDate(Map<String, dynamic> a, Map<String, dynamic> b) =>
      ((a['date'] ?? a['serviceDate'] ?? '') as String).compareTo(
        (b['date'] ?? b['serviceDate'] ?? '') as String,
      );

  final trips = tripsSnap.docs.map((d) => d.data()).toList()..sort(byDate);
  final expenses = expensesSnap.docs.map((d) => d.data()).toList()
    ..sort(byDate);
  maintenance.sort(byDate);

  return DriverReportData(
    driverName: name,
    from: from,
    to: to,
    trips: trips,
    expenses: expenses,
    maintenance: maintenance,
  );
}

// ─── CSV ─────────────────────────────────────────────────────────────────────

/// Plain values (numbers, dates): quote only when needed.
String _cell(Object? value) {
  final s = (value ?? '').toString();
  if (s.contains(',') || s.contains('"') || s.contains('\n')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

/// Free-text values typed by users. A leading = + - @ can be run as a formula
/// when the file is opened in Excel or Sheets, so we neutralise it.
String _text(Object? value) {
  var s = (value ?? '').toString();
  if (s.isNotEmpty && '=+-@'.contains(s[0])) s = "'$s";
  return _cell(s);
}

String _row(List<String> cells) => cells.join(',');

String buildDriverCsv(DriverReportData d) {
  final f = DateFormat('yyyy-MM-dd');
  final lines = <String>[
    'OdoLog Driver Report',
    _row(['Driver', _text(d.driverName)]),
    _row(['Period', '${f.format(d.from)} to ${f.format(d.to)}']),
    '',
    'SUMMARY',
    _row(['Total earnings (GHS)', d.totalEarnings.toStringAsFixed(2)]),
    _row(['Total expenses (GHS)', d.totalExpenses.toStringAsFixed(2)]),
    _row(['Net profit (GHS)', d.netProfit.toStringAsFixed(2)]),
    _row(['Maintenance costs (GHS)', d.totalMaintenance.toStringAsFixed(2)]),
    _row([
      'Net after maintenance (GHS)',
      d.netAfterMaintenance.toStringAsFixed(2),
    ]),
    _row(['Trips', '${d.trips.length}']),
    _row(['Distance (km)', d.totalDistance.toStringAsFixed(1)]),
    '',
    'TRIPS',
    'Date,From,To,Distance (km),Earnings (GHS)',
    for (final t in d.trips)
      _row([
        _cell(t['date']),
        _text(t['startPoint']),
        _text(t['destination']),
        _cell(t['distance']),
        _cell(t['earnings']),
      ]),
    '',
    'EXPENSES',
    'Date,Type,Amount (GHS)',
    for (final e in d.expenses)
      _row([_cell(e['date']), _text(e['type']), _cell(e['amount'])]),
    '',
    'MAINTENANCE',
    'Date,Service,Mileage (km),Cost (GHS)',
    for (final m in d.maintenance)
      _row([
        _cell(m['serviceDate']),
        _text(m['serviceType']),
        _cell(m['mileage']),
        _cell(m['cost']),
      ]),
  ];
  return lines.join('\n');
}

// ─── Owner report ────────────────────────────────────────────────────────────

class DriverSummary {
  final String name;
  final String vehicle;
  final int trips;
  final double distance;
  final double earnings;
  final double expenses;

  DriverSummary({
    required this.name,
    required this.vehicle,
    required this.trips,
    required this.distance,
    required this.earnings,
    required this.expenses,
  });

  double get net => earnings - expenses;
}

class VehicleMaintenanceSummary {
  final String label;
  final String assignedTo;
  final int records;
  final double cost;

  VehicleMaintenanceSummary({
    required this.label,
    required this.assignedTo,
    required this.records,
    required this.cost,
  });
}

class OwnerReportData {
  final String ownerName;
  final DateTime from;
  final DateTime to;
  final List<DriverSummary> drivers;
  final List<VehicleMaintenanceSummary> vehicles;

  OwnerReportData({
    required this.ownerName,
    required this.from,
    required this.to,
    required this.drivers,
    required this.vehicles,
  });

  double get fleetEarnings => drivers.fold(0.0, (t, d) => t + d.earnings);
  double get fleetExpenses => drivers.fold(0.0, (t, d) => t + d.expenses);
  double get fleetNet => fleetEarnings - fleetExpenses;
  double get fleetMaintenance => vehicles.fold(0.0, (t, v) => t + v.cost);
  double get netAfterMaintenance => fleetNet - fleetMaintenance;
  int get totalTrips => drivers.fold(0, (t, d) => t + d.trips);
  double get totalDistance => drivers.fold(0.0, (t, d) => t + d.distance);
}

Future<OwnerReportData> fetchOwnerReport(DateTime from, DateTime to) async {
  final ownerUid = FirebaseAuth.instance.currentUser!.uid;
  final db = FirebaseFirestore.instance;
  final f = DateFormat('yyyy-MM-dd');
  final fromStr = f.format(from);
  final toStr = f.format(to);

  final ownerDoc = await db.collection('users').doc(ownerUid).get();
  final ownerName = (ownerDoc.data()?['name'] ?? 'Owner') as String;

  // Per-driver totals
  final driversSnap = await db
      .collection('users')
      .where('ownerId', isEqualTo: ownerUid)
      .get();

  // Who drives what (current assignment)
  final driverNames = {
    for (final d in driversSnap.docs)
      d.id: (d.data()['name'] ?? 'Driver') as String,
  };
  final assignmentsSnap = await db
      .collection('vehicles')
      .where('ownerId', isEqualTo: ownerUid)
      .get();
  final vehiclesByDriver = <String, List<String>>{};
  for (final v in assignmentsSnap.docs) {
    final data = v.data();
    final driverId = data['assignedDriverId'] as String?;
    if (driverId == null) continue;
    final label =
        '${data['year'] ?? ''} ${data['make'] ?? ''} ${data['model'] ?? ''} (${data['plate'] ?? ''})'
            .trim();
    vehiclesByDriver.putIfAbsent(driverId, () => []).add(label);
  }

  final drivers = <DriverSummary>[];

  for (final d in driversSnap.docs) {
    final tripsSnap = await db
        .collection('trips')
        .where('driverId', isEqualTo: d.id)
        .where('date', isGreaterThanOrEqualTo: fromStr)
        .where('date', isLessThanOrEqualTo: toStr)
        .get();

    final expensesSnap = await db
        .collection('expenses')
        .where('driverId', isEqualTo: d.id)
        .where('date', isGreaterThanOrEqualTo: fromStr)
        .where('date', isLessThanOrEqualTo: toStr)
        .get();

    var earnings = 0.0;
    var distance = 0.0;
    for (final t in tripsSnap.docs) {
      final data = t.data();
      earnings += (data['earnings'] ?? 0).toDouble();
      distance += (data['distance'] ?? 0).toDouble();
    }
    var expenses = 0.0;
    for (final e in expensesSnap.docs) {
      expenses += (e.data()['amount'] ?? 0).toDouble();
    }

    drivers.add(
      DriverSummary(
        name: (d.data()['name'] ?? 'Driver') as String,
        vehicle: vehiclesByDriver[d.id]?.join(' / ') ?? 'Unassigned',
        trips: tripsSnap.docs.length,
        distance: distance,
        earnings: earnings,
        expenses: expenses,
      ),
    );
  }
  drivers.sort((a, b) => b.earnings.compareTo(a.earnings));

  // Maintenance per vehicle (whereIn allows 30 values, so fleets larger
  // than 30 vehicles would need batching later)
  final vehiclesSnap = await db
      .collection('vehicles')
      .where('ownerId', isEqualTo: ownerUid)
      .get();
  final vehicleDocs = vehiclesSnap.docs.take(30).toList();

  final costByVehicle = <String, double>{};
  final countByVehicle = <String, int>{};
  if (vehicleDocs.isNotEmpty) {
    final mSnap = await db
        .collection('maintenance')
        .where('vehicleId', whereIn: vehicleDocs.map((v) => v.id).toList())
        .get();
    for (final m in mSnap.docs) {
      final data = m.data();
      final date = data['serviceDate'] as String?;
      if (date == null) continue;
      if (date.compareTo(fromStr) < 0 || date.compareTo(toStr) > 0) continue;
      final vid = data['vehicleId'] as String;
      costByVehicle[vid] =
          (costByVehicle[vid] ?? 0) + (data['cost'] ?? 0).toDouble();
      countByVehicle[vid] = (countByVehicle[vid] ?? 0) + 1;
    }
  }

  final vehicles = vehicleDocs.map((v) {
    final data = v.data();
    final label =
        '${data['year'] ?? ''} ${data['make'] ?? ''} ${data['model'] ?? ''} (${data['plate'] ?? ''})'
            .trim();
    return VehicleMaintenanceSummary(
      label: label,
      assignedTo: driverNames[data['assignedDriverId']] ?? 'Unassigned',
      records: countByVehicle[v.id] ?? 0,
      cost: costByVehicle[v.id] ?? 0,
    );
  }).toList()..sort((a, b) => b.cost.compareTo(a.cost));

  return OwnerReportData(
    ownerName: ownerName,
    from: from,
    to: to,
    drivers: drivers,
    vehicles: vehicles,
  );
}

String buildOwnerCsv(OwnerReportData d) {
  final f = DateFormat('yyyy-MM-dd');
  final lines = <String>[
    'OdoLog Fleet Report',
    _row(['Owner', _text(d.ownerName)]),
    _row(['Period', '${f.format(d.from)} to ${f.format(d.to)}']),
    '',
    'FLEET SUMMARY',
    _row(['Drivers', '${d.drivers.length}']),
    _row(['Trips', '${d.totalTrips}']),
    _row(['Distance (km)', d.totalDistance.toStringAsFixed(1)]),
    _row(['Total earnings (GHS)', d.fleetEarnings.toStringAsFixed(2)]),
    _row(['Total expenses (GHS)', d.fleetExpenses.toStringAsFixed(2)]),
    _row(['Net profit (GHS)', d.fleetNet.toStringAsFixed(2)]),
    _row(['Maintenance costs (GHS)', d.fleetMaintenance.toStringAsFixed(2)]),
    _row([
      'Net after maintenance (GHS)',
      d.netAfterMaintenance.toStringAsFixed(2),
    ]),
    '',
    'DRIVERS',
    'Driver,Vehicle,Trips,Distance (km),Earnings (GHS),Expenses (GHS),Net profit (GHS)',
    for (final dr in d.drivers)
      _row([
        _text(dr.name),
        _text(dr.vehicle),
        '${dr.trips}',
        dr.distance.toStringAsFixed(1),
        dr.earnings.toStringAsFixed(2),
        dr.expenses.toStringAsFixed(2),
        dr.net.toStringAsFixed(2),
      ]),
    '',
    'MAINTENANCE BY VEHICLE',
    'Vehicle,Assigned driver,Services,Cost (GHS)',
    for (final v in d.vehicles)
      _row([_text(v.label), _text(v.assignedTo), '${v.records}', v.cost.toStringAsFixed(2)]),
  ];
  return lines.join('\n');
}
