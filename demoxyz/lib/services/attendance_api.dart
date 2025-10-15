import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
class AttendanceAPI {
  // 👇 Update with your laptop/server IP
  static const String BASE_URL = "http://10.78.201.134:8000";

  /// Ping backend
  static Future<bool> ping() async {
    try {
      final resp = await http.get(Uri.parse("$BASE_URL/"));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Generate QR for teacher
  static Future<Map<String, dynamic>> generateQR(String sessionId, int phase) async {
    final url = Uri.parse("$BASE_URL/teacher/generate_qr");
    final body = jsonEncode({"session_id": sessionId, "phase": phase});

    final resp = await http.post(url,
        headers: {"Content-Type": "application/json"}, body: body);

    if (resp.statusCode == 200) {
      return jsonDecode(resp.body);
    } else {
      throw Exception("QR generation failed: ${resp.body}");
    }
  }

  /// Student scans QR
  static Future<Map<String, dynamic>> scanQR(
      String sessionId, String token, String studentUid) async {
    final url = Uri.parse("$BASE_URL/student/scan_qr");
    final body =
    jsonEncode({"session_id": sessionId, "token": token, "student_uid": studentUid});

    final resp = await http.post(url,
        headers: {"Content-Type": "application/json"}, body: body);

    if (resp.statusCode == 200) {
      return jsonDecode(resp.body);
    } else {
      throw Exception("QR scan failed: ${resp.body}");
    }
  }

  /// Upload face image for recognition
  static Future<Map<String, dynamic>> scanFace() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.camera);

    if (image == null) {
      throw Exception("No image selected");
    }

    final url = Uri.parse("$BASE_URL/student/scan_face");
    final request = http.MultipartRequest("POST", url);
    request.files.add(await http.MultipartFile.fromPath("file", image.path));

    final response = await request.send();
    final respStr = await response.stream.bytesToString();

    if (response.statusCode == 200) {
      return jsonDecode(respStr);
    } else {
      throw Exception("Face scan failed: $respStr");
    }
  }
}
