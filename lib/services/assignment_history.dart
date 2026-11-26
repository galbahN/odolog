import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

String _today() => DateFormat('yyyy-MM-dd').format(DateTime.now());

/// Queues an "end date = today" update for every open history entry that
/// matches the given vehicle and/or driver. Applied when the batch commits.
Future<void> closeOpenAssignments(
  WriteBatch batch, {
  String? vehicleId,
  String? driverId,
}) async {
  final ownerUid = FirebaseAuth.instance.currentUser!.uid;

  // ownerId is included so the query satisfies the security rules
  Query<Map<String, dynamic>> query = FirebaseFirestore.instance
      .collection('vehicleAssignments')
      .where('ownerId', isEqualTo: ownerUid)
      .where('endDate', isNull: true);
  if (vehicleId != null) query = query.where('vehicleId', isEqualTo: vehicleId);
  if (driverId != null) query = query.where('driverId', isEqualTo: driverId);

  final snap = await query.get();
  for (final doc in snap.docs) {
    batch.update(doc.reference, {
      'endDate': _today(),
      'endedAt': FieldValue.serverTimestamp(),
    });
  }
}

/// Queues a new open history entry (driver starts driving vehicle today).
Future<void> openAssignment(
  WriteBatch batch, {
  required String vehicleId,
  required String driverId,
}) async {
  final db = FirebaseFirestore.instance;
  final ownerUid = FirebaseAuth.instance.currentUser!.uid;

  final vehicleDoc = await db.collection('vehicles').doc(vehicleId).get();
  final driverDoc = await db.collection('users').doc(driverId).get();
  final v = vehicleDoc.data() ?? {};

  final label =
      '${v['year'] ?? ''} ${v['make'] ?? ''} ${v['model'] ?? ''} (${v['plate'] ?? ''})'
          .trim();

  batch.set(db.collection('vehicleAssignments').doc(), {
    'vehicleId': vehicleId,
    'vehicleLabel': label,
    'driverId': driverId,
    'driverName': driverDoc.data()?['name'] ?? 'Driver',
    'ownerId': ownerUid,
    'startDate': _today(),
    'endDate': null,
    'startedAt': FieldValue.serverTimestamp(),
    'endedAt': null,
  });
}