import 'package:flutter/material.dart';
import '../services/attendance_api.dart';

class AttendancePage extends StatefulWidget {
  const AttendancePage({super.key});

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  String _status = "Idle";

  void _checkPing() async {
    final ok = await AttendanceAPI.ping();
    setState(() {
      _status = ok ? "✅ Backend is running" : "❌ Backend not reachable";
    });
  }

  void _scanFace() async {
    try {
      final result = await AttendanceAPI.scanFace();
      final student = result["student"] ?? "Unknown";
      final msg = result["message"] ?? "No message";
      setState(() {
        _status = "✅ $msg → $student";
      });
    } catch (e) {
      setState(() {
        _status = "❌ Face scan failed: $e";
      });
    }
  }

  void _generateQR() async {
    try {
      final result = await AttendanceAPI.generateQR("math101", 1);
      setState(() {
        _status = "QR Generated: ${result["qr_url"]}";
      });
    } catch (e) {
      setState(() {
        _status = "❌ QR generation failed: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Attendance")),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_status),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _checkPing,
              child: const Text("Check Backend"),
            ),
            ElevatedButton(
              onPressed: _scanFace,
              child: const Text("Scan Face"),
            ),
            ElevatedButton(
              onPressed: _generateQR,
              child: const Text("Generate QR"),
            ),
          ],
        ),
      ),
    );
  }
}
