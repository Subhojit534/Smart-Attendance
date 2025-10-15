import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class TeacherQRPage extends StatefulWidget {
  const TeacherQRPage({super.key});

  @override
  State<TeacherQRPage> createState() => _TeacherQRPageState();
}

class _TeacherQRPageState extends State<TeacherQRPage> {
  List<Map<String, dynamic>> subjects = [];
  String? selectedSubjectId;
  bool isLoading = false;
  String? qrUrl; // <-- will hold generated QR URL

  @override
  void initState() {
    super.initState();
    fetchSubjects();
  }

  Future<void> fetchSubjects() async {
    try {
      final response = await http.get(
        Uri.parse("http://10.175.69.134:8000/teacher/subjects"), // ✅ fixed
      );
      if (response.statusCode == 200) {
        List data = jsonDecode(response.body);
        setState(() {
          subjects = List<Map<String, dynamic>>.from(data);
        });
      } else {
        throw Exception("Failed to load subjects");
      }
    } catch (e) {
      print("Error fetching subjects: $e");
    }
  }

  Future<void> generateQR() async {
    if (selectedSubjectId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a subject")),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final response = await http.post(
        Uri.parse("http://10.175.69.134:8000/teacher/generate_qr"), // ✅ fixed
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "session_id": selectedSubjectId,
          "phase": 1, // fixed phase 1 for now
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          qrUrl = data["qr_url"]; // ✅ save QR URL here
        });
      } else {
        print("Failed to generate QR: ${response.body}");
      }
    } catch (e) {
      print("Error generating QR: $e");
    }

    setState(() => isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Teacher QR Generator")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Select Subject"),
            const SizedBox(height: 10),
            DropdownButton<String>(
              isExpanded: true,
              hint: const Text("Select Subject"),
              value: selectedSubjectId,
              onChanged: (value) {
                setState(() {
                  selectedSubjectId = value;
                });
              },
              items: subjects.map<DropdownMenuItem<String>>((subj) {
                return DropdownMenuItem<String>(
                  value: subj["id"], // send ID
                  child: Text(subj["name"]), // show name
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: isLoading ? null : generateQR,
              child: isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text("Generate QR"),
            ),
            const SizedBox(height: 20),
            // ✅ Display QR image if available
            qrUrl != null
                ? Center(
              child: Image.network(
                qrUrl!,
                height: 200,
                width: 200,
              ),
            )
                : const Text("No QR yet"),
          ],
        ),
      ),
    );
  }
}
