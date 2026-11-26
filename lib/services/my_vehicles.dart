import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class MyVehicle {
  final String id;
  final String label;
  MyVehicle(this.id, this.label);
}

/// Vehicles currently assigned to the logged-in driver.
Future<List<MyVehicle>> loadMyVehicles() async {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final snap = await FirebaseFirestore.instance
      .collection('vehicles')
      .where('assignedDriverId', isEqualTo: uid)
      .get();

  return snap.docs.map((d) {
    final v = d.data();
    final label =
        '${v['year'] ?? ''} ${v['make'] ?? ''} ${v['model'] ?? ''} (${v['plate'] ?? ''})'
            .trim();
    return MyVehicle(d.id, label);
  }).toList();
}