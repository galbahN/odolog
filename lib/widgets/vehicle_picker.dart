import '../services/my_vehicles.dart';
import 'package:flutter/material.dart';

class VehiclePicker extends StatefulWidget {
  final void Function(MyVehicle?) onChanged;
  const VehiclePicker({super.key, required this.onChanged});

  @override
  State<VehiclePicker> createState() => _VehiclePickerState();
}

class _VehiclePickerState extends State<VehiclePicker> {
  List<MyVehicle> _vehicles = [];
  String? _selectedId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await loadMyVehicles();
      if (!mounted) return;
      setState(() {
        _vehicles = list;
        _selectedId = list.isNotEmpty ? list.first.id : null;
        _loading = false;
      });
      widget.onChanged(list.isNotEmpty ? list.first : null);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      widget.onChanged(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 14),
        child: Text('Checking your vehicle...',
            style: TextStyle(color: Colors.white38, fontSize: 12)),
      );
    }

    if (_vehicles.isEmpty) {
      return _box(
        const Icon(Icons.info_outline, color: Color(0xFFFFB74D), size: 18),
        const Text(
          'No vehicle assigned. This entry will be saved without a vehicle.',
          style: TextStyle(color: Colors.white54, fontSize: 12),
        ),
      );
    }

    if (_vehicles.length == 1) {
      return _box(
        const Icon(Icons.directions_car, color: Color(0xFF4FC3F7), size: 18),
        Text(_vehicles.first.label,
            style: const TextStyle(color: Colors.white, fontSize: 13)),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2E42),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedId,
          isExpanded: true,
          dropdownColor: const Color(0xFF1A2E42),
          style: const TextStyle(color: Colors.white, fontSize: 13),
          items: _vehicles
              .map((v) => DropdownMenuItem(value: v.id, child: Text(v.label)))
              .toList(),
          onChanged: (id) {
            setState(() => _selectedId = id);
            widget.onChanged(_vehicles.firstWhere((v) => v.id == id));
          },
        ),
      ),
    );
  }

  Widget _box(Widget icon, Widget text) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFF1A2E42),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [icon, const SizedBox(width: 10), Expanded(child: text)],
    ),
  );
}