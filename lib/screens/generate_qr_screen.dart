// lib/screens/generate_qr_screen.dart
import 'package:flutter/material.dart';
import '../services/attendance_api.dart';

class GenerateQRScreen extends StatefulWidget {
  const GenerateQRScreen({super.key});

  @override
  State<GenerateQRScreen> createState() => _GenerateQRScreenState();
}

class _GenerateQRScreenState extends State<GenerateQRScreen> {
  List<Map<String, dynamic>> subjects = [];
  String? selectedSubjectId;
  String? qrImageUrl;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchSubjects();
  }

  Future<void> _fetchSubjects() async {
    try {
      final fetchedSubjects = await AttendanceAPI.fetchSubjects();
      if (mounted) {
        setState(() {
          subjects = fetchedSubjects;
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _generateQR() async {
    if (selectedSubjectId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a subject")),
      );
      return;
    }
    setState(() => isLoading = true);

    try {
      final result = await AttendanceAPI.generateQR(selectedSubjectId!, 1);
      if (mounted) {
        setState(() {
          qrImageUrl = result["qr_url"];
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Teacher QR Generator")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              hint: const Text("Select Subject"),
              value: selectedSubjectId,
              onChanged: (value) => setState(() => selectedSubjectId = value),
              items: subjects.map<DropdownMenuItem<String>>((subj) {
                return DropdownMenuItem<String>(
                  value: subj["id"], // send ID
                  child: Text(subj["name"]), // show name
                );
              }).toList(),
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: isLoading ? null : _generateQR,
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              child: isLoading
                  ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(color: Colors.white))
                  : const Text("Generate QR"),
            ),
            const SizedBox(height: 30),
            Expanded(
              child: Center(
                child: isLoading && qrImageUrl == null
                    ? const CircularProgressIndicator()
                    : qrImageUrl != null
                    ? Image.network(qrImageUrl!)
                    : const Text("QR Code will appear here"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}