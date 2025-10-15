import 'package:flutter/material.dart';

class FaceScanPage extends StatelessWidget {
  const FaceScanPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Face Scan")),
      body: Center(
        child: ElevatedButton(
          onPressed: () {
            // ✅ Simulate success and go back to scanner
            Navigator.pop(context);
          },
          child: const Text("Scan Face (Simulated)"),
        ),
      ),
    );
  }
}
