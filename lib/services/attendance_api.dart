// lib/services/attendance_api.dart
import 'dart:convert'; // ✅ FIX: Corrected the import from 'dart.convert' to 'dart:convert'
import 'package:flutter/foundation.dart'; // For debugPrint
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../config/constants.dart';

class AttendanceAPI {
  /// Pings the backend server to check if it is running and reachable.
  static Future<bool> ping() async {
    try {
      final response = await http.get(Uri.parse(API_BASE_URL)).timeout(const Duration(seconds: 3));
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("Ping failed: $e"); // Changed to debugPrint
      return false;
    }
  }

  /// Generate QR for a teacher's session
  static Future<Map<String, dynamic>> generateQR(String sessionId, int phase) async {
    final url = Uri.parse("$API_BASE_URL/teacher/generate_qr");
    final body = jsonEncode({"session_id": sessionId, "phase": phase});

    final response = await http.post(url, headers: {"Content-Type": "application/json"}, body: body);

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception("Failed to generate QR: ${response.body}");
    }
  }

  /// Student scans a QR code
  static Future<Map<String, dynamic>> scanQR(String sessionId, String token, String studentUid) async {
    final url = Uri.parse("$API_BASE_URL/student/scan_qr");
    final body = jsonEncode({"session_id": sessionId, "token": token, "student_uid": studentUid});

    final response = await http.post(url, headers: {"Content-Type": "application/json"}, body: body);

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception("Failed to scan QR: ${response.body}");
    }
  }

  /// Student uploads a face image for recognition
  static Future<Map<String, dynamic>> scanFace() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
    );

    if (image == null) {
      throw Exception("No image selected");
    }

    final url = Uri.parse("$API_BASE_URL/student/scan_face");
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

  /// Teacher fetches the list of available subjects
  static Future<List<Map<String, dynamic>>> fetchSubjects() async {
    final url = Uri.parse("$API_BASE_URL/teacher/subjects");
    final response = await http.get(url);

    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return List<Map<String, dynamic>>.from(data);
    } else {
      throw Exception("Failed to load subjects: ${response.body}");
    }
  }
}