import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;
import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_webrtc/flutter_webrtc.dart' show RTCVideoRenderer, RTCPeerConnection, MediaStream, RTCIceCandidate, RTCTrackEvent, RTCSessionDescription, createPeerConnection, navigator, RTCVideoViewObjectFit, RTCVideoView, Helper;
import 'package:http_parser/http_parser.dart';
import 'package:camera/camera.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show AlertDialog, Alignment, AlwaysScrollableScrollPhysics, AlwaysStoppedAnimation, AnimatedBuilder, Animation, AnimationController, AppBar, AppBarTheme, Axis, Border, BorderRadius, BorderSide, BottomNavigationBar, BottomNavigationBarItem, BottomNavigationBarType, BoxDecoration, BoxShadow, BoxShape, BuildContext, ButtonStyle, Center, CircularProgressIndicator, Color, ColorScheme, Colors, Column, Container, CrossAxisAlignment, CurvedAnimation, Curves, Divider, DraggableScrollableSheet, DropdownButton, DropdownButtonFormField, DropdownButtonHideUnderline, DropdownMenuItem, EdgeInsets, ElevatedButton, Expanded, FadeTransition, Flexible, FloatingActionButton, FontWeight, Form, FormState, GestureDetector, GlobalKey, GridView, Hero, Icon, IconButton, IconData, Icons, InkWell, InputBorder, InputDecoration, Interval, LinearGradient, LinearProgressIndicator, ListTile, ListView, MainAxisAlignment, MainAxisSize, Material, MaterialApp, MaterialPageRoute, Navigator, NeverScrollableScrollPhysics, Offset, OutlineInputBorder, OutlinedButton, Padding, PopupMenuButton, PopupMenuItem, Positioned, RadioListTile, Radius, RefreshIndicator, RoundedRectangleBorder, Row, SafeArea, Scaffold, ScaffoldMessenger, ScaleTransition, SingleChildScrollView, SingleTickerProviderStateMixin, SizedBox, SlideTransition, SliverGridDelegateWithFixedCrossAxisCount, SnackBar, SnackBarBehavior, Spacer, Stack, State, StatefulBuilder, StatefulWidget, StatelessWidget, SwitchListTile, Text, TextAlign, TextButton, TextEditingController, TextField, TextFormField, TextInputType, TextOverflow, TextStyle, Theme, ThemeData, TickerProviderStateMixin, TimeOfDay, Transform, Tween, VoidCallback, Widget, Wrap, WrapCrossAlignment, runApp, showDatePicker, showDialog, showModalBottomSheet, showTimePicker, BoxConstraints, ConstrainedBox, MediaQuery, BouncingScrollPhysics, TabController, Size, PreferredSize, TabBarView, TabBarIndicatorSize, Tab, TabBar, Slider, SelectableText, Card;
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:demoxyz/generate_qr_screen.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:demoxyz/screens/video_call_screen.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO show io, Socket, DartySocket;
import 'package:uuid/uuid.dart' show Uuid;
import 'package:web_socket_channel/web_socket_channel.dart' show WebSocketChannel;

// --- ✅ CONFIGURATION ---
// This IP must be the local IP address of the computer running the Python backend.
const String API_BASE_URL = "http://10.87.184.134:8000"; // For main API (QR, Face)
const String SIGNALING_SERVER_URL = "http://10.87.184.134:8765"; // For Video Call Server
const String _serverIP = '10.87.184.134'; // <-- CHANGE THIS
const String _serverUrl = 'http://$_serverIP:8765';
const String _serverWsUrl = 'ws://$_serverIP:8765';
late List<CameraDescription> cameras;
const String SERVER_URL = 'http://10.87.184.134:5000';

class Subject {
  final String id;
  final String name;

  Subject({required this.id, required this.name});

  // A factory constructor to create a Subject from JSON data
  factory Subject.fromJson(Map<String, dynamic> json) {
    // This safely handles cases where 'name' might be missing from the JSON
    final name = json['name'] as String? ?? 'Unnamed Subject';
    return Subject(
      id: json['id'].toString(),
      name: name,
    );
  }
}


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Request camera permission before launching
  await Permission.camera.request();

  // Get available cameras and store them globally
  cameras = await availableCameras();

  runApp(ZoomFyApp(cameras: cameras));
}


late List<CameraDescription> camera;
const String BASE_URL = "http://10.87.184.134:5000"; // ✅ use your backend IP

// Request camera permission from the user
Future<void> _requestCameraPermission() async {
  var status = await Permission.camera.status;
  if (!status.isGranted) {
    status = await Permission.camera.request();
  }

  if (status.isDenied) {
    print("Camera permission denied");
  }
}








class QRScanScreen extends StatefulWidget {
  const QRScanScreen({super.key});

  @override
  State<QRScanScreen> createState() => _QRScanScreenState();
}

class _QRScanScreenState extends State<QRScanScreen> with WidgetsBindingObserver {
  final MobileScannerController controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
  );
  bool _isFlashOn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  // --- Button Actions ---

  void _toggleFlash() {
    setState(() {
      _isFlashOn = !_isFlashOn;
      controller.toggleTorch();
    });
  }

  void _flipCamera() {
    controller.switchCamera();
  }

  // ✅ YOUR EXISTING FACE ATTENDANCE LOGIC, UNCHANGED
  Future<void> _uploadFaceAttendance() async {
    // Temporarily pause the scanner to allow image_picker to open the camera
    controller.stop();

    final picker = ImagePicker();
    // Using CameraSource.front is often better for faces
    final XFile? image = await picker.pickImage(source: ImageSource.camera, preferredCameraDevice: CameraDevice.front);

    if (image == null) {
      // If user cancels, resume the scanner
      if(mounted) controller.start();
      return;
    }

    final uri = Uri.parse("$BASE_URL/student/scan_face");
    final request = http.MultipartRequest('POST', uri);
    request.files.add(await http.MultipartFile.fromPath('file', image.path));

    try {
      final response = await request.send();
      final respStr = await response.stream.bytesToString();

      if (response.statusCode == 200) {
        final data = jsonDecode(respStr);
        final studentId = data["student"] ?? "Unknown";
        final message = data["message"] ?? "Face recognized";

        print("✅ $message for $studentId");
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("✅ $message → $studentId"), backgroundColor: Colors.green),
          );
        }
      } else {
        print("❌ Error: $respStr");
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("❌ Face attendance failed: ${jsonDecode(respStr)['error'] ?? 'Unknown error'}"), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      print("⚠️ Exception: $e");
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("⚠️ Network error"), backgroundColor: Colors.orange),
        );
      }
    } finally {
      // IMPORTANT: Resume the scanner after the process is complete
      if (mounted) controller.start();
    }
  }


  @override
  Widget build(BuildContext context) {
    // Define the scan window for the QR scanner
    final scanWindow = Rect.fromCenter(
      center: MediaQuery.of(context).size.center(const Offset(0, -50)), // Move window up slightly
      width: 250,
      height: 250,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan QR & Face'),
        backgroundColor: const Color(0xFF00897B), // Teal color
        elevation: 0,
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // The Camera stream and QR detector
          MobileScanner(
            controller: controller,
            scanWindow: scanWindow,
            // ✅ YOUR EXISTING QR SCANNING LOGIC, UNCHANGED
            onDetect: (capture) async {
              if (!controller.isStarting) return; // Prevent multiple detections

              controller.stop(); // Stop scanning to process

              final List<Barcode> barcodes = capture.barcodes;
              String? rawValue = barcodes.isNotEmpty ? barcodes.first.rawValue : null;

              if (rawValue != null) {
                debugPrint('QR Code found: $rawValue');

                final parts = rawValue.split("|");
                if (parts.length == 3) {
                  final sessionId = parts[0];
                  final token = parts[2];

                  try {
                    final uri = Uri.parse("$BASE_URL/student/scan_qr");
                    final response = await http.post(
                      uri,
                      headers: {"Content-Type": "application/json"},
                      body: jsonEncode({
                        "session_id": sessionId,
                        "token": token,
                        "student_uid": "student123", // TODO: replace with real UID
                      }),
                    );

                    if (response.statusCode == 200) {
                      debugPrint("✅ Scan success: ${response.body}");
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("QR Scan success ✅"), backgroundColor: Colors.green),
                        );
                      }
                    } else {
                      debugPrint("❌ Scan failed: ${response.body}");
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text("QR Scan failed ❌: ${jsonDecode(response.body)['error'] ?? ''}"), backgroundColor: Colors.red),
                        );
                      }
                    }
                  } catch (e) {
                    debugPrint("⚠️ Network error on QR Scan: $e");
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text("⚠️ Network error"), backgroundColor: Colors.orange),
                      );
                    }
                  }
                }
              }
              // Add a small delay and restart the camera
              await Future.delayed(const Duration(seconds: 2));
              if(mounted) controller.start();
            },
          ),
          // This CustomPaint creates the semi-transparent overlay
          
          // UI Elements on top of the camera view
          Column(
            children: [
              const Spacer(),
              // This container just represents the visual space for the scanner
              Container(
                width: 250,
                height: 250,
              ),
              const SizedBox(height: 20),
              // Action Buttons Row
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildIconButton(
                    icon: _isFlashOn ? Icons.flash_on : Icons.flash_off,
                    label: 'Flash',
                    onPressed: _toggleFlash,
                  ),
                  const SizedBox(width: 20),
                  _buildIconButton(
                    icon: Icons.flip_camera_ios_outlined,
                    label: 'Flip',
                    onPressed: _flipCamera,
                  ),
                  const SizedBox(width: 20),
                  _buildIconButton(
                    icon: Icons.face_retouching_natural,
                    label: 'Face Scan',
                    onPressed: _uploadFaceAttendance, // Calls your face scan method
                  ),
                ],
              ),
              const Spacer(flex: 2),
            ],
          ),
        ],
      ),
      // Dummy Bottom Navigation Bar from the UI
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 1, // 'Scan' is selected
        onTap: (index) { /* Handle navigation if needed */ },
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF00897B),
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.qr_code_scanner), label: 'Scan'),
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }

  // Helper widget for creating styled buttons
  Widget _buildIconButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.white, size: 20),
      label: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF00897B).withOpacity(0.9),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}

// This painter creates the overlay with a transparent hole in the middle


class ZoomFyApp extends StatelessWidget {
  final List<CameraDescription> cameras;
  const ZoomFyApp({Key? key, required this.cameras}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Presenzo",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6366F1),
          primary: const Color(0xFF6366F1),
          secondary: const Color(0xFF10B981),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Color(0xFF1F2937),
          titleTextStyle: TextStyle(
            color: Color(0xFF1F2937),
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      initialRoute: "/splash",
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case "/splash":
            return MaterialPageRoute(builder: (_) => const SplashScreen());
          case "/login":
            return MaterialPageRoute(builder: (_) => const LoginScreen());
          case "/signup":
            return MaterialPageRoute(builder: (_) => const SignupScreen());
          case "/home":
            return MaterialPageRoute(builder: (_) => const BottomNavScaffold(role: "Student"));
          case "/teacher":
            return MaterialPageRoute(builder: (_) => const BottomNavScaffold(role: "Teacher"));
          case "/admin":
            return MaterialPageRoute(builder: (_) => const BottomNavScaffold(role: "Admin"));
          case "/scan":
            return MaterialPageRoute(builder: (_) => QRScannerPage(camera: cameras.first));
          case "/generateQR":
            return MaterialPageRoute(builder: (_) => const GenerateQRScreen());
          default:
            return null; // unknown route
        }
      },
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF6366F1), Color(0xFF8B5CF6), Color(0xFFEC4899)],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  // ignore: deprecated_member_use
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      // ignore: deprecated_member_use
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.school_rounded,
                  size: 60,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 30),
              const Text(
                "Presenzo",
                style: TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                "Smart Attendance System",
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.white70,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 60),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(25),
                  boxShadow: [
                    BoxShadow(
                      // ignore: deprecated_member_use
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: () => Navigator.pushNamed(context, "/login"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF6366F1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 40,
                      vertical: 16,
                    ),
                  ),
                  child: const Text(
                    "Get Started",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// LOGIN SCREEN
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  String? _selectedRole;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              ),
            ),
            child: SafeArea(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: MediaQuery.of(context).size.height, // ✅ fill screen
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 40),
                          const Text(
                            "Welcome Back",
                            style: TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const Text(
                            "Sign in to your account",
                            style: TextStyle(fontSize: 16, color: Colors.white70),
                          ),
                          const SizedBox(height: 40),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  // ignore: deprecated_member_use
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 20,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                TextField(
                                  controller: _emailController,
                                  decoration: _inputDecoration(
                                    "Email",
                                    Icons.email_outlined,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                TextField(
                                  controller: _passwordController,
                                  obscureText: true,
                                  decoration: _inputDecoration(
                                    "Password",
                                    Icons.lock_outline,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                DropdownButtonFormField<String>(
                                  initialValue: _selectedRole,
                                  items: ["Student", "Teacher", "Admin"]
                                      .map<DropdownMenuItem<String>>(
                                        (role) => DropdownMenuItem<String>(
                                      value: role,
                                      child: Text(role),
                                    ),
                                  )
                                      .toList(),
                                  onChanged: (String? value) =>
                                      setState(() => _selectedRole = value),
                                  decoration: _inputDecoration(
                                    "Select Role",
                                    Icons.person_outline,
                                  ),
                                ),
                                const SizedBox(height: 30),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton(
                                    onPressed: () {
                                      if (_selectedRole == "Admin") {
                                        Navigator.pushNamed(context, "/admin");
                                      } else if (_selectedRole == "Teacher") {
                                        Navigator.pushNamed(context, "/teacher");
                                      } else {
                                        Navigator.pushNamed(context, "/home");
                                      }
                                    },
                                    style: _primaryButtonStyle(),
                                    child: const Text(
                                      "Sign In",
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 30),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                "Don't have an account? ",
                                style: TextStyle(color: Colors.white70),
                              ),
                              TextButton(
                                onPressed: () {
                                  Navigator.pushNamed(context, "/signup");
                                },
                                child: const Text(
                                  "Sign Up",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )
        )
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: const Color(0xFF6366F1)),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF6366F1), width: 2),
        ),
      );

  ButtonStyle _primaryButtonStyle() => ElevatedButton.styleFrom(
    backgroundColor: const Color(0xFF6366F1),
    foregroundColor: Colors.white,
    padding: const EdgeInsets.symmetric(vertical: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    elevation: 0,
  );
}

/// SIGNUP SCREEN
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});
  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  String? _selectedRole;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF10B981), Color(0xFF059669)],
            ),
          ),
          child: SafeArea(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: MediaQuery.of(context).size.height, // ✅ fill screen
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 40),
                          const Text(
                            "Create Account",
                            style: TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const Text(
                            "Join us today",
                            style: TextStyle(fontSize: 16, color: Colors.white70),
                          ),
                          const SizedBox(height: 40),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  // ignore: deprecated_member_use
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 20,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                TextField(
                                  controller: _emailController,
                                  decoration: _inputDecoration(
                                    "Email",
                                    Icons.email_outlined,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                TextField(
                                  controller: _passwordController,
                                  obscureText: true,
                                  decoration: _inputDecoration(
                                    "Password",
                                    Icons.lock_outline,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                TextField(
                                  controller: _confirmController,
                                  obscureText: true,
                                  decoration: _inputDecoration(
                                    "Confirm Password",
                                    Icons.lock_outline,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                DropdownButtonFormField<String>(
                                  initialValue: _selectedRole,
                                  items: ["Student", "Teacher", "Admin"]
                                      .map<DropdownMenuItem<String>>(
                                        (role) => DropdownMenuItem<String>(
                                      value: role,
                                      child: Text(role),
                                    ),
                                  )
                                      .toList(),
                                  onChanged: (String? value) =>
                                      setState(() => _selectedRole = value),
                                  decoration: _inputDecoration(
                                    "Select Role",
                                    Icons.person_outline,
                                  ),
                                ),
                                const SizedBox(height: 30),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton(
                                    onPressed: () {
                                      if (_passwordController.text ==
                                          _confirmController.text) {
                                        if (_selectedRole == "Admin") {
                                          Navigator.pushNamed(context, "/admin");
                                        } else if (_selectedRole == "Teacher") {
                                          Navigator.pushNamed(context, "/teacher");
                                        } else {
                                          Navigator.pushNamed(context, "/home");
                                        }
                                      } else {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text("Passwords do not match"),
                                          ),
                                        );
                                      }
                                    },
                                    style: _primaryButtonStyle(),
                                    child: const Text(
                                      "Create Account",
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 30),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                "Already have an account? ",
                                style: TextStyle(color: Colors.white70),
                              ),
                              TextButton(
                                onPressed: () {
                                  Navigator.pushNamed(context, "/login");
                                },
                                child: const Text(
                                  "Sign In",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
          )
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: const Color(0xFF10B981)),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF10B981), width: 2),
        ),
      );

  ButtonStyle _primaryButtonStyle() => ElevatedButton.styleFrom(
    backgroundColor: const Color(0xFF10B981),
    foregroundColor: Colors.white,
    padding: const EdgeInsets.symmetric(vertical: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    elevation: 0,
  );
}

/// UNIVERSAL BOTTOM NAV WRAPPER
class BottomNavScaffold extends StatefulWidget {
  final String role;
  const BottomNavScaffold({super.key, required this.role});

  @override
  State<BottomNavScaffold> createState() => _BottomNavScaffoldState();
}

class _BottomNavScaffoldState extends State<BottomNavScaffold> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = <Widget>[
      if (widget.role == "Student")
        const StudentHomeScreen()
      else if (widget.role == "Teacher")
        const TeacherDashboardScreen()
      else
        const AdminDashboardScreen(),

      if (widget.role == "Admin")
        const AnalyticsScreen()
      else if (widget.role == "Teacher")
        const GenerateQRScreen()
      else
        QRScannerPage(camera: cameras.first),


      if (widget.role == "Admin")
        const AttendanceLogsScreen()
      else if (widget.role == "Teacher")
        const TeacherDashboardStatsScreen()
      else
        const DashboardScreen(),

      if (widget.role == "Admin")
        const SettingsScreen()
      else if (widget.role == "Teacher")
        const TeacherProfileScreen()
      else
        const ProfileScreen(),
    ];

    return Scaffold(
      body: pages[_currentIndex],
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              // ignore: deprecated_member_use
              color: Colors.black.withOpacity(0.1),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (int index) => setState(() => _currentIndex = index),
          selectedItemColor: const Color(0xFF6366F1),
          unselectedItemColor: const Color(0xFF9CA3AF),
          type: BottomNavigationBarType.fixed,
          elevation: 0,
          backgroundColor: Colors.transparent,
          items: widget.role == "Admin"
              ? const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded),
              label: "Home",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.analytics_rounded),
              label: "Analytics",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.list_alt_rounded),
              label: "Logs",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings_rounded),
              label: "Settings",
            ),
          ]
              : widget.role == "Teacher"
              ? const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded),
              label: "Home",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.qr_code_2_rounded),
              label: "Generate",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_rounded),
              label: "Dashboard",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_rounded),
              label: "Profile",
            ),
          ]
              : const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded),
              label: "Home",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.qr_code_scanner_rounded),
              label: "Scan",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_rounded),
              label: "Dashboard",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_rounded),
              label: "Profile",
            ),
          ],
        ),
      ),
    );
  }
}

/// GENERATE QR SCREEN FOR TEACHER


class GenerateQRScreen extends StatefulWidget {
  const GenerateQRScreen({super.key});

  @override
  State<GenerateQRScreen> createState() => _GenerateQRScreenState();
}

class _GenerateQRScreenState extends State<GenerateQRScreen> {
  String? qrUrl;
  // This line requires the 'Subject' class to be defined and visible.
  List<Subject> subjects = [];
  String? selectedSubjectId;

  bool _isLoadingSubjects = true;
  bool _isGeneratingQr = false;
  String? _error;

  // Make sure this IP address is correct for your network.
  final String _baseUrl = "http://10.87.184.134:5000";

  @override
  void initState() {
    super.initState();
    loadSubjects();
  }

  Future<void> loadSubjects() async {
    setState(() {
      _isLoadingSubjects = true;
      _error = null;
    });
    try {
      final response = await http.get(Uri.parse("$_baseUrl/teacher/subjects"))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          subjects = data
              .map((json) => Subject.fromJson(json as Map<String, dynamic>))
              .toList();
        });
      } else {
        setState(() {
          _error = "Error fetching subjects: Status ${response.statusCode}";
        });
      }
    } on TimeoutException {
      setState(() {
        _error = "Connection timed out. Please check your network.";
      });
    } catch (e) {
      setState(() {
        _error = "Connection Failed. Is the server running at $_baseUrl?";
      });
      print("Exception while fetching subjects: $e");
    } finally {
      setState(() {
        _isLoadingSubjects = false;
      });
    }
  }

  Future<void> generateQr() async {
    if (selectedSubjectId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a subject first")),
      );
      return;
    }

    setState(() { _isGeneratingQr = true; qrUrl = null; _error = null; });

    try {
      final response = await http.post(
        Uri.parse("$_baseUrl/teacher/generate_qr"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"session_id": selectedSubjectId, "phase": 1}),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() { qrUrl = data["qr_url"]; });
      } else {
        setState(() { _error = "Error generating QR: ${response.body}"; });
      }
    } on TimeoutException {
      setState(() {
        _error = "Connection timed out. Please check your network.";
      });
    } catch (e) {
      setState(() { _error = "Connection Failed. Could not generate QR."; });
    } finally {
      setState(() { _isGeneratingQr = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Generate QR"),
        backgroundColor: const Color(0xFF6366F1),
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isLoadingSubjects)
              const Center(child: CircularProgressIndicator())
            else if (subjects.isNotEmpty)
              DropdownButtonFormField<String>(
                value: selectedSubjectId,
                hint: const Text("Select a Subject"),
                // This block also needs 'Subject' to be a known type.
                items: subjects.map((subject) {
                  return DropdownMenuItem(
                      value: subject.id,
                      child: Text(subject.name)
                  );
                }).toList(),
                onChanged: (val) {
                  setState(() {
                    selectedSubjectId = val;
                  });
                },
                decoration: const InputDecoration(
                  labelText: "Select Subject",
                  border: OutlineInputBorder(),
                ),
              )
            else
              Center(
                child: Column(
                  children: [
                    const Text("No subjects found from the server."),
                    const SizedBox(height: 10),
                    if (_error != null)
                      Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
                  ],
                ),
              ),

            const SizedBox(height: 20),

            ElevatedButton.icon(
              onPressed: _isGeneratingQr || _isLoadingSubjects ? null : generateQr,
              icon: const Icon(Icons.qr_code_2_rounded),
              label: const Text("Generate QR Code"),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),

            const SizedBox(height: 30),

            Expanded(
              child: Center(
                child: _isGeneratingQr
                    ? const CircularProgressIndicator()
                    : qrUrl != null
                    ? Image.network(qrUrl!)
                    : const Text("QR code will appear here", style: TextStyle(color: Colors.grey)),
              ),
            ),

            if (_error != null && !_isLoadingSubjects && subjects.isEmpty)
              Container() // Hide duplicate error message if no subjects were loaded
            else if(_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16.0),
                child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
              ),
          ],
        ),
      ),
    );
  }
}




/// IMPROVED SCAN SCREEN (Student) - QR Code Scanner

/// REAL SCAN SCREEN with camera (using qr_code_scanner)

class QRScannerPage extends StatefulWidget {
  const QRScannerPage({super.key, required CameraDescription camera});

  @override
  State<QRScannerPage> createState() => _QRScannerPageState();
}

class _QRScannerPageState extends State<QRScannerPage> with WidgetsBindingObserver {
  final MobileScannerController qrController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
  );

  // NEW: A separate controller just for taking pictures
  CameraController? _pictureCameraController;

  bool _isFlashOn = false;
  bool _isProcessingFace = false;
  String? _scannedQrPayload;
  double _zoomLevel = 0.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Start initializing the camera for picture taking in the background
    _initializePictureCamera();
  }

  // NEW: Initializes the controller for the 'camera' package
  Future<void> _initializePictureCamera() async {
    if (cameras.isEmpty) {
      print("Error: No cameras found.");
      return;
    }
    // We prefer the front camera for face recognition
    final frontCamera = cameras.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first, // Fallback to the first available camera
    );

    _pictureCameraController = CameraController(
      frontCamera,
      ResolutionPreset.high,
      enableAudio: false,
    );

    try {
      await _pictureCameraController!.initialize();
    } catch (e) {
      print("Error initializing picture camera: $e");
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      if (!qrController.isStarting) qrController.start();
      // Also re-initialize the picture camera if it's not ready
      if (_pictureCameraController == null || !_pictureCameraController!.value.isInitialized) {
        _initializePictureCamera();
      }
    } else {
      qrController.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    qrController.dispose();
    _pictureCameraController?.dispose();
    super.dispose();
  }

  void _onQRDetect(BarcodeCapture capture) {
    if (_scannedQrPayload != null) return;
    final rawValue = capture.barcodes.first.rawValue;
    if (rawValue != null) {
      qrController.stop();
      setState(() { _scannedQrPayload = rawValue; });
      _showStatusDialog("QR Scanned!", "QR code captured. Now recognize your face.", Colors.blue);
    }
  }

  // ✅ FINAL WORKING VERSION: Uses the 'camera' package to take the picture
  Future<void> _takePictureAndRecognize() async {
    // Check if the separate picture camera is ready
    if (_isProcessingFace || _pictureCameraController == null || !_pictureCameraController!.value.isInitialized) {
      _showStatusDialog("Camera Not Ready", "The camera is initializing. Please wait a moment and try again.", Colors.orange);
      return;
    }
    setState(() { _isProcessingFace = true; });

    try {
      // 1. Take the picture using the reliable camera controller
      final XFile imageFile = await _pictureCameraController!.takePicture();

      // 2. Send the file to the backend
      final request = http.MultipartRequest('POST', Uri.parse("$API_BASE_URL/student/scan_face"));
      request.files.add(await http.MultipartFile.fromPath(
        'file',
        imageFile.path,
        contentType: MediaType('image', 'jpeg'),
      ));

      final response = await request.send();
      final respStr = await response.stream.bytesToString();
      final data = jsonDecode(respStr);

      if (mounted) {
        if (response.statusCode == 200) {
          final studentId = data["student"] ?? "Unknown";
          final message = data["message"] ?? "Face recognized";
          _showStatusDialog("Success!", "$message for $studentId", Colors.green, onClose: _resetScanner);
        } else {
          final errorMessage = data["detail"] ?? data["message"] ?? "Recognition failed";
          _showStatusDialog("Recognition Failed", errorMessage, Colors.orange, onClose: _resetScanner);
        }
      }
    } catch (e) {
      if (mounted) {
        _showStatusDialog("Error", "Could not complete request: $e", Colors.red, onClose: _resetScanner);
      }
    } finally {
      if (mounted) {
        setState(() { _isProcessingFace = false; });
      }
    }
  }

  // These functions control the QR scanner preview
  void _toggleFlash() => setState(() { _isFlashOn = !_isFlashOn; qrController.toggleTorch(); });
  void _flipCamera() => qrController.switchCamera();

  void _resetScanner() {
    setState(() {
      _scannedQrPayload = null;
      _zoomLevel = 0.0;
    });
    qrController.setZoomScale(0.0);
    qrController.start();
  }

  void _showStatusDialog(String title, String message, Color color, {VoidCallback? onClose}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(children: [
          Icon(color == Colors.green ? Icons.check_circle : Icons.info, color: color),
          const SizedBox(width: 10),
          Text(title, style: TextStyle(color: color)),
        ]),
        content: Text(message),
        actions: [TextButton(child: const Text('OK'), onPressed: () { Navigator.of(ctx).pop(); onClose?.call(); })],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const double cameraPreviewSize = 300.0;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(_scannedQrPayload == null ? 'Scan QR Code' : 'Recognize Face'),
        backgroundColor: const Color(0xFF00897B),
        elevation: 0,
      ),
      body: Column(
        children: [
          const Spacer(flex: 2),
          SizedBox(
            width: cameraPreviewSize,
            height: cameraPreviewSize,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20.0),
              // The MobileScanner is always used for the visual preview
              child: MobileScanner(
                controller: qrController,
                onDetect: _onQRDetect,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40.0),
            child: Row(
              children: [
                const Icon(Icons.zoom_out, color: Colors.grey),
                Expanded(
                  child: Slider(
                    value: _zoomLevel,
                    min: 0.0,
                    max: 1.0,
                    activeColor: const Color(0xFF00897B),
                    onChanged: (value) {
                      setState(() { _zoomLevel = value; qrController.setZoomScale(value); });
                    },
                  ),
                ),
                const Icon(Icons.zoom_in, color: Colors.grey),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _buildActionButtons(),
          const Spacer(flex: 3),
        ],
      ),


    );
  }

  Widget _buildActionButtons() {
    if (_scannedQrPayload == null) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildIconButton(icon: _isFlashOn ? Icons.flash_on : Icons.flash_off, label: 'Flash', onPressed: _toggleFlash),
          const SizedBox(width: 30),
          _buildIconButton(icon: Icons.flip_camera_ios_outlined, label: 'Flip', onPressed: _flipCamera),
        ],
      );
    } else {
      return Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildIconButton(icon: Icons.flip_camera_ios_outlined, label: 'Flip Camera', onPressed: _flipCamera),
              const SizedBox(width: 20),
              ElevatedButton.icon(
                onPressed: _isProcessingFace ? null : _takePictureAndRecognize,
                icon: _isProcessingFace
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.camera_alt, color: Colors.white),
                label: const Text("Recognize Face", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: _isProcessingFace ? null : _resetScanner,
            child: const Text("Scan a different QR code", style: TextStyle(color: Colors.grey)),
          )
        ],
      );
    }
  }

  Widget _buildIconButton({required IconData icon, required String label, required VoidCallback onPressed}) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.white, size: 20),
      label: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF00897B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      ),
    );
  }
}


class AttendanceRecord {
  final String id;
  final String className;
  final String teacherName;
  final DateTime timestamp;
  final AttendancesStatus status;

  AttendanceRecord({
    required this.id,
    required this.className,
    required this.teacherName,
    required this.timestamp,
    required this.status,
  });
}

enum AttendancesStatus { present, absent, late, excellent, good, poor }


/// UNIVERSAL DASHBOARD SCREEN
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Dashboard")),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
          ),
        ),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _statCard(
              title: "Today's Attendance",
              value: "92%",
              color: const Color(0xFF10B981),
              icon: Icons.today_rounded,
            ),
            _statCard(
              title: "Classes This Month",
              value: "18",
              color: const Color(0xFF6366F1),
              icon: Icons.school_rounded,
            ),
            _statCard(
              title: "Upcoming Classes",
              value: "5",
              color: const Color(0xFFF59E0B),
              icon: Icons.schedule_rounded,
            ),
            const SizedBox(height: 30),
            const Text(
              "Quick Actions",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1F2937),
              ),
            ),
            const SizedBox(height: 16),
            _actionCard(
              icon: Icons.qr_code_scanner_rounded,
              text: "Scan Attendance QR",
              color: const Color(0xFF10B981),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => QRScannerPage(camera: cameras.first),
                  ),
                );

              },
            ),
            _actionCard(
              icon: Icons.analytics_rounded,
              text: "View Analytics",
              color: const Color(0xFF6366F1),
              onTap: () {},
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard({
    required String title,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                // ignore: deprecated_member_use
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF6B7280),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionCard({
    required IconData icon,
    required String text,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            // ignore: deprecated_member_use
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color),
        ),
        title: Text(
          text,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: Color(0xFF1F2937),
          ),
        ),
        trailing: Icon(
          Icons.arrow_forward_ios_rounded,
          size: 16,
          color: Colors.grey[400],
        ),
        onTap: onTap,
      ),
    );
  }
}

/// UNIVERSAL PROFILE SCREEN
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const String userName = "John Doe";
    const String userEmail = "johndoe@example.com";
    const String userRole = "Student";

    return Scaffold(
      appBar: AppBar(title: const Text("Profile")),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
          ),
        ),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Profile Header
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    // ignore: deprecated_member_use
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 20,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                      ),
                      borderRadius: BorderRadius.circular(25),
                    ),
                    child: Center(
                      child: Text(
                        userName[0],
                        style: const TextStyle(
                          fontSize: 40,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    userName,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    userEmail,
                    style: const TextStyle(
                      color: Color(0xFF6B7280),
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      // ignore: deprecated_member_use
                      color: const Color(0xFF6366F1).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      userRole,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6366F1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Options
            _profileOption(
              icon: Icons.edit_rounded,
              text: "Edit Profile",
              color: const Color(0xFF6366F1),
              onTap: () {},
            ),
            _profileOption(
              icon: Icons.lock_rounded,
              text: "Change Password",
              color: const Color(0xFF10B981),
              onTap: () {},
            ),
            _profileOption(
              icon: Icons.notifications_rounded,
              text: "Notifications",
              color: const Color(0xFFF59E0B),
              onTap: () {},
            ),
            _profileOption(
              icon: Icons.help_rounded,
              text: "Help & Support",
              color: const Color(0xFF8B5CF6),
              onTap: () {},
            ),
            _profileOption(
              icon: Icons.logout_rounded,
              text: "Logout",
              color: const Color(0xFFEF4444),
              onTap: () {
                Navigator.pushReplacementNamed(context, "/login");
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _profileOption({
    required IconData icon,
    required String text,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            // ignore: deprecated_member_use
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color),
        ),
        title: Text(
          text,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: Color(0xFF1F2937),
          ),
        ),
        trailing: Icon(
          Icons.arrow_forward_ios_rounded,
          size: 16,
          color: Colors.grey[400],
        ),
        onTap: onTap,
      ),
    );
  }
}

/// STUDENT HOME SCREEN with Quick Routine Block
// ✅ make sure this exists

class StudentHomeScreen extends StatefulWidget {
  // The cameras list is no longer needed here as MeetingScreen handles it.
  const StudentHomeScreen({super.key});

  @override
  _StudentHomeScreenState createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  void _showJoinRoomDialog() {
    final roomIdController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Join a Class'),
          content: TextField(
            controller: roomIdController,
            decoration: InputDecoration(
              hintText: 'Paste Room ID here',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final roomId = roomIdController.text.trim();
                if (roomId.isNotEmpty) {
                  Navigator.pop(context); // Close dialog
                  // --- MODIFICATION: Navigate to our functional MeetingScreen ---
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => MeetingScreen(
                        meetingId: roomId,
                      ),
                    ),
                  );
                }
              },
              child: const Text('Join'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFF4F6F8),
        elevation: 0,
        title: const Text('Home',
            style:
            TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        foregroundColor: Colors.black,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Good Morning!',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.black)),
              const SizedBox(height: 8),
              Text("Here's your schedule for today",
                  style: TextStyle(fontSize: 16, color: Colors.grey[600])),
              const SizedBox(height: 30),
              _buildScheduleCard(),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showJoinRoomDialog,
        icon: const Icon(Icons.video_call, color: Colors.white),
        label: const Text('Join Class',
            style:
            TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF6A1B9A),
      ),
    );
  }

  Widget _buildScheduleCard() {
    return Container(
      padding: const EdgeInsets.all(24.0),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF8A2BE2), Color(0xFF6A1B9A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.deepPurple.withOpacity(0.3),
            spreadRadius: 2,
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text('No classes scheduled for today',
              style: TextStyle(color: Colors.white, fontSize: 16)),
        ],
      ),
    );
  }
}


/// Calendar Routine Page
class CalendarRoutinePage extends StatefulWidget {
  final Map<String, List<Map<String, String>>> routines;
  final DateTime initialDay;

  const CalendarRoutinePage({
    super.key,
    required this.routines,
    required this.initialDay,
  });

  @override
  State<CalendarRoutinePage> createState() => _CalendarRoutinePageState();
}

class _CalendarRoutinePageState extends State<CalendarRoutinePage> {
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    _selectedDay = widget.initialDay;
  }

  @override
  Widget build(BuildContext context) {
    List<String> daysOfWeek = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
    String dayName = DateFormat('EEEE').format(_selectedDay);

    return Scaffold(
      appBar: AppBar(title: const Text("Weekly Schedule")),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
          ),
        ),
        child: Column(
          children: [
            SafeArea(
              bottom: false,
              child: SizedBox(
                height: 90,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  itemCount: daysOfWeek.length,
                  itemBuilder: (context, index) {
                    final day = daysOfWeek[index];
                    final isSelected = day == dayName;
                    final hasSchedules = widget.routines[day]?.isNotEmpty == true;

                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          int todayIndex = DateTime.now().weekday - 1;
                          int newIndex = index;
                          int diff = newIndex - todayIndex;
                          _selectedDay = DateTime.now().add(Duration(days: diff));
                        });
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(
                          gradient: isSelected
                              ? const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)])
                              : null,
                          color: isSelected ? null : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: isSelected
                                  ? const Color(0xFF6366F1).withOpacity(0.3)
                                  : Colors.black.withOpacity(0.05),
                              blurRadius: isSelected ? 15 : 10,
                              offset: Offset(0, isSelected ? 6 : 3),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              day.substring(0, 3),
                              style: TextStyle(
                                color: isSelected ? Colors.white : const Color(0xFF6B7280),
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                            if (hasSchedules) ...[
                              const SizedBox(height: 4),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: isSelected ? Colors.white.withOpacity(0.8) : const Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                "$dayName's Schedule",
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: widget.routines[dayName]?.isNotEmpty == true
                  ? ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: widget.routines[dayName]?.length ?? 0,
                itemBuilder: (context, index) {
                  final cls = widget.routines[dayName]![index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 20,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(20),
                      leading: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF6366F1),
                              Color(0xFF8B5CF6),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.school_rounded,
                          color: Colors.white,
                        ),
                      ),
                      title: Text(
                        cls["subject"]!,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      subtitle: Text(
                        cls["time"]!,
                        style: const TextStyle(
                          color: Color(0xFF6B7280),
                          fontSize: 14,
                        ),
                      ),
                    ),
                  );
                },
              )
                  : Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: const Color(0xFF6B7280).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: const Icon(Icons.free_breakfast_rounded, size: 50, color: Color(0xFF6B7280)),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      "No classes scheduled",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                    const Text(
                      "Enjoy your free day!",
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.pop(context, _selectedDay),
        backgroundColor: const Color(0xFF10B981),
        icon: const Icon(Icons.check_rounded, color: Colors.white),
        label: const Text("Done", style: TextStyle(color: Colors.white)),
      ),
    );
  }
}

/// ENHANCED TEACHER DASHBOARD SCREEN - Updated to match the provided style
class TeacherDashboardScreen extends StatefulWidget {
  const TeacherDashboardScreen({super.key});

  @override
  State<TeacherDashboardScreen> createState() => _TeacherDashboardScreenState();
}

class _TeacherDashboardScreenState extends State<TeacherDashboardScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  final List<ClassInfo> _classes = [
    ClassInfo(
        id: "cse1",
        name: "CSE 1st Year",
        subject: "Data Structures",
        status: "Ongoing",
        color: Colors.green,
        studentsCount: 45,
        attendanceRate: 92),
    ClassInfo(
        id: "cse2",
        name: "CSE 2nd Year",
        subject: "Algorithms",
        status: "Upcoming",
        color: Colors.orange,
        studentsCount: 38,
        attendanceRate: 85),
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  // --- INTEGRATED LOGIC FROM THE GUIDE ---

  String _generateMeetingId() {
    var random = Random();
    String part1 = (100 + random.nextInt(900)).toString();
    String part2 = (100 + random.nextInt(900)).toString();
    String part3 = (100 + random.nextInt(900)).toString();
    return '$part1-$part2-$part3';
  }

  void _startNewClass(BuildContext context) {
    final String meetingId = _generateMeetingId();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Class Created!', textAlign: TextAlign.center),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Share this code with your students to join:',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      meetingId,
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: meetingId));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Meeting ID Copied!')),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.spaceBetween,
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () => Navigator.of(context).pop(),
            ),
            ElevatedButton(
              child: const Text('Start Class Now'),
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MeetingScreen(meetingId: meetingId),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Teacher's Home"),
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.black87,
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildWelcomeCard(),
              const SizedBox(height: 24),
              _buildQuickActions(),
              const SizedBox(height: 24),
              _buildClassesSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeCard() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Welcome back, Teacher!",
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  "Ready to manage your classes today?",
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.white.withOpacity(0.9),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "${_classes.length} Active Classes",
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.school_rounded,
                size: 40, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => _startNewClass(context),
            icon: const Icon(Icons.video_call_rounded, size: 20),
            label: const Text("Start Class"),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 5,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.qr_code_2_rounded, size: 20),
            label: const Text("Generate QR"),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildClassesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Your Classes",
          style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1F2937)),
        ),
        const SizedBox(height: 16),
        ..._classes.map((classInfo) => _buildClassCard(classInfo)).toList(),
      ],
    );
  }

  Widget _buildClassCard(ClassInfo classInfo) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    classInfo.name,
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    classInfo.subject,
                    style: const TextStyle(
                        fontSize: 14, color: Color(0xFF6B7280)),
                  ),
                ],
              ),
            ),
            Container(
              padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: classInfo.color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                classInfo.status,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: classInfo.color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- The Meeting Screen ---
class MeetingScreen extends StatefulWidget {
  final String meetingId;
  const MeetingScreen({super.key, required this.meetingId});

  @override
  State<MeetingScreen> createState() => _MeetingScreenState();
}

class _MeetingScreenState extends State<MeetingScreen> {
  late IO.Socket socket;
  final _localRenderer = RTCVideoRenderer();
  MediaStream? _localStream;
  final Map<String, RTCPeerConnection> _peerConnections = {};
  final Map<String, RTCVideoRenderer> _remoteRenderers = {};
  bool isMicOn = true;
  bool isCameraOn = true;
  Offset _pipPosition = const Offset(20.0, 20.0);

  @override
  void initState() {
    super.initState();
    initRenderers();
    _connectToServer();
  }

  Future<void> initRenderers() async {
    await _localRenderer.initialize();
  }

  void _connectToServer() {
    socket = IO.io(SERVER_URL, <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': false,
    });

    socket.connect();

    socket.onConnect((_) async {
      print('Socket connected: ${socket.id}');
      await _startLocalStream();
      socket.emit('join', {'room': widget.meetingId});
    });

    // New user receives list of existing peers
    socket.on('existing-users', (data) {
      try {
        final peers = (data['peers'] as List).map((e) => e.toString()).toList();
        print('[signal] existing-users: $peers');
        for (final sid in peers) {
          // New client initiates offer to each existing peer
          _createPeerConnection(sid, isOffer: true);
        }
      } catch (e) {
        print('Error processing existing-users: $e');
      }
    });

    // Existing users are notified someone joined -> create PC and wait for offer
    socket.on('user-joined', (data) {
      final sid = data['sid']?.toString();
      if (sid == null) return;
      print('[signal] user-joined: $sid');
      _createPeerConnection(sid, isOffer: false);
    });

    socket.on('offer', (data) async {
      final sid = data['sid']?.toString();
      final offer = data['offer'];
      if (sid == null || offer == null) return;
      print('[signal] offer from $sid');
      await _createPeerConnection(sid, isOffer: false);
      await _peerConnections[sid]?.setRemoteDescription(
        RTCSessionDescription(offer['sdp'], offer['type']),
      );
      await _createAnswer(sid);
    });

    socket.on('answer', (data) async {
      final sid = data['sid']?.toString();
      final answer = data['answer'];
      if (sid == null || answer == null) return;
      print('[signal] answer from $sid');
      await _peerConnections[sid]?.setRemoteDescription(
        RTCSessionDescription(answer['sdp'], answer['type']),
      );
    });

    socket.on('ice-candidate', (data) {
      final sid = data['sid']?.toString();
      final candidate = data['candidate'];
      if (sid == null || candidate == null) return;
      try {
        _peerConnections[sid]?.addCandidate(
          RTCIceCandidate(candidate['candidate'], candidate['sdpMid'],
              candidate['sdpMLineIndex']),
        );
        print('[signal] added ice from $sid');
      } catch (e) {
        print('Error adding ICE candidate: $e');
      }
    });

    socket.on('user-left', (data) {
      final sid = data['sid']?.toString();
      if (sid == null) return;
      print('[signal] user-left: $sid');
      _remoteRenderers[sid]?.dispose();
      _remoteRenderers.remove(sid);
      _peerConnections[sid]?.close();
      _peerConnections.remove(sid);
      if (mounted) setState(() {});
    });

    socket.on('connect_error', (err) => print('connect_error: $err'));
    socket.on('error', (err) => print('socket error: $err'));
  }

  Future<void> _startLocalStream() async {
    final constraints = <String, dynamic>{
      'audio': true,
      'video': {'facingMode': 'user'}
    };
    try {
      final stream = await navigator.mediaDevices.getUserMedia(constraints);
      _localRenderer.srcObject = stream;
      _localStream = stream;
      if (mounted) setState(() {});
    } catch (e) {
      print('Error getting user media: $e');
    }
  }

  Future<RTCPeerConnection> _createRtcConfig() async {
    final configuration = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        // Add TURN server here if you have one:
        // {'urls': 'turn:TURN_SERVER:3478', 'username': 'user', 'credential': 'pass'},
      ]
    };
    final pc = await createPeerConnection(configuration, {});

    // add local tracks
    if (_localStream != null) {
      for (final t in _localStream!.getTracks()) {
        pc.addTrack(t, _localStream!);
      }
    }

    return pc;
  }

  Future<void> _createPeerConnection(String sid, {required bool isOffer}) async {
    if (_peerConnections.containsKey(sid)) {
      // Already have this PC
      return;
    }

    final pc = await _createRtcConfig();

    pc.onIceCandidate = (candidate) {
      if (candidate == null) return;
      socket.emit('ice-candidate', {
        'target': sid,
        'candidate': {
          'sdpMLineIndex': candidate.sdpMLineIndex,
          'sdpMid': candidate.sdpMid,
          'candidate': candidate.candidate,
        }
      });
    };

    // PRIMARY remote stream handler
    pc.onTrack = (RTCTrackEvent event) async {
      if (event.streams.isEmpty) {
        print('onTrack with empty streams for $sid');
        return;
      }
      print('onTrack: got remote stream from $sid');
      final renderer = RTCVideoRenderer();
      await renderer.initialize();
      renderer.srcObject = event.streams[0];
      if (mounted) {
        setState(() {
          _remoteRenderers[sid] = renderer;
        });
      }
    };

    // Fallback for older libs
    pc.onAddStream = (MediaStream stream) async {
      print('onAddStream for $sid');
      final renderer = RTCVideoRenderer();
      await renderer.initialize();
      renderer.srcObject = stream;
      if (mounted) {
        setState(() {
          _remoteRenderers[sid] = renderer;
        });
      }
    };

    pc.onConnectionState = (state) {
      print('Peer($sid) connectionState: $state');
    };

    _peerConnections[sid] = pc;

    if (isOffer) {
      try {
        final offer = await pc.createOffer();
        await pc.setLocalDescription(offer);
        socket.emit('offer', {
          'target': sid,
          'offer': {'sdp': offer.sdp, 'type': offer.type},
        });
        print('[signal] offer sent to $sid');
      } catch (e) {
        print('Error creating offer: $e');
      }
    }
  }

  Future<void> _createAnswer(String sid) async {
    final pc = _peerConnections[sid];
    if (pc == null) {
      print('No PC to create answer for $sid');
      return;
    }
    try {
      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);
      socket.emit('answer', {
        'target': sid,
        'answer': {'sdp': answer.sdp, 'type': answer.type}
      });
      print('[signal] answer sent to $sid');
    } catch (e) {
      print('Error creating answer: $e');
    }
  }

  @override
  void dispose() {
    _localRenderer.dispose();
    _localStream?.getTracks().forEach((t) => t.stop());
    _peerConnections.forEach((_, pc) => pc.close());
    _remoteRenderers.forEach((_, r) => r.dispose());
    try {
      socket.dispose();
    } catch (_) {}
    super.dispose();
  }

  void _toggleMic() {
    if (_localStream != null && _localStream!.getAudioTracks().isNotEmpty) {
      final t = _localStream!.getAudioTracks()[0];
      setState(() {
        isMicOn = !isMicOn;
        t.enabled = isMicOn;
      });
    }
  }

  void _toggleCamera() {
    if (_localStream != null && _localStream!.getVideoTracks().isNotEmpty) {
      final t = _localStream!.getVideoTracks()[0];
      setState(() {
        isCameraOn = !isCameraOn;
        t.enabled = isCameraOn;
      });
    }
  }

  void _switchCamera() {
    if (_localStream != null && _localStream!.getVideoTracks().isNotEmpty) {
      try {
        _localStream!.getVideoTracks()[0].switchCamera();
      } catch (e) {
        print('Switch camera error: $e');
      }
    }
  }

  // UI building below (kept similar to yours but stable)
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF202124),
      appBar: AppBar(
        title: Text('Class ID: ${widget.meetingId}'),
        centerTitle: true,
        backgroundColor: const Color(0xFF202124),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _buildMeetingLayout(),
      bottomNavigationBar: _buildControls(),
    );
  }

  Widget _buildMeetingLayout() {
    final hasRemote = _remoteRenderers.isNotEmpty;
    return Stack(
      children: [
        hasRemote ? _buildRemoteVideos() : _buildWaitingView(),
        if (hasRemote)
          Positioned(
            left: _pipPosition.dx,
            top: _pipPosition.dy,
            child: Draggable(
              feedback: _buildLocalPiP(isDragging: true),
              childWhenDragging: Container(),
              onDragEnd: (details) {
                final size = MediaQuery.of(context).size;
                setState(() {
                  _pipPosition = Offset(
                    details.offset.dx.clamp(0, size.width - 120),
                    details.offset.dy.clamp(0, size.height - 180),
                  );
                });
              },
              child: _buildLocalPiP(),
            ),
          ),
      ],
    );
  }

  Widget _buildWaitingView() {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        SizedBox(
          width: 200,
          height: 200,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: RTCVideoView(_localRenderer,
                mirror: true,
                objectFit:
                RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
          ),
        ),
        const SizedBox(height: 20),
        const Text('Waiting for others to join...',
            style: TextStyle(color: Colors.white)),
      ]),
    );
  }

  Widget _buildRemoteVideos() {
    if (_remoteRenderers.length == 1) {
      final sid = _remoteRenderers.keys.first;
      return RTCVideoView(_remoteRenderers[sid]!,
          key: ValueKey(sid),
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover);
    } else {
      return GridView.builder(
        gridDelegate:
        const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 0.75),
        itemCount: _remoteRenderers.length,
        itemBuilder: (context, index) {
          final sid = _remoteRenderers.keys.elementAt(index);
          return Card(
            key: ValueKey(sid),
            clipBehavior: Clip.antiAlias,
            color: Colors.black,
            child: RTCVideoView(_remoteRenderers[sid]!,
                objectFit:
                RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
          );
        },
      );
    }
  }

  Widget _buildLocalPiP({bool isDragging = false}) {
    return Material(
      elevation: isDragging ? 8 : 0,
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 120,
        height: 180,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white38, width: 2)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: isCameraOn
              ? RTCVideoView(_localRenderer,
              mirror: true,
              objectFit:
              RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
              : Container(
              color: Colors.black,
              child: const Center(
                  child:
                  Icon(Icons.videocam_off, color: Colors.white))),
        ),
      ),
    );
  }

  Widget _buildControls() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
      color: const Color(0xFF202124),
      child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            _buildControlButton(
                icon: isMicOn ? Icons.mic : Icons.mic_off,
                label: 'Mute',
                onPressed: _toggleMic,
                backgroundColor:
                isMicOn ? Colors.grey.shade700 : Colors.red),
            _buildControlButton(
                icon: isCameraOn ? Icons.videocam : Icons.videocam_off,
                label: 'Camera',
                onPressed: _toggleCamera,
                backgroundColor:
                isCameraOn ? Colors.grey.shade700 : Colors.red),
            _buildControlButton(
                icon: Icons.flip_camera_ios,
                label: 'Switch',
                onPressed: _switchCamera,
                backgroundColor: Colors.grey.shade700),
            _buildControlButton(
                icon: Icons.call_end,
                label: 'End',
                onPressed: () => Navigator.of(context).pop(),
                backgroundColor: Colors.red),
          ]),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    required Color backgroundColor,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloatingActionButton(
          heroTag: label,
          onPressed: onPressed,
          backgroundColor: backgroundColor,
          child: Icon(icon, color: Colors.white, size: 24),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
      ],
    );
  }
}


// Enhanced data models for Teacher Dashboard
class ClassInfo {
  final String id;
  final String name;
  final String subject;
  final String status;
  final Color color;
  final int studentsCount;
  final int attendanceRate;

  ClassInfo({
    required this.id,
    required this.name,
    required this.subject,
    required this.status,
    required this.color,
    required this.studentsCount,
    required this.attendanceRate,
  });
}

class ClassHistory {
  final String title;
  final String time;
  final int attendance;

  ClassHistory({
    required this.title,
    required this.time,
    required this.attendance,
  });
}

class VideoCallPage extends StatefulWidget {
  final String roomId;
  final bool isCreator;

  const VideoCallPage(
      {super.key, required this.roomId, required this.isCreator});

  @override
  State<VideoCallPage> createState() => _VideoCallPageState();
}

class _VideoCallPageState extends State<VideoCallPage> {
  final _localRenderer = RTCVideoRenderer();
  final _remoteRenderer = RTCVideoRenderer();
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  WebSocketChannel? _channel;
  String? _userId;

  // --- FIX 1: Use a Set to store peer IDs ---
  final Set<String> _otherUserIds = {};
  bool _isMicOn = true;
  bool _isCameraOn = true;

  @override
  void initState() {
    super.initState();
    _userId = const Uuid().v4();
    _initRenderers();
    _connectToSignalingServer();
  }

  Future<void> _initRenderers() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
  }

  Future<void> _connectToSignalingServer() async {
    try {
      final wsUrl = '$_serverWsUrl/ws/${widget.roomId}/$_userId';
      _channel = WebSocketChannel.connect(Uri.parse(wsUrl));

      await _setupPeerConnection();

      _channel!.stream.listen((message) {
        _handleSignalingMessage(jsonDecode(message));
      }, onError: (error) {
        debugPrint('WebSocket Error: $error');
      }, onDone: () {
        debugPrint('WebSocket connection closed');
      });
    } catch (e) {
      debugPrint('Error connecting to signaling server: $e');
    }
  }

  Future<void> _setupPeerConnection() async {
    final configuration = <String, dynamic>{
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
      ]
    };

    _peerConnection = await createPeerConnection(configuration);

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null) {
        // --- FIX 2: Send ICE candidate to all peers ---
        for (final peerId in _otherUserIds) {
          _sendSignalingMessage({
            'type': 'ice',
            'to': peerId,
            'payload': {
              'candidate': candidate.candidate,
              'sdpMid': candidate.sdpMid,
              'sdpMLineIndex': candidate.sdpMLineIndex,
            }
          });
        }
      }
    };

    _peerConnection!.onTrack = (RTCTrackEvent event) {
      if (event.track.kind == 'video' && event.streams.isNotEmpty) {
        setState(() {
          _remoteRenderer.srcObject = event.streams[0];
        });
      }
    };

    _localStream =
    await navigator.mediaDevices.getUserMedia({'audio': true, 'video': true});
    _localStream!.getTracks().forEach((track) {
      _peerConnection!.addTrack(track, _localStream!);
    });

    setState(() {
      _localRenderer.srcObject = _localStream;
    });
  }

  void _handleSignalingMessage(Map<String, dynamic> message) async {
    final type = message['type'];
    final from = message['from'];
    final participants = message['participants'];

    switch (type) {
    // --- FIX 3: Handle the new 'welcome' message from the server ---
      case 'welcome':
        if (participants is List) {
          for (final peerId in participants) {
            _otherUserIds.add(peerId);
            // If we are the creator (teacher), we initiate the call to existing users.
            if (widget.isCreator) {
              _createOffer(peerId);
            }
          }
        }
        break;

      case 'peer-joined':
        _otherUserIds.add(from);
        // The creator (teacher) is responsible for initiating the call to the new peer.
        if (widget.isCreator) {
          _createOffer(from);
        }
        break;

      case 'offer':
        await _peerConnection!.setRemoteDescription(
          RTCSessionDescription(
              message['payload']['sdp'], message['payload']['type']),
        );
        await _createAnswer(from);
        break;

      case 'answer':
        await _peerConnection!.setRemoteDescription(
          RTCSessionDescription(
              message['payload']['sdp'], message['payload']['type']),
        );
        break;

      case 'ice':
        final candidate = message['payload'];
        await _peerConnection!.addCandidate(
          RTCIceCandidate(candidate['candidate'], candidate['sdpMid'],
              candidate['sdpMLineIndex']),
        );
        break;

      case 'peer-left':
        _otherUserIds.remove(from);
        // If the peer that left was the one on screen, clear the remote view.
        // (For a 1-to-1 call, this is sufficient)
        setState(() {
          _remoteRenderer.srcObject = null;
        });
        break;
    }
  }

  // --- FIX 4: `createOffer` now takes a specific peerId to send the offer to ---
  Future<void> _createOffer(String peerId) async {
    if (_peerConnection == null) return;
    RTCSessionDescription description = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(description);
    _sendSignalingMessage({
      'type': 'offer',
      'to': peerId,
      'payload': {'sdp': description.sdp, 'type': description.type},
    });
  }

  // --- FIX 5: `createAnswer` now takes a specific peerId to send the answer to ---
  Future<void> _createAnswer(String peerId) async {
    if (_peerConnection == null) return;
    RTCSessionDescription description = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(description);
    _sendSignalingMessage({
      'type': 'answer',
      'to': peerId,
      'payload': {'sdp': description.sdp, 'type': description.type},
    });
  }

  void _sendSignalingMessage(Map<String, dynamic> message) {
    if (_channel != null) {
      _channel!.sink.add(jsonEncode(message));
    }
  }

  void _toggleMic() {
    if (_localStream != null) {
      final audioTrack = _localStream!.getAudioTracks().first;
      setState(() {
        audioTrack.enabled = !audioTrack.enabled;
        _isMicOn = audioTrack.enabled;
      });
    }
  }

  void _toggleCamera() {
    if (_localStream != null) {
      final videoTrack = _localStream!.getVideoTracks().first;
      setState(() {
        videoTrack.enabled = !videoTrack.enabled;
        _isCameraOn = videoTrack.enabled;
      });
    }
  }

  void _hangUp() {
    _sendSignalingMessage({'type': 'leave'});
    _localStream?.getTracks().forEach((track) => track.stop());
    _peerConnection?.close();
    _channel?.sink.close();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _localStream?.getTracks().forEach((track) => track.stop());
    _peerConnection?.close();
    _channel?.sink.close();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: RTCVideoView(_remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
            ),
            Positioned(
              top: 20,
              right: 20,
              child: SizedBox(
                width: 100,
                height: 150,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: RTCVideoView(_localRenderer,
                      mirror: true,
                      objectFit:
                      RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                ),
              ),
            ),
            Positioned(
              bottom: 30,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  FloatingActionButton(
                    onPressed: _toggleMic,
                    heroTag: 'mic',
                    backgroundColor: _isMicOn ? Colors.white : Colors.grey[800],
                    child: Icon(_isMicOn ? Icons.mic : Icons.mic_off),
                  ),
                  FloatingActionButton(
                    onPressed: _hangUp,
                    heroTag: 'endcall',
                    backgroundColor: Colors.red,
                    child: const Icon(Icons.call_end),
                  ),
                  FloatingActionButton(
                    onPressed: _toggleCamera,
                    heroTag: 'videocam',
                    backgroundColor: _isCameraOn ? Colors.white : Colors.grey[800],
                    child: Icon(_isCameraOn ? Icons.videocam : Icons.videocam_off),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}





/// ENHANCED TEACHER DASHBOARD STATS SCREEN
class TeacherDashboardStatsScreen extends StatefulWidget {
  const TeacherDashboardStatsScreen({super.key});

  @override
  State<TeacherDashboardStatsScreen> createState() => _TeacherDashboardStatsScreenState();
}

class _TeacherDashboardStatsScreenState extends State<TeacherDashboardStatsScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;

  final List<ClassStats> _classStats = [
    ClassStats(
      id: "cse1",
      name: "CSE 1st Year",
      subject: "Data Structures",
      status: "Ongoing",
      color: Colors.green,
      totalClasses: 24,
      completedClasses: 18,
      averageAttendance: 92,
      totalStudents: 45,
      activeStudents: 41,
    ),
    ClassStats(
      id: "cse2",
      name: "CSE 2nd Year",
      subject: "Algorithms",
      status: "Upcoming",
      color: Colors.orange,
      totalClasses: 28,
      completedClasses: 15,
      averageAttendance: 85,
      totalStudents: 38,
      activeStudents: 32,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Class Statistics"),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.analytics_rounded),
            onPressed: () {},
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildOverviewCards(),
              const SizedBox(height: 24),
              const Text(
                "Your Classes",
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 16),
              ..._classStats.map((stats) => _buildDetailedClassCard(stats)).toList(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewCards() {
    final totalStudents = _classStats.fold(0, (sum, stats) => sum + stats.totalStudents);
    final avgAttendance = _classStats.fold(0, (sum, stats) => sum + stats.averageAttendance) ~/ _classStats.length;
    final totalClasses = _classStats.fold(0, (sum, stats) => sum + stats.totalClasses);

    return Row(
      children: [
        Expanded(child: _buildOverviewCard("Total Students", "$totalStudents", Icons.people_rounded, const Color(0xFF6366F1))),
        const SizedBox(width: 12),
        Expanded(child: _buildOverviewCard("Avg Attendance", "$avgAttendance%", Icons.trending_up_rounded, const Color(0xFF10B981))),
        const SizedBox(width: 12),
        Expanded(child: _buildOverviewCard("Total Classes", "$totalClasses", Icons.school_rounded, const Color(0xFFF59E0B))),
      ],
    );
  }

  Widget _buildOverviewCard(String title, String value, IconData icon, Color color) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              // ignore: deprecated_member_use
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF6B7280),
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailedClassCard(ClassStats stats) {
    final progressPercentage = (stats.completedClasses / stats.totalClasses);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _navigateToClassDetails(stats),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        // ignore: deprecated_member_use
                        color: stats.color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.book_rounded,
                        color: stats.color,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stats.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1F2937),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            stats.subject,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        // ignore: deprecated_member_use
                        color: stats.color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        stats.status,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: stats.color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Progress indicator
                Row(
                  children: [
                    const Text(
                      "Course Progress:",
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF374151),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      "${stats.completedClasses}/${stats.totalClasses} classes",
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: progressPercentage,
                  backgroundColor: Colors.grey.shade200,
                  valueColor: AlwaysStoppedAnimation<Color>(stats.color),
                  minHeight: 8,
                ),

                const SizedBox(height: 20),

                // Stats grid
                Row(
                  children: [
                    Expanded(
                      child: _buildStatItem(
                        Icons.people_rounded,
                        "${stats.activeStudents}/${stats.totalStudents}",
                        "Active Students",
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _buildStatItem(
                        Icons.trending_up_rounded,
                        "${stats.averageAttendance}%",
                        "Avg Attendance",
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatItem(IconData icon, String value, String label) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: const Color(0xFF6B7280)),
              const SizedBox(width: 6),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF6B7280),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _navigateToClassDetails(ClassStats stats) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClassAttendanceScreen(
          classId: stats.id,
          className: stats.name,
        ),
      ),
    );
  }
}

// Enhanced class stats model
class ClassStats {
  final String id;
  final String name;
  final String subject;
  final String status;
  final Color color;
  final int totalClasses;
  final int completedClasses;
  final int averageAttendance;
  final int totalStudents;
  final int activeStudents;

  ClassStats({
    required this.id,
    required this.name,
    required this.subject,
    required this.status,
    required this.color,
    required this.totalClasses,
    required this.completedClasses,
    required this.averageAttendance,
    required this.totalStudents,
    required this.activeStudents,
  });
}

/// TEACHER PROFILE SCREEN - IMPROVED
class TeacherProfileScreen extends StatefulWidget {
  const TeacherProfileScreen({super.key});

  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  final String name = "Prof. Niladri";
  final String email = "niladri@college.edu";
  final String department = "Computer Science";
  final String employeeId = "EMP001";

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Profile"),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
            ),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _buildProfileHeader(),
                const SizedBox(height: 24),
                _buildQuickActions(),
                const SizedBox(height: 24),
                _buildProfileOptions(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHeader() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Hero(
            tag: "teacher_avatar",
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                ),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    // ignore: deprecated_member_use
                    color: const Color(0xFF6366F1).withOpacity(0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  name[0],
                  style: const TextStyle(
                    fontSize: 40,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            name,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1F2937),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            email,
            style: const TextStyle(color: Color(0xFF6B7280), fontSize: 16),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildInfoChip(Icons.business, department),
              _buildInfoChip(Icons.badge, employeeId),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        // ignore: deprecated_member_use
        color: const Color(0xFF6366F1).withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF6366F1)),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6366F1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Quick Actions",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1F2937),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildQuickActionButton(
                  icon: Icons.video_call_rounded,
                  label: "Start Class",
                  color: const Color(0xFF10B981),
                  onPressed: () => _showFeatureDialog("Start Online Class"),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildQuickActionButton(
                  icon: Icons.qr_code_2_rounded,
                  label: "Generate QR",
                  color: const Color(0xFF6366F1),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const GenerateQRScreen()),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            // ignore: deprecated_member_use
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileOptions() {
    final options = [
      ProfileOption(
        icon: Icons.edit_rounded,
        title: "Edit Profile",
        subtitle: "Update your personal information",
        color: const Color(0xFF6366F1),
        onTap: () => _showFeatureDialog("Edit Profile"),
      ),
      ProfileOption(
        icon: Icons.analytics_rounded,
        title: "Class Analytics",
        subtitle: "View your teaching statistics",
        color: const Color(0xFF10B981),
        onTap: () => _showFeatureDialog("Class Analytics"),
      ),
      ProfileOption(
        icon: Icons.schedule_rounded,
        title: "My Schedule",
        subtitle: "Manage your class timetable",
        color: const Color(0xFFF59E0B),
        onTap: () => _showFeatureDialog("Schedule Management"),
      ),
      ProfileOption(
        icon: Icons.history_rounded,
        title: "Class History",
        subtitle: "View past class sessions",
        color: const Color(0xFF8B5CF6),
        onTap: () => _showFeatureDialog("Class History"),
      ),
      ProfileOption(
        icon: Icons.settings_rounded,
        title: "Preferences",
        subtitle: "Notification & app settings",
        color: const Color(0xFF64748B),
        onTap: () => _showFeatureDialog("Settings"),
      ),
      ProfileOption(
        icon: Icons.help_outline_rounded,
        title: "Help & Support",
        subtitle: "Get help and contact support",
        color: const Color(0xFF06B6D4),
        onTap: () => _showFeatureDialog("Help & Support"),
      ),
      ProfileOption(
        icon: Icons.logout_rounded,
        title: "Logout",
        subtitle: "Sign out of your account",
        color: const Color(0xFFEF4444),
        onTap: () => _showLogoutDialog(),
      ),
    ];

    return Column(
      children: options
          .map((option) => _buildProfileOptionTile(option))
          .toList(),
    );
  }

  Widget _buildProfileOptionTile(ProfileOption option) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.04),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: option.onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    // ignore: deprecated_member_use
                    color: option.color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(option.icon, color: option.color, size: 24),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      if (option.subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          option.subtitle!,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: Colors.grey[400],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showFeatureDialog(String feature) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                // ignore: deprecated_member_use
                color: const Color(0xFF6366F1).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.construction_rounded,
                color: Color(0xFF6366F1),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(feature, style: const TextStyle(fontSize: 18)),
            ),
          ],
        ),
        content: const Text(
          "This feature is coming soon! We're working hard to bring you the best experience.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Got it"),
          ),
        ],
      ),
    );
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: Color(0xFFEF4444)),
            SizedBox(width: 12),
            Text("Logout"),
          ],
        ),
        content: const Text("Are you sure you want to logout?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pushReplacementNamed(context, "/login");
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text("Logout"),
          ),
        ],
      ),
    );
  }
}

class ProfileOption {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback onTap;

  ProfileOption({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.color,
    required this.onTap,
  });
}

/// ADMIN DASHBOARD (HOME) - IMPROVED
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with TickerProviderStateMixin {
  late AnimationController _staggerController;
  final List<AnimationController> _cardControllers = [];

  final List<AdminAction> _adminActions = [
    AdminAction(
      icon: Icons.analytics_rounded,
      title: "Analytics Dashboard",
      subtitle: "View comprehensive attendance analytics",
      color: const Color(0xFF6366F1),
      route: "/analytics",
    ),
    AdminAction(
      icon: Icons.download_rounded,
      title: "Export Reports",
      subtitle: "Generate and download attendance reports",
      color: const Color(0xFF10B981),
      action: "export",
    ),
    AdminAction(
      icon: Icons.manage_accounts_rounded,
      title: "User Management",
      subtitle: "Manage students, teachers, and staff",
      color: const Color(0xFF8B5CF6),
      route: "/manage",
    ),
    AdminAction(
      icon: Icons.schedule_rounded,
      title: "Schedule Management",
      subtitle: "Configure class schedules and timetables",
      color: const Color(0xFFF59E0B),
      route: "/schedule",
    ),
    AdminAction(
      icon: Icons.settings_applications_rounded,
      title: "System Settings",
      subtitle: "Configure app-wide settings and preferences",
      color: const Color(0xFF64748B),
      route: "/settings",
    ),
    AdminAction(
      icon: Icons.notifications_active_rounded,
      title: "Notifications",
      subtitle: "Send announcements and alerts",
      color: const Color(0xFFEF4444),
      action: "notifications",
    ),
  ];

  @override
  void initState() {
    super.initState();
    _staggerController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );

    for (int i = 0; i < _adminActions.length; i++) {
      _cardControllers.add(
        AnimationController(
          duration: const Duration(milliseconds: 300),
          vsync: this,
        ),
      );
    }

    _animateCards();
  }

  void _animateCards() async {
    for (int i = 0; i < _cardControllers.length; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
      if (mounted) {
        _cardControllers[i].forward();
      }
    }
  }

  @override
  void dispose() {
    _staggerController.dispose();
    for (final controller in _cardControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Admin Dashboard"),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => _showNotificationDialog(),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
          ),
        ),
        child: RefreshIndicator(
          onRefresh: () async {
            await Future.delayed(const Duration(seconds: 1));
            // Refresh data
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildWelcomeHeader(),
                const SizedBox(height: 24),
                _buildQuickStats(),
                const SizedBox(height: 24),
                _buildActionGrid(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeHeader() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: const Color(0xFF6366F1).withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Welcome back, Admin!",
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "Manage your attendance system efficiently",
                  style: TextStyle(
                    fontSize: 16,
                    // ignore: deprecated_member_use
                    color: Colors.white.withOpacity(0.9),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              // ignore: deprecated_member_use
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.admin_panel_settings_rounded,
              size: 40,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStats() {
    final stats = [
      {
        "title": "Total Users",
        "value": "1,247",
        "icon": Icons.people,
        "color": Color(0xFF10B981),
      },
      {
        "title": "Active Classes",
        "value": "42",
        "icon": Icons.class_,
        "color": Color(0xFF6366F1),
      },
      {
        "title": "Today's Attendance",
        "value": "89%",
        "icon": Icons.today,
        "color": Color(0xFFF59E0B),
      },
    ];

    return Row(
      children: stats
          .map(
            (stat) => Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  // ignore: deprecated_member_use
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    // ignore: deprecated_member_use
                    color: (stat["color"] as Color).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    stat["icon"] as IconData,
                    color: stat["color"] as Color,
                    size: 24,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  stat["value"] as String,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: stat["color"] as Color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  stat["title"] as String,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      )
          .toList(),
    );
  }

  Widget _buildActionGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Management Tools",
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1F2937),
          ),
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            mainAxisExtent: 180, // FIX: instead of childAspectRatio
          ),
          itemCount: _adminActions.length,
          itemBuilder: (context, index) {
            return ScaleTransition(
              scale: Tween<double>(begin: 0.8, end: 1.0).animate(
                CurvedAnimation(
                  parent: _cardControllers[index],
                  curve: Curves.elasticOut,
                ),
              ),
              child: _buildActionCard(_adminActions[index]),
            );
          },
        ),
      ],
    );
  }

  Widget _buildActionCard(AdminAction action) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _handleActionTap(action),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                // ignore: deprecated_member_use
                color: Colors.black.withOpacity(0.06),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  // ignore: deprecated_member_use
                  color: action.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(action.icon, color: action.color, size: 28),
              ),
              const Spacer(),
              Text(
                action.title,
                maxLines: 1, // Prevent overflow
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                action.subtitle,
                maxLines: 2, // Limit subtitle lines
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF6B7280),
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleActionTap(AdminAction action) {
    if (action.route != null) {
      switch (action.route) {
        case "/manage":
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ManageScreen()),
          );
          break;
        case "/schedule":
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ManageScheduleScreen()),
          );
          break;
        case "/analytics":
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AnalyticsScreen()),
          );
          break;
        case "/settings":
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SettingsScreen()),
          );
          break;
      }
    } else if (action.action != null) {
      switch (action.action) {
        case "export":
          _showExportDialog();
          break;
        case "notifications":
          _showNotificationDialog();
          break;
      }
    }
  }

  void _showExportDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.download_rounded, color: Color(0xFF10B981)),
            SizedBox(width: 12),
            Text("Export Reports"),
          ],
        ),
        content: const Text("Choose the type of report you want to export:"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              // Handle export logic
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
            ),
            child: const Text("Export"),
          ),
        ],
      ),
    );
  }

  void _showNotificationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.notifications_active_rounded, color: Color(0xFFEF4444)),
            SizedBox(width: 12),
            Text("Notifications"),
          ],
        ),
        content: const Text(
          "Send notifications to users about important updates.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              // Handle notification logic
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text("Send"),
          ),
        ],
      ),
    );
  }
}

class AdminAction {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final String? route;
  final String? action;

  AdminAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.route,
    this.action,
  });
}

/// IMPROVED MANAGE SCHEDULE SCREEN (Admin)
class ManageScheduleScreen extends StatefulWidget {
  const ManageScheduleScreen({super.key});

  @override
  State<ManageScheduleScreen> createState() => _ManageScheduleScreenState();
}

class _ManageScheduleScreenState extends State<ManageScheduleScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  String _selectedDay = "Monday";
  final List<String> _daysOfWeek = [
    "Monday",
    "Tuesday",
    "Wednesday",
    "Thursday",
    "Friday",
    "Saturday",
    "Sunday",
  ];

  // Enhanced schedule structure with more fields
  final Map<String, List<Schedule>> _schedules = {
    "Monday": [
      Schedule(
        id: "1",
        subject: "Mathematics",
        time: "09:00 AM - 10:30 AM",
        teacher: "Prof. Sharma",
        room: "Room 201",
        department: "Mathematics",
        students: 45,
      ),
      Schedule(
        id: "2",
        subject: "Physics Lab",
        time: "02:00 PM - 04:00 PM",
        teacher: "Dr. Mehta",
        room: "Lab 301",
        department: "Physics",
        students: 30,
      ),
    ],
    "Tuesday": [
      Schedule(
        id: "3",
        subject: "Computer Science",
        time: "10:00 AM - 11:30 AM",
        teacher: "Prof. Kumar",
        room: "Room 105",
        department: "Computer Science",
        students: 50,
      ),
    ],
    // Initialize other days as empty
    "Wednesday": [],
    "Thursday": [],
    "Friday": [],
    "Saturday": [],
    "Sunday": [],
  };

  final _formKey = GlobalKey<FormState>();
  final TextEditingController _subjectController = TextEditingController();
  final TextEditingController _teacherController = TextEditingController();
  final TextEditingController _roomController = TextEditingController();
  final TextEditingController _departmentController = TextEditingController();
  final TextEditingController _studentsController = TextEditingController();

  TimeOfDay? _startTime;
  TimeOfDay? _endTime;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _subjectController.dispose();
    _teacherController.dispose();
    _roomController.dispose();
    _departmentController.dispose();
    _studentsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Manage Schedule"),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded),
            onPressed: _showSearchDialog,
          ),
          IconButton(
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: _showOptionsMenu,
          ),
        ],
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
            ),
          ),
          child: Column(
            children: [
              _buildDaySelector(),
              _buildScheduleHeader(),
              Expanded(child: _buildScheduleList()),
            ],
          ),
        ),
      ),
      floatingActionButton: _buildAddButton(),
    );
  }

  Widget _buildDaySelector() {
    return SafeArea(
      bottom: false, // Avoid bottom overflow
      child: SizedBox(
        height: 90, // Give enough height
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          itemCount: _daysOfWeek.length,
          itemBuilder: (context, index) {
            final day = _daysOfWeek[index];
            final isSelected = day == _selectedDay;
            final hasSchedules = _schedules[day]?.isNotEmpty == true;

            return GestureDetector(
              onTap: () => setState(() => _selectedDay = day),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 6),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? const LinearGradient(
                    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                  )
                      : null,
                  color: isSelected ? null : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: isSelected
                      // ignore: deprecated_member_use
                          ? const Color(0xFF6366F1).withOpacity(0.3)
                      // ignore: deprecated_member_use
                          : Colors.black.withOpacity(0.05),
                      blurRadius: isSelected ? 15 : 10,
                      offset: Offset(0, isSelected ? 6 : 3),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      day.substring(0, 3),
                      style: TextStyle(
                        color: isSelected ? Colors.white : const Color(0xFF6B7280),
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                    if (hasSchedules) ...[
                      const SizedBox(height: 4),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: isSelected
                          // ignore: deprecated_member_use
                              ? Colors.white.withOpacity(0.8)
                              : const Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }


  Widget _buildScheduleHeader() {
    final todaySchedules = _schedules[_selectedDay] ?? [];

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "$_selectedDay Schedule",
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "${todaySchedules.length} ${todaySchedules.length == 1 ? 'class' : 'classes'} scheduled",
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
          if (todaySchedules.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                // ignore: deprecated_member_use
                color: const Color(0xFF10B981).withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    "Active",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildScheduleList() {
    final todaySchedules = _schedules[_selectedDay] ?? [];

    if (todaySchedules.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: todaySchedules.length,
      itemBuilder: (context, index) {
        final schedule = todaySchedules[index];
        return _buildScheduleCard(schedule, index);
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              // ignore: deprecated_member_use
              color: const Color(0xFF6B7280).withOpacity(0.1),
              borderRadius: BorderRadius.circular(60),
            ),
            child: const Icon(
              Icons.event_busy_rounded,
              size: 60,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            "No classes scheduled",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Add a class for $_selectedDay",
            style: const TextStyle(fontSize: 16, color: Color(0xFF9CA3AF)),
          ),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: () => _showAddDialog(),
            icon: const Icon(Icons.add_rounded),
            label: const Text("Add First Class"),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleCard(Schedule schedule, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showScheduleDetails(schedule),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  // ignore: deprecated_member_use
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.all(20),
                  leading: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          _getDepartmentColor(schedule.department),
                          // ignore: deprecated_member_use
                          _getDepartmentColor(schedule.department).withOpacity(0.7),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        schedule.subject.substring(0, 1),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  title: Text(
                    schedule.subject,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF6B7280)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              schedule.time,
                              style: const TextStyle(color: Color(0xFF6B7280), fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.person_rounded, size: 16, color: Color(0xFF6B7280)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              schedule.teacher,
                              style: const TextStyle(color: Color(0xFF6B7280), fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  trailing: PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF6B7280)),
                    onSelected: (value) => _handleScheduleAction(value, schedule),
                    itemBuilder: (context) => [
                      const PopupMenuItem(value: 'edit', child: Text('Edit')),
                      const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete', style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6, // Allows wrapping when space is tight
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildInfoChip(Icons.location_on_rounded, schedule.room),
                      _buildInfoChip(Icons.groups_rounded, "${schedule.students} students"),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          // ignore: deprecated_member_use
                          color: _getDepartmentColor(schedule.department).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          schedule.department,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _getDepartmentColor(schedule.department),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }


  Widget _buildInfoChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        // ignore: deprecated_member_use
        color: const Color(0xFF6B7280).withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: const Color(0xFF6B7280)),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }

  Widget _buildAddButton() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: const Color(0xFF6366F1).withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: FloatingActionButton(
        backgroundColor: Colors.transparent,
        elevation: 0,
        onPressed: () => _showAddDialog(),
        child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
      ),
    );
  }

  void _showAddDialog({Schedule? editingSchedule}) {
    if (editingSchedule != null) {
      _populateFormWithSchedule(editingSchedule);
    } else {
      _clearForm();
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                // ignore: deprecated_member_use
                color: const Color(0xFF6366F1).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                editingSchedule != null
                    ? Icons.edit_rounded
                    : Icons.add_rounded,
                color: const Color(0xFF6366F1),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              editingSchedule != null ? "Edit Schedule" : "Add New Schedule",
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _subjectController,
                    decoration: _inputDecoration(
                      "Subject",
                      Icons.subject_rounded,
                    ),
                    validator: (value) =>
                    value?.isEmpty == true ? "Please enter subject" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _teacherController,
                    decoration: _inputDecoration(
                      "Teacher",
                      Icons.person_rounded,
                    ),
                    validator: (value) => value?.isEmpty == true
                        ? "Please enter teacher name"
                        : null,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _roomController,
                          decoration: _inputDecoration(
                            "Room",
                            Icons.location_on_rounded,
                          ),
                          validator: (value) => value?.isEmpty == true
                              ? "Please enter room"
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _studentsController,
                          decoration: _inputDecoration(
                            "Students",
                            Icons.groups_rounded,
                          ),
                          keyboardType: TextInputType.number,
                          validator: (value) {
                            if (value?.isEmpty == true) return "Required";
                            if (int.tryParse(value!) == null) {
                              return "Enter number";
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _departmentController,
                    decoration: _inputDecoration(
                      "Department",
                      Icons.business_rounded,
                    ),
                    validator: (value) => value?.isEmpty == true
                        ? "Please enter department"
                        : null,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _buildTimeSelector(
                          "Start Time",
                          _startTime,
                              (time) => _startTime = time,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildTimeSelector(
                          "End Time",
                          _endTime,
                              (time) => _endTime = time,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => _saveSchedule(editingSchedule),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(editingSchedule != null ? "Update" : "Add"),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeSelector(
      String label,
      TimeOfDay? time,
      Function(TimeOfDay) onTimeChanged,
      ) {
    return InkWell(
      onTap: () async {
        final TimeOfDay? picked = await showTimePicker(
          context: context,
          initialTime: time ?? TimeOfDay.now(),
        );
        if (picked != null) {
          onTimeChanged(picked);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.access_time_rounded,
              color: Color(0xFF6366F1),
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                  Text(
                    time?.format(context) ?? "Select time",
                    style: TextStyle(
                      fontSize: 16,
                      color: time != null
                          ? const Color(0xFF1F2937)
                          : const Color(0xFF9CA3AF),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: const Color(0xFF6366F1)),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF6366F1), width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 1),
        ),
      );

  void _saveSchedule(Schedule? editingSchedule) {
    if (!_formKey.currentState!.validate() ||
        _startTime == null ||
        _endTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please fill all fields and select times"),
        ),
      );
      return;
    }

    final newSchedule = Schedule(
      id:
      editingSchedule?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      subject: _subjectController.text,
      teacher: _teacherController.text,
      room: _roomController.text,
      department: _departmentController.text,
      students: int.parse(_studentsController.text),
      time: "${_startTime!.format(context)} - ${_endTime!.format(context)}",
    );

    setState(() {
      if (editingSchedule != null) {
        final schedules = _schedules[_selectedDay]!;
        final index = schedules.indexWhere((s) => s.id == editingSchedule.id);
        schedules[index] = newSchedule;
      } else {
        _schedules[_selectedDay] = [
          ...(_schedules[_selectedDay] ?? []),
          newSchedule,
        ];
      }
    });

    Navigator.pop(context);
    _clearForm();
  }

  void _populateFormWithSchedule(Schedule schedule) {
    _subjectController.text = schedule.subject;
    _teacherController.text = schedule.teacher;
    _roomController.text = schedule.room;
    _departmentController.text = schedule.department;
    _studentsController.text = schedule.students.toString();

    // Parse time - this is a simple implementation
    final timeParts = schedule.time.split(" - ");
    if (timeParts.length == 2) {
      _startTime = _parseTime(timeParts[0]);
      _endTime = _parseTime(timeParts[1]);
    }
  }

  TimeOfDay _parseTime(String timeString) {
    final parts = timeString.trim().split(":");
    final hour = int.parse(parts[0]);
    final minuteParts = parts[1].split(" ");
    final minute = int.parse(minuteParts[0]);
    final isPM = minuteParts[1] == "PM";

    return TimeOfDay(
      hour: isPM && hour != 12
          ? hour + 12
          : (isPM ? hour : (hour == 12 ? 0 : hour)),
      minute: minute,
    );
  }

  void _clearForm() {
    _subjectController.clear();
    _teacherController.clear();
    _roomController.clear();
    _departmentController.clear();
    _studentsController.clear();
    _startTime = null;
    _endTime = null;
  }

  void _handleScheduleAction(String action, Schedule schedule) {
    switch (action) {
      case 'edit':
        _showAddDialog(editingSchedule: schedule);
        break;
      case 'duplicate':
        _duplicateSchedule(schedule);
        break;
      case 'delete':
        _showDeleteDialog(schedule);
        break;
    }
  }

  void _duplicateSchedule(Schedule schedule) {
    final duplicated = Schedule(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      subject: "${schedule.subject} (Copy)",
      teacher: schedule.teacher,
      room: schedule.room,
      department: schedule.department,
      students: schedule.students,
      time: schedule.time,
    );

    setState(() {
      _schedules[_selectedDay] = [
        ...(_schedules[_selectedDay] ?? []),
        duplicated,
      ];
    });
  }

  void _showDeleteDialog(Schedule schedule) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.delete_rounded, color: Colors.red),
            SizedBox(width: 12),
            Text("Delete Schedule"),
          ],
        ),
        content: Text("Are you sure you want to delete '${schedule.subject}'?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _schedules[_selectedDay]?.removeWhere(
                      (s) => s.id == schedule.id,
                );
              });
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text("Delete"),
          ),
        ],
      ),
    );
  }

  void _showScheduleDetails(Schedule schedule) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(schedule.subject),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _detailRow(Icons.access_time_rounded, "Time", schedule.time),
            _detailRow(Icons.person_rounded, "Teacher", schedule.teacher),
            _detailRow(Icons.location_on_rounded, "Room", schedule.room),
            _detailRow(
              Icons.business_rounded,
              "Department",
              schedule.department,
            ),
            _detailRow(
              Icons.groups_rounded,
              "Students",
              "${schedule.students}",
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: const Color(0xFF6B7280)),
          const SizedBox(width: 8),
          Text("$label: ", style: const TextStyle(fontWeight: FontWeight.w600)),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  void _showSearchDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.search_rounded, color: Color(0xFF6366F1)),
            SizedBox(width: 12),
            Text("Search Schedule"),
          ],
        ),
        content: const TextField(
          decoration: InputDecoration(
            hintText: "Search by subject, teacher, or room...",
            prefixIcon: Icon(Icons.search_rounded),
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Search"),
          ),
        ],
      ),
    );
  }

  void _showOptionsMenu() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.download_rounded),
              title: const Text("Export Schedule"),
              onTap: () {
                Navigator.pop(context);
                // Handle export
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_all_rounded),
              title: const Text("Copy Week"),
              onTap: () {
                Navigator.pop(context);
                // Handle copy week
              },
            ),
            ListTile(
              leading: const Icon(Icons.clear_all_rounded),
              title: const Text("Clear Day"),
              onTap: () {
                Navigator.pop(context);
                _showClearDayDialog();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showClearDayDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.clear_all_rounded, color: Colors.orange),
            SizedBox(width: 12),
            Text("Clear Day"),
          ],
        ),
        content: Text(
          "Are you sure you want to clear all schedules for $_selectedDay?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _schedules[_selectedDay] = [];
              });
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
            child: const Text("Clear"),
          ),
        ],
      ),
    );
  }

  Color _getDepartmentColor(String department) {
    switch (department.toLowerCase()) {
      case 'computer science':
        return const Color(0xFF6366F1);
      case 'mathematics':
        return const Color(0xFF10B981);
      case 'physics':
        return const Color(0xFFEF4444);
      case 'chemistry':
        return const Color(0xFF8B5CF6);
      case 'biology':
        return const Color(0xFF06B6D4);
      default:
        return const Color(0xFF64748B);
    }
  }
}

// Enhanced Schedule model
class Schedule {
  final String id;
  final String subject;
  final String time;
  final String teacher;
  final String room;
  final String department;
  final int students;

  Schedule({
    required this.id,
    required this.subject,
    required this.time,
    required this.teacher,
    required this.room,
    required this.department,
    required this.students,
  });

  Schedule copyWith({
    String? id,
    String? subject,
    String? time,
    String? teacher,
    String? room,
    String? department,
    int? students,
  }) {
    return Schedule(
      id: id ?? this.id,
      subject: subject ?? this.subject,
      time: time ?? this.time,
      teacher: teacher ?? this.teacher,
      room: room ?? this.room,
      department: department ?? this.department,
      students: students ?? this.students,
    );
  }
}

/// COMPLETE MANAGE SCREEN (Admin) - User Management System
class ManageScreen extends StatefulWidget {
  const ManageScreen({super.key});

  @override
  State<ManageScreen> createState() => _ManageScreenState();
}

class _ManageScreenState extends State<ManageScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";

  // Sample data - in real app this would come from a database
  final List<User> _students = [
    User(
      id: "1",
      name: "Alice Johnson",
      email: "alice.johnson@college.edu",
      role: "Student",
      department: "Computer Science",
      year: "2nd Year",
      enrollmentId: "CS2021001",
      isActive: true,
      lastActive: DateTime.now().subtract(const Duration(hours: 2)),
    ),
    User(
      id: "2",
      name: "Bob Smith",
      email: "bob.smith@college.edu",
      role: "Student",
      department: "Mathematics",
      year: "3rd Year",
      enrollmentId: "MT2020045",
      isActive: false,
      lastActive: DateTime.now().subtract(const Duration(days: 5)),
    ),
    User(
      id: "3",
      name: "Charlie Brown",
      email: "charlie.brown@college.edu",
      role: "Student",
      department: "Physics",
      year: "1st Year",
      enrollmentId: "PH2022089",
      isActive: true,
      lastActive: DateTime.now().subtract(const Duration(minutes: 30)),
    ),
  ];

  final List<User> _teachers = [
    User(
      id: "4",
      name: "Prof. Niladri Kumar",
      email: "niladri@college.edu",
      role: "Teacher",
      department: "Computer Science",
      specialization: "Data Structures & Algorithms",
      employeeId: "EMP001",
      isActive: true,
      lastActive: DateTime.now().subtract(const Duration(minutes: 15)),
    ),
    User(
      id: "5",
      name: "Dr. Sarah Wilson",
      email: "sarah.wilson@college.edu",
      role: "Teacher",
      department: "Mathematics",
      specialization: "Calculus & Linear Algebra",
      employeeId: "EMP002",
      isActive: true,
      lastActive: DateTime.now().subtract(const Duration(hours: 1)),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _animationController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("User Management"),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _refreshData,
          ),
          IconButton(
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: _showOptionsMenu,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(100),
          child: Column(
            children: [
              _buildSearchBar(),
              _buildTabBar(),
            ],
          ),
        ),
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
            ),
          ),
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildUserList(_getFilteredStudents(), "Students"),
              _buildUserList(_getFilteredTeachers(), "Teachers"),
            ],
          ),
        ),
      ),
      floatingActionButton: _buildAddUserFAB(),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value.toLowerCase()),
        decoration: InputDecoration(
          hintText: "Search users by name, email, or ID...",
          prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF6366F1)),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
            icon: const Icon(Icons.clear_rounded),
            onPressed: () {
              _searchController.clear();
              setState(() => _searchQuery = "");
            },
          )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: Colors.white,
        unselectedLabelColor: const Color(0xFF6B7280),
        labelStyle: const TextStyle(fontWeight: FontWeight.w600),
        tabs: [
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.school_rounded, size: 20),
                const SizedBox(width: 8),
                Text("Students (${_getFilteredStudents().length})"),
              ],
            ),
          ),
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.person_rounded, size: 20),
                const SizedBox(width: 8),
                Text("Teachers (${_getFilteredTeachers().length})"),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserList(List<User> users, String userType) {
    if (users.isEmpty) {
      return _buildEmptyState(userType);
    }

    return RefreshIndicator(
      onRefresh: _refreshData,
      child: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: users.length,
        itemBuilder: (context, index) {
          final user = users[index];
          return _buildUserCard(user, index);
        },
      ),
    );
  }

  Widget _buildEmptyState(String userType) {
    final bool isSearch = _searchQuery.isNotEmpty;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: const Color(0xFF6B7280).withOpacity(0.1),
              borderRadius: BorderRadius.circular(60),
            ),
            child: Icon(
              isSearch ? Icons.search_off_rounded : Icons.people_alt_rounded,
              size: 60,
              color: const Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            isSearch ? "No results found" : "No $userType",
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isSearch
                ? "Try adjusting your search terms"
                : "Add your first ${userType.toLowerCase()}",
            style: const TextStyle(
              fontSize: 16,
              color: Color(0xFF9CA3AF),
            ),
          ),
          if (!isSearch) ...[
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () => _showAddUserDialog(userType == "Students" ? "Student" : "Teacher"),
              icon: const Icon(Icons.add_rounded),
              label: Text("Add ${userType == "Students" ? "Student" : "Teacher"}"),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUserCard(User user, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showUserDetails(user),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: user.isActive
                  ? null
                  : Border.all(color: Colors.red.withOpacity(0.3)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    children: [
                      _buildUserAvatar(user),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    user.name,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1F2937),
                                    ),
                                  ),
                                ),
                                _buildStatusIndicator(user),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              user.email,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              user.role == "Student"
                                  ? "${user.department} • ${user.year}"
                                  : "${user.department} • ${user.specialization}",
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF9CA3AF),
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF6B7280)),
                        onSelected: (value) => _handleUserAction(value, user),
                        itemBuilder: (context) => [
                          const PopupMenuItem(value: 'edit', child: Row(
                            children: [
                              Icon(Icons.edit_rounded, size: 16),
                              SizedBox(width: 8),
                              Text('Edit'),
                            ],
                          )),
                          const PopupMenuItem(value: 'view', child: Row(
                            children: [
                              Icon(Icons.visibility_rounded, size: 16),
                              SizedBox(width: 8),
                              Text('View Details'),
                            ],
                          )),
                          PopupMenuItem(value: user.isActive ? 'deactivate' : 'activate', child: Row(
                            children: [
                              Icon(
                                user.isActive ? Icons.block_rounded : Icons.check_circle_rounded,
                                size: 16,
                                color: user.isActive ? Colors.orange : Colors.green,
                              ),
                              const SizedBox(width: 8),
                              Text(user.isActive ? 'Deactivate' : 'Activate'),
                            ],
                          )),
                          const PopupMenuItem(value: 'delete', child: Row(
                            children: [
                              Icon(Icons.delete_rounded, size: 16, color: Colors.red),
                              SizedBox(width: 8),
                              Text('Delete', style: TextStyle(color: Colors.red)),
                            ],
                          )),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _buildInfoChip(
                        Icons.badge_rounded,
                        user.role == "Student" ? user.enrollmentId! : user.employeeId!,
                        const Color(0xFF6366F1),
                      ),
                      const SizedBox(width: 8),
                      _buildInfoChip(
                        Icons.access_time_rounded,
                        _formatLastActive(user.lastActive),
                        const Color(0xFF10B981),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _getDepartmentColor(user.department).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          user.department,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _getDepartmentColor(user.department),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUserAvatar(User user) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _getDepartmentColor(user.department),
            _getDepartmentColor(user.department).withOpacity(0.7),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: user.isActive
            ? null
            : Border.all(color: Colors.red.withOpacity(0.5), width: 2),
      ),
      child: Center(
        child: Text(
          user.name.split(' ').map((n) => n[0]).take(2).join(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildStatusIndicator(User user) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: (user.isActive ? Colors.green : Colors.red).withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: user.isActive ? Colors.green : Colors.red,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            user.isActive ? "Active" : "Inactive",
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: user.isActive ? Colors.green : Colors.red,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddUserFAB() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: FloatingActionButton(
        backgroundColor: Colors.transparent,
        elevation: 0,
        onPressed: () => _showAddUserDialog(_tabController.index == 0 ? "Student" : "Teacher"),
        child: const Icon(Icons.person_add_rounded, color: Colors.white, size: 28),
      ),
    );
  }

  // Helper methods
  List<User> _getFilteredStudents() {
    return _students.where((user) => _matchesSearch(user)).toList();
  }

  List<User> _getFilteredTeachers() {
    return _teachers.where((user) => _matchesSearch(user)).toList();
  }

  bool _matchesSearch(User user) {
    if (_searchQuery.isEmpty) return true;
    return user.name.toLowerCase().contains(_searchQuery) ||
        user.email.toLowerCase().contains(_searchQuery) ||
        (user.enrollmentId?.toLowerCase().contains(_searchQuery) ?? false) ||
        (user.employeeId?.toLowerCase().contains(_searchQuery) ?? false) ||
        user.department.toLowerCase().contains(_searchQuery);
  }

  String _formatLastActive(DateTime lastActive) {
    final now = DateTime.now();
    final difference = now.difference(lastActive);

    if (difference.inMinutes < 60) {
      return "${difference.inMinutes}m ago";
    } else if (difference.inHours < 24) {
      return "${difference.inHours}h ago";
    } else {
      return "${difference.inDays}d ago";
    }
  }

  Color _getDepartmentColor(String department) {
    switch (department.toLowerCase()) {
      case 'computer science':
        return const Color(0xFF6366F1);
      case 'mathematics':
        return const Color(0xFF10B981);
      case 'physics':
        return const Color(0xFFEF4444);
      case 'chemistry':
        return const Color(0xFF8B5CF6);
      case 'biology':
        return const Color(0xFF06B6D4);
      default:
        return const Color(0xFF64748B);
    }
  }

  // Action handlers
  void _handleUserAction(String action, User user) {
    switch (action) {
      case 'edit':
        _showEditUserDialog(user);
        break;
      case 'view':
        _showUserDetails(user);
        break;
      case 'activate':
      case 'deactivate':
        _toggleUserStatus(user);
        break;
      case 'delete':
        _showDeleteUserDialog(user);
        break;
    }
  }

  void _showAddUserDialog(String role) {
    showDialog(
      context: context,
      builder: (context) => AddEditUserDialog(
        role: role,
        onSave: (user) {
          setState(() {
            if (role == "Student") {
              _students.add(user);
            } else {
              _teachers.add(user);
            }
          });
        },
      ),
    );
  }

  void _showEditUserDialog(User user) {
    showDialog(
      context: context,
      builder: (context) => AddEditUserDialog(
        role: user.role,
        user: user,
        onSave: (updatedUser) {
          setState(() {
            if (user.role == "Student") {
              final index = _students.indexWhere((s) => s.id == user.id);
              if (index != -1) _students[index] = updatedUser;
            } else {
              final index = _teachers.indexWhere((t) => t.id == user.id);
              if (index != -1) _teachers[index] = updatedUser;
            }
          });
        },
      ),
    );
  }

  void _showUserDetails(User user) {
    showDialog(
      context: context,
      builder: (context) => UserDetailsDialog(user: user),
    );
  }

  void _toggleUserStatus(User user) {
    setState(() {
      if (user.role == "Student") {
        final index = _students.indexWhere((s) => s.id == user.id);
        if (index != -1) {
          _students[index] = user.copyWith(isActive: !user.isActive);
        }
      } else {
        final index = _teachers.indexWhere((t) => t.id == user.id);
        if (index != -1) {
          _teachers[index] = user.copyWith(isActive: !user.isActive);
        }
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("${user.name} ${user.isActive ? 'deactivated' : 'activated'} successfully"),
        backgroundColor: user.isActive ? Colors.orange : Colors.green,
      ),
    );
  }

  void _showDeleteUserDialog(User user) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.delete_rounded, color: Colors.red),
            SizedBox(width: 12),
            Text("Delete User"),
          ],
        ),
        content: Text("Are you sure you want to delete ${user.name}? This action cannot be undone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                if (user.role == "Student") {
                  _students.removeWhere((s) => s.id == user.id);
                } else {
                  _teachers.removeWhere((t) => t.id == user.id);
                }
              });
              Navigator.pop(context);

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("${user.name} deleted successfully"),
                  backgroundColor: Colors.red,
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text("Delete"),
          ),
        ],
      ),
    );
  }

  void _showOptionsMenu() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.download_rounded),
              title: const Text("Export User List"),
              onTap: () {
                Navigator.pop(context);
                _exportUserList();
              },
            ),
            ListTile(
              leading: const Icon(Icons.upload_rounded),
              title: const Text("Import Users"),
              onTap: () {
                Navigator.pop(context);
                _showImportDialog();
              },
            ),
            ListTile(
              leading: const Icon(Icons.analytics_rounded),
              title: const Text("User Statistics"),
              onTap: () {
                Navigator.pop(context);
                _showUserStats();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refreshData() async {
    await Future.delayed(const Duration(seconds: 1));
    setState(() {});
  }

  void _exportUserList() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("User list export started...")),
    );
  }

  void _showImportDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.upload_rounded, color: Color(0xFF6366F1)),
            SizedBox(width: 12),
            Text("Import Users"),
          ],
        ),
        content: const Text("Select a CSV file to import users. Make sure the file follows the required format."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
            },
            child: const Text("Select File"),
          ),
        ],
      ),
    );
  }

  void _showUserStats() {
    final totalStudents = _students.length;
    final activeStudents = _students.where((s) => s.isActive).length;
    final totalTeachers = _teachers.length;
    final activeTeachers = _teachers.where((t) => t.isActive).length;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.analytics_rounded, color: Color(0xFF6366F1)),
            SizedBox(width: 12),
            Text("User Statistics"),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _statRow("Total Students", totalStudents.toString()),
            _statRow("Active Students", activeStudents.toString()),
            _statRow("Total Teachers", totalTeachers.toString()),
            _statRow("Active Teachers", activeTeachers.toString()),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  Widget _statRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

// User model
class User {
  final String id;
  final String name;
  final String email;
  final String role;
  final String department;
  final String? year;
  final String? specialization;
  final String? enrollmentId;
  final String? employeeId;
  final bool isActive;
  final DateTime lastActive;

  User({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.department,
    this.year,
    this.specialization,
    this.enrollmentId,
    this.employeeId,
    required this.isActive,
    required this.lastActive,
  });

  User copyWith({
    String? id,
    String? name,
    String? email,
    String? role,
    String? department,
    String? year,
    String? specialization,
    String? enrollmentId,
    String? employeeId,
    bool? isActive,
    DateTime? lastActive,
  }) {
    return User(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      department: department ?? this.department,
      year: year ?? this.year,
      specialization: specialization ?? this.specialization,
      enrollmentId: enrollmentId ?? this.enrollmentId,
      employeeId: employeeId ?? this.employeeId,
      isActive: isActive ?? this.isActive,
      lastActive: lastActive ?? this.lastActive,
    );
  }
}

// Add/Edit User Dialog
class AddEditUserDialog extends StatefulWidget {
  final String role;
  final User? user;
  final Function(User) onSave;

  const AddEditUserDialog({
    super.key,
    required this.role,
    this.user,
    required this.onSave,
  });

  @override
  State<AddEditUserDialog> createState() => _AddEditUserDialogState();
}

class _AddEditUserDialogState extends State<AddEditUserDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _departmentController = TextEditingController();
  final _yearController = TextEditingController();
  final _specializationController = TextEditingController();
  final _idController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.user != null) {
      _populateFields();
    }
  }

  void _populateFields() {
    final user = widget.user!;
    _nameController.text = user.name;
    _emailController.text = user.email;
    _departmentController.text = user.department;
    _yearController.text = user.year ?? '';
    _specializationController.text = user.specialization ?? '';
    _idController.text = user.role == "Student" ? (user.enrollmentId ?? '') : (user.employeeId ?? '');
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              widget.user != null ? Icons.edit_rounded : Icons.person_add_rounded,
              color: const Color(0xFF6366F1),
            ),
          ),
          const SizedBox(width: 12),
          Text("${widget.user != null ? 'Edit' : 'Add'} ${widget.role}"),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: _inputDecoration("Full Name", Icons.person_rounded),
                  validator: (value) => value?.isEmpty == true ? "Please enter name" : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailController,
                  decoration: _inputDecoration("Email", Icons.email_rounded),
                  keyboardType: TextInputType.emailAddress,
                  validator: (value) {
                    if (value?.isEmpty == true) return "Please enter email";
                    if (!value!.contains('@')) return "Please enter valid email";
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _departmentController,
                  decoration: _inputDecoration("Department", Icons.business_rounded),
                  validator: (value) => value?.isEmpty == true ? "Please enter department" : null,
                ),
                const SizedBox(height: 16),
                if (widget.role == "Student") ...[
                  TextFormField(
                    controller: _yearController,
                    decoration: _inputDecoration("Year", Icons.school_rounded),
                    validator: (value) => value?.isEmpty == true ? "Please enter year" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _idController,
                    decoration: _inputDecoration("Enrollment ID", Icons.badge_rounded),
                    validator: (value) => value?.isEmpty == true ? "Please enter enrollment ID" : null,
                  ),
                ] else ...[
                  TextFormField(
                    controller: _specializationController,
                    decoration: _inputDecoration("Specialization", Icons.psychology_rounded),
                    validator: (value) => value?.isEmpty == true ? "Please enter specialization" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _idController,
                    decoration: _inputDecoration("Employee ID", Icons.badge_rounded),
                    validator: (value) => value?.isEmpty == true ? "Please enter employee ID" : null,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("Cancel"),
        ),
        ElevatedButton(
          onPressed: _saveUser,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF6366F1),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(widget.user != null ? "Update" : "Add"),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: const Color(0xFF6366F1)),
    filled: true,
    fillColor: const Color(0xFFF8FAFC),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFF6366F1), width: 2),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Colors.red, width: 1),
    ),
  );

  void _saveUser() {
    if (!_formKey.currentState!.validate()) return;

    final user = User(
      id: widget.user?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameController.text,
      email: _emailController.text,
      role: widget.role,
      department: _departmentController.text,
      year: widget.role == "Student" ? _yearController.text : null,
      specialization: widget.role == "Teacher" ? _specializationController.text : null,
      enrollmentId: widget.role == "Student" ? _idController.text : null,
      employeeId: widget.role == "Teacher" ? _idController.text : null,
      isActive: widget.user?.isActive ?? true,
      lastActive: widget.user?.lastActive ?? DateTime.now(),
    );

    widget.onSave(user);
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _departmentController.dispose();
    _yearController.dispose();
    _specializationController.dispose();
    _idController.dispose();
    super.dispose();
  }
}

// User Details Dialog
class UserDetailsDialog extends StatelessWidget {
  final User user;

  const UserDetailsDialog({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  _getDepartmentColor(user.department),
                  _getDepartmentColor(user.department).withOpacity(0.7),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                user.name.split(' ').map((n) => n[0]).take(2).join(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  style: const TextStyle(fontSize: 18),
                ),
                Text(
                  user.role,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _detailRow(Icons.email_rounded, "Email", user.email),
          _detailRow(Icons.business_rounded, "Department", user.department),
          if (user.role == "Student") ...[
            _detailRow(Icons.school_rounded, "Year", user.year ?? ''),
            _detailRow(Icons.badge_rounded, "Enrollment ID", user.enrollmentId ?? ''),
          ] else ...[
            _detailRow(Icons.psychology_rounded, "Specialization", user.specialization ?? ''),
            _detailRow(Icons.badge_rounded, "Employee ID", user.employeeId ?? ''),
          ],
          _detailRow(
            user.isActive ? Icons.check_circle_rounded : Icons.block_rounded,
            "Status",
            user.isActive ? "Active" : "Inactive",
          ),
          _detailRow(
            Icons.access_time_rounded,
            "Last Active",
            _formatLastActive(user.lastActive),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("Close"),
        ),
      ],
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: const Color(0xFF6B7280)),
          const SizedBox(width: 8),
          Text("$label: ", style: const TextStyle(fontWeight: FontWeight.w600)),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Color _getDepartmentColor(String department) {
    switch (department.toLowerCase()) {
      case 'computer science':
        return const Color(0xFF6366F1);
      case 'mathematics':
        return const Color(0xFF10B981);
      case 'physics':
        return const Color(0xFFEF4444);
      case 'chemistry':
        return const Color(0xFF8B5CF6);
      case 'biology':
        return const Color(0xFF06B6D4);
      default:
        return const Color(0xFF64748B);
    }
  }

  String _formatLastActive(DateTime lastActive) {
    final now = DateTime.now();
    final difference = now.difference(lastActive);

    if (difference.inMinutes < 60) {
      return "${difference.inMinutes}m ago";
    } else if (difference.inHours < 24) {
      return "${difference.inHours}h ago";
    } else {
      return "${difference.inDays}d ago";
    }
  }
}

/// ENHANCED ANALYTICS SCREEN (Admin)
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  String _selectedPeriod = "Last 30 days";
  final List<String> _periods = [
    "Last 7 days",
    "Last 30 days",
    "Last 3 months",
    "This Year",
  ];

  final List<AttendanceData> _attendanceData = [
    AttendanceData(date: "Mon", percentage: 85),
    AttendanceData(date: "Tue", percentage: 92),
    AttendanceData(date: "Wed", percentage: 78),
    AttendanceData(date: "Thu", percentage: 88),
    AttendanceData(date: "Fri", percentage: 95),
    AttendanceData(date: "Sat", percentage: 82),
    AttendanceData(date: "Sun", percentage: 90),
  ];

  final List<DepartmentStats> _departmentStats = [
    DepartmentStats(
      name: "Computer Science",
      percentage: 92,
      students: 450,
      color: Color(0xFF6366F1),
    ),
    DepartmentStats(
      name: "Mathematics",
      percentage: 88,
      students: 280,
      color: Color(0xFF10B981),
    ),
    DepartmentStats(
      name: "Physics",
      percentage: 85,
      students: 320,
      color: Color(0xFFEF4444),
    ),
    DepartmentStats(
      name: "Chemistry",
      percentage: 90,
      students: 240,
      color: Color(0xFF8B5CF6),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Analytics Dashboard"),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.download_rounded),
            onPressed: _exportAnalytics,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _refreshData,
          ),
        ],
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
            ),
          ),
          child: RefreshIndicator(
            onRefresh: _refreshData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildPeriodSelector(),
                  const SizedBox(height: 24),
                  _buildOverviewCards(),
                  const SizedBox(height: 24),
                  _buildAttendanceChart(),
                  const SizedBox(height: 24),
                  _buildDepartmentAnalytics(),
                  const SizedBox(height: 24),
                  _buildRecentActivity(),
                  const SizedBox(height: 24),
                  _buildInsights(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPeriodSelector() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Icon(Icons.calendar_today_rounded, color: Color(0xFF6366F1)),
          const SizedBox(width: 12),
          const Text(
            "Period:",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1F2937),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedPeriod,
                items: _periods
                    .map(
                      (period) =>
                      DropdownMenuItem(value: period, child: Text(period)),
                )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedPeriod = value);
                  }
                },
                style: const TextStyle(
                  color: Color(0xFF6366F1),
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                icon: const Icon(
                  Icons.keyboard_arrow_down,
                  color: Color(0xFF6366F1),
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.filter_list_rounded,
              color: Color(0xFF6B7280),
            ),
            onPressed: _showFilterDialog,
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewCards() {
    final overviewStats = [
      {
        "title": "Total Students",
        "value": "1,247",
        "change": "+12%",
        "icon": Icons.people_rounded,
        "color": const Color(0xFF10B981),
      },
      {
        "title": "Average Attendance",
        "value": "87.5%",
        "change": "+3.2%",
        "icon": Icons.trending_up_rounded,
        "color": const Color(0xFF6366F1),
      },
      {
        "title": "Active Classes",
        "value": "42",
        "change": "+5",
        "icon": Icons.class_rounded,
        "color": const Color(0xFFF59E0B),
      },
      {
        "title": "Total Sessions",
        "value": "1,856",
        "change": "+24%",
        "icon": Icons.event_rounded,
        "color": const Color(0xFF8B5CF6),
      },
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        mainAxisExtent: 150, // Instead of childAspectRatio
      ),
      itemCount: overviewStats.length,
      itemBuilder: (context, index) {
        final stat = overviewStats[index];
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                // ignore: deprecated_member_use
                color: Colors.black.withOpacity(0.05),
                blurRadius: 15,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      // ignore: deprecated_member_use
                      color: (stat["color"] as Color).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      stat["icon"] as IconData,
                      color: stat["color"] as Color,
                      size: 22,
                    ),
                  ),
                  Text(
                    stat["change"] as String,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                stat["value"] as String,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: stat["color"] as Color,
                ),
              ),
              const SizedBox(height: 2),
              Flexible(
                child: Text(
                  stat["title"] as String,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF6B7280),
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAttendanceChart() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Attendance Trend",
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  // ignore: deprecated_member_use
                  color: const Color(0xFF6366F1).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  "Weekly View",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF6366F1),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(height: 200, child: _buildSimpleBarChart()),
        ],
      ),
    );
  }

  Widget _buildSimpleBarChart() {
    final maxValue = _attendanceData
        .map((e) => e.percentage)
        .reduce((a, b) => a > b ? a : b);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: _attendanceData.map((data) {
        final height = (data.percentage / maxValue) * 140; // Reduced from 160
        return Flexible(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                "${data.percentage}%",
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 22,
                height: height,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                data.date,
                style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDepartmentAnalytics() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Department Performance",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1F2937),
            ),
          ),
          const SizedBox(height: 20),
          ..._departmentStats
              .map((dept) => _buildDepartmentItem(dept))
              .toList(),
        ],
      ),
    );
  }

  Widget _buildDepartmentItem(DepartmentStats dept) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  // ignore: deprecated_member_use
                  color: dept.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.school_rounded, color: dept.color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dept.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    Text(
                      "${dept.students} students",
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  // ignore: deprecated_member_use
                  color: dept.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  "${dept.percentage}%",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: dept.color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: dept.percentage / 100,
            backgroundColor: Colors.grey.shade200,
            valueColor: AlwaysStoppedAnimation<Color>(dept.color),
            minHeight: 6,
          ),
        ],
      ),
    );
  }

  Widget _buildRecentActivity() {
    final activities = [
      {
        "title": "New student enrolled",
        "subtitle": "CSE Department",
        "time": "2 hours ago",
        "icon": Icons.person_add_rounded,
      },
      {
        "title": "High attendance alert",
        "subtitle": "Mathematics - 95%",
        "time": "4 hours ago",
        "icon": Icons.trending_up_rounded,
      },
      {
        "title": "QR code generated",
        "subtitle": "Physics Lab Session",
        "time": "6 hours ago",
        "icon": Icons.qr_code_rounded,
      },
      {
        "title": "Weekly report ready",
        "subtitle": "Download available",
        "time": "1 day ago",
        "icon": Icons.download_rounded,
      },
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Recent Activity",
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              TextButton(onPressed: () {}, child: const Text("View All")),
            ],
          ),
          const SizedBox(height: 16),
          ...activities
              .map(
                (activity) => Container(
              margin: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      // ignore: deprecated_member_use
                      color: const Color(0xFF6366F1).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      activity["icon"] as IconData,
                      color: const Color(0xFF6366F1),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activity["title"] as String,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        Text(
                          activity["subtitle"] as String,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    activity["time"] as String,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ],
              ),
            ),
          )
              .toList(),
        ],
      ),
    );
  }

  Widget _buildInsights() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4), // Added margin
      padding: const EdgeInsets.all(20), // Adjusted
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Row(
            children: [
              Icon(Icons.lightbulb_rounded, color: Colors.white, size: 22),
              SizedBox(width: 10),
              Expanded(
                // Added to avoid right overflow
                child: Text(
                  "Insights & Recommendations",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          Text(
            "• Computer Science department shows highest attendance (92%)",
            style: TextStyle(color: Colors.white70),
          ),
          Text(
            "• Wednesday shows lowest attendance across all departments",
            style: TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }

  void _showFilterDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.filter_list_rounded, color: Color(0xFF6366F1)),
            SizedBox(width: 12),
            Text("Filter Analytics"),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text("Department"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {},
            ),
            ListTile(
              title: const Text("Date Range"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {},
            ),
            ListTile(
              title: const Text("Class Type"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {},
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
            child: const Text("Apply"),
          ),
        ],
      ),
    );
  }

  void _exportAnalytics() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.download_rounded, color: Color(0xFF10B981)),
            SizedBox(width: 12),
            Text("Export Analytics"),
          ],
        ),
        content: const Text("Choose export format:"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("PDF"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Excel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
            ),
            child: const Text("Both"),
          ),
        ],
      ),
    );
  }

  Future<void> _refreshData() async {
    await Future.delayed(const Duration(seconds: 1));
    // Simulate data refresh
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Analytics data refreshed"),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

// Data models for Analytics
class AttendanceData {
  final String date;
  final int percentage;

  AttendanceData({required this.date, required this.percentage});
}

class DepartmentStats {
  final String name;
  final int percentage;
  final int students;
  final Color color;

  DepartmentStats({
    required this.name,
    required this.percentage,
    required this.students,
    required this.color,
  });
}

/// ENHANCED ATTENDANCE LOGS SCREEN (Admin)
class AttendanceLogsScreen extends StatefulWidget {
  const AttendanceLogsScreen({super.key});

  @override
  State<AttendanceLogsScreen> createState() => _AttendanceLogsScreenState();
}

class _AttendanceLogsScreenState extends State<AttendanceLogsScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  String _selectedFilter = "All Classes";
  final List<String> _filters = [
    "All Classes",
    "High Attendance",
    "Low Attendance",
    "Today",
  ];

  final List<ClassLog> _classLogs = [
    ClassLog(
      id: "1",
      className: "CSE 1st Year - Data Structures",
      attendance: 92,
      totalStudents: 45,
      presentStudents: 41,
      date: DateTime.now(),
      teacher: "Prof. Kumar",
      duration: "2 hours",
      status: AttendanceStatus.excellent,
    ),
    ClassLog(
      id: "2",
      className: "CSE 2nd Year - Algorithms",
      attendance: 78,
      totalStudents: 38,
      presentStudents: 30,
      date: DateTime.now().subtract(const Duration(hours: 2)),
      teacher: "Dr. Sharma",
      duration: "1.5 hours",
      status: AttendanceStatus.good,
    ),
    ClassLog(
      id: "3",
      className: "CSE 3rd Year - Database Systems",
      attendance: 95,
      totalStudents: 42,
      presentStudents: 40,
      date: DateTime.now().subtract(const Duration(hours: 4)),
      teacher: "Prof. Patel",
      duration: "2 hours",
      status: AttendanceStatus.excellent,
    ),
    ClassLog(
      id: "4",
      className: "CSE 4th Year - Machine Learning",
      attendance: 68,
      totalStudents: 35,
      presentStudents: 24,
      date: DateTime.now().subtract(const Duration(days: 1)),
      teacher: "Dr. Singh",
      duration: "3 hours",
      status: AttendanceStatus.poor,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredLogs = _getFilteredLogs();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Attendance Logs"),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded),
            onPressed: _showSearchDialog,
          ),
          IconButton(
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: _showOptionsMenu,
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
          ),
        ),
        child: Column(
          children: [
            _buildFilterChips(),
            _buildSummaryCards(),
            Expanded(
              child: filteredLogs.isEmpty
                  ? _buildEmptyState()
                  : _buildLogsList(filteredLogs),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChips() {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _filters.length,
        itemBuilder: (context, index) {
          final filter = _filters[index];
          final isSelected = filter == _selectedFilter;
          return GestureDetector(
            onTap: () => setState(() => _selectedFilter = filter),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 6),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                gradient: isSelected
                    ? const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                )
                    : null,
                color: isSelected ? null : Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: isSelected
                    // ignore: deprecated_member_use
                        ? const Color(0xFF6366F1).withOpacity(0.3)
                    // ignore: deprecated_member_use
                        : Colors.black.withOpacity(0.05),
                    blurRadius: isSelected ? 15 : 10,
                    offset: Offset(0, isSelected ? 6 : 3),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  filter,
                  style: TextStyle(
                    color: isSelected ? Colors.white : const Color(0xFF6B7280),
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryCards() {
    final totalClasses = _classLogs.length;
    final avgAttendance =
        _classLogs.map((e) => e.attendance).reduce((a, b) => a + b) ~/
            totalClasses;
    final todayClasses = _classLogs
        .where((log) => log.date.day == DateTime.now().day)
        .length;

    return Container(
      height: 100,
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: _buildSummaryCard(
              "Total Classes",
              "$totalClasses",
              Icons.class_rounded,
              const Color(0xFF6366F1),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildSummaryCard(
              "Avg Attendance",
              "$avgAttendance%",
              Icons.trending_up_rounded,
              const Color(0xFF10B981),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildSummaryCard(
              "Today",
              "$todayClasses",
              Icons.today_rounded,
              const Color(0xFFF59E0B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(
      String title,
      String value,
      IconData icon,
      Color color,
      ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const Spacer(),
              Text(
                value,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF6B7280),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogsList(List<ClassLog> logs) {
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: logs.length,
      itemBuilder: (context, index) {
        final log = logs[index];
        return SlideTransition(
          position:
          Tween<Offset>(
            begin: const Offset(1.0, 0.0),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(
              parent: _animationController,
              curve: Interval(index * 0.1, 1.0, curve: Curves.easeOut),
            ),
          ),
          child: _buildLogCard(log),
        );
      },
    );
  }

  Widget _buildLogCard(ClassLog log) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showLogDetails(log),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        // ignore: deprecated_member_use
                        color: _getStatusColor(log.status).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        _getStatusIcon(log.status),
                        color: _getStatusColor(log.status),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            log.className,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1F2937),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "by ${log.teacher}",
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        // ignore: deprecated_member_use
                        color: _getStatusColor(log.status).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        "${log.attendance}%",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: _getStatusColor(log.status),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _buildInfoChip(
                      Icons.people_rounded,
                      "${log.presentStudents}/${log.totalStudents} students",
                    ),
                    const SizedBox(width: 12),
                    _buildInfoChip(Icons.access_time_rounded, log.duration),
                    const Spacer(),
                    Text(
                      DateFormat('MMM dd, HH:mm').format(log.date),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: log.attendance / 100,
                  backgroundColor: Colors.grey.shade200,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    _getStatusColor(log.status),
                  ),
                  minHeight: 6,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        // ignore: deprecated_member_use
        color: const Color(0xFF6B7280).withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: const Color(0xFF6B7280)),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              // ignore: deprecated_member_use
              color: const Color(0xFF6B7280).withOpacity(0.1),
              borderRadius: BorderRadius.circular(50),
            ),
            child: const Icon(
              Icons.event_busy_rounded,
              size: 50,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            "No logs found",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6B7280),
            ),
          ),
          const Text(
            "Try adjusting your filters",
            style: TextStyle(fontSize: 14, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  List<ClassLog> _getFilteredLogs() {
    switch (_selectedFilter) {
      case "High Attendance":
        return _classLogs.where((log) => log.attendance >= 85).toList();
      case "Low Attendance":
        return _classLogs.where((log) => log.attendance < 75).toList();
      case "Today":
        return _classLogs
            .where((log) => log.date.day == DateTime.now().day)
            .toList();
      default:
        return _classLogs;
    }
  }

  Color _getStatusColor(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.excellent:
        return const Color(0xFF10B981);
      case AttendanceStatus.good:
        return const Color(0xFF6366F1);
      case AttendanceStatus.poor:
        return const Color(0xFFEF4444);
      case AttendanceStatus.present:
        return const Color(0xFF10B981); // Green
      case AttendanceStatus.absent:
        return const Color(0xFFEF4444); // Red
      case AttendanceStatus.late:
        return const Color(0xFFF59E0B); // Orange
    }
  }

  IconData _getStatusIcon(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.excellent:
        return Icons.trending_up_rounded;
      case AttendanceStatus.good:
        return Icons.check_circle_rounded;
      case AttendanceStatus.poor:
        return Icons.trending_down_rounded;
      case AttendanceStatus.present:
        return Icons.check_circle_rounded;
      case AttendanceStatus.absent:
        return Icons.cancel_rounded;
      case AttendanceStatus.late:
        return Icons.watch_later_rounded;
    }
  }

  void _showLogDetails(ClassLog log) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(log.className),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _detailRow(Icons.person_rounded, "Teacher", log.teacher),
            _detailRow(Icons.access_time_rounded, "Duration", log.duration),
            _detailRow(
              Icons.people_rounded,
              "Present",
              "${log.presentStudents}/${log.totalStudents}",
            ),
            _detailRow(
              Icons.percent_rounded,
              "Attendance",
              "${log.attendance}%",
            ),
            _detailRow(
              Icons.calendar_today_rounded,
              "Date",
              DateFormat('MMM dd, yyyy HH:mm').format(log.date),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ClassAttendanceScreen(
                    classId: log.id,
                    className: log.className,
                  ),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
            child: const Text("View Details"),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: const Color(0xFF6B7280)),
          const SizedBox(width: 8),
          Text("$label: ", style: const TextStyle(fontWeight: FontWeight.w600)),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  void _showSearchDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.search_rounded, color: Color(0xFF6366F1)),
            SizedBox(width: 12),
            Text("Search Logs"),
          ],
        ),
        content: const TextField(
          decoration: InputDecoration(
            hintText: "Search by class, teacher, or date...",
            prefixIcon: Icon(Icons.search_rounded),
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Search"),
          ),
        ],
      ),
    );
  }

  void _showOptionsMenu() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.download_rounded),
              title: const Text("Export Logs"),
              onTap: () {
                Navigator.pop(context);
                // Handle export
              },
            ),
            ListTile(
              leading: const Icon(Icons.refresh_rounded),
              title: const Text("Refresh Data"),
              onTap: () {
                Navigator.pop(context);
                // Handle refresh
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_rounded),
              title: const Text("Log Settings"),
              onTap: () {
                Navigator.pop(context);
                // Handle settings
              },
            ),
          ],
        ),
      ),
    );
  }
}

// Enhanced data models
enum AttendanceStatus { excellent, good, poor, present, absent, late }

class ClassLog {
  final String id;
  final String className;
  final int attendance;
  final int totalStudents;
  final int presentStudents;
  final DateTime date;
  final String teacher;
  final String duration;
  final AttendanceStatus status;

  ClassLog({
    required this.id,
    required this.className,
    required this.attendance,
    required this.totalStudents,
    required this.presentStudents,
    required this.date,
    required this.teacher,
    required this.duration,
    required this.status,
  });
}

/// ENHANCED SETTINGS SCREEN (Admin)
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;

  // Settings states
  bool _popupChecksEnabled = true;
  int _popupFrequencySeconds = 120;
  int _qrExpiryMinutes = 5;
  bool _notificationsEnabled = true;
  bool _autoBackupEnabled = false;
  String _backupFrequency = "Daily";
  bool _darkModeEnabled = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("System Settings"),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.restore_rounded),
            onPressed: _showResetDialog,
          ),
        ],
      ),
      body: FadeTransition(
        opacity: Tween<double>(begin: 0.0, end: 1.0).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeInOut,
          ),
        ),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
            ),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSectionHeader(
                  "Attendance Settings",
                  Icons.school_rounded,
                ),
                _buildAttendanceSettings(),
                const SizedBox(height: 24),
                _buildSectionHeader("App Settings", Icons.settings_rounded),
                _buildAppSettings(),
                const SizedBox(height: 24),
                _buildSectionHeader("Data & Backup", Icons.backup_rounded),
                _buildDataSettings(),
                const SizedBox(height: 24),
                _buildSectionHeader("Advanced", Icons.tune_rounded),
                _buildAdvancedSettings(),
                const SizedBox(height: 32),
                _buildActionButtons(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              // ignore: deprecated_member_use
              color: const Color(0xFF6366F1).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: const Color(0xFF6366F1), size: 20),
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1F2937),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceSettings() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          SwitchListTile(
            value: _popupChecksEnabled,
            onChanged: (value) => setState(() => _popupChecksEnabled = value),
            title: const Text("Enable Pop-up Checks"),
            subtitle: const Text(
              "Random attentiveness verification during online classes",
            ),
            secondary: const Icon(Icons.quiz_rounded, color: Color(0xFF6366F1)),
            activeThumbColor: const Color(0xFF6366F1),
          ),
          if (_popupChecksEnabled) ...[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.timer_rounded,
                color: Color(0xFF6366F1),
              ),
              title: const Text("Pop-up Frequency"),
              subtitle: Text("Every $_popupFrequencySeconds seconds"),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_rounded),
                    onPressed: _popupFrequencySeconds > 60
                        ? () => setState(() => _popupFrequencySeconds -= 30)
                        : null,
                  ),
                  Text("${_popupFrequencySeconds}s"),
                  IconButton(
                    icon: const Icon(Icons.add_rounded),
                    onPressed: _popupFrequencySeconds < 300
                        ? () => setState(() => _popupFrequencySeconds += 30)
                        : null,
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 1),
          ListTile(
            leading: const Icon(
              Icons.qr_code_rounded,
              color: Color(0xFF6366F1),
            ),
            title: const Text("QR Code Expiry"),
            subtitle: Text("$_qrExpiryMinutes minutes"),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove_rounded),
                  onPressed: _qrExpiryMinutes > 1
                      ? () => setState(() => _qrExpiryMinutes--)
                      : null,
                ),
                Text("${_qrExpiryMinutes}m"),
                IconButton(
                  icon: const Icon(Icons.add_rounded),
                  onPressed: _qrExpiryMinutes < 15
                      ? () => setState(() => _qrExpiryMinutes++)
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppSettings() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          SwitchListTile(
            value: _notificationsEnabled,
            onChanged: (value) => setState(() => _notificationsEnabled = value),
            title: const Text("Push Notifications"),
            subtitle: const Text("Receive alerts and updates"),
            secondary: const Icon(
              Icons.notifications_rounded,
              color: Color(0xFF6366F1),
            ),
            activeThumbColor: const Color(0xFF6366F1),
          ),
          const Divider(height: 1),
          SwitchListTile(
            value: _darkModeEnabled,
            onChanged: (value) => setState(() => _darkModeEnabled = value),
            title: const Text("Dark Mode"),
            subtitle: const Text("Use dark theme"),
            secondary: const Icon(
              Icons.dark_mode_rounded,
              color: Color(0xFF6366F1),
            ),
            activeThumbColor: const Color(0xFF6366F1),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(
              Icons.language_rounded,
              color: Color(0xFF6366F1),
            ),
            title: const Text("Language"),
            subtitle: const Text("English (US)"),
            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
            onTap: _showLanguageDialog,
          ),
        ],
      ),
    );
  }

  Widget _buildDataSettings() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          SwitchListTile(
            value: _autoBackupEnabled,
            onChanged: (value) => setState(() => _autoBackupEnabled = value),
            title: const Text("Auto Backup"),
            subtitle: const Text("Automatically backup attendance data"),
            secondary: const Icon(
              Icons.backup_rounded,
              color: Color(0xFF6366F1),
            ),
            activeThumbColor: const Color(0xFF6366F1),
          ),
          if (_autoBackupEnabled) ...[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(
                Icons.schedule_rounded,
                color: Color(0xFF6366F1),
              ),
              title: const Text("Backup Frequency"),
              subtitle: Text(_backupFrequency),
              trailing: DropdownButton<String>(
                value: _backupFrequency,
                underline: Container(),
                items: ["Daily", "Weekly", "Monthly"]
                    .map(
                      (freq) =>
                      DropdownMenuItem(value: freq, child: Text(freq)),
                )
                    .toList(),
                onChanged: (value) => setState(() => _backupFrequency = value!),
              ),
            ),
          ],
          const Divider(height: 1),
          ListTile(
            leading: const Icon(
              Icons.cloud_download_rounded,
              color: Color(0xFF6366F1),
            ),
            title: const Text("Export All Data"),
            subtitle: const Text("Download complete attendance database"),
            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
            onTap: _showExportDialog,
          ),
        ],
      ),
    );
  }

  Widget _buildAdvancedSettings() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(
              Icons.security_rounded,
              color: Color(0xFF6366F1),
            ),
            title: const Text("Security Settings"),
            subtitle: const Text("Manage access and permissions"),
            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
            onTap: () => _showFeatureDialog("Security Settings"),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(
              Icons.analytics_rounded,
              color: Color(0xFF6366F1),
            ),
            title: const Text("Analytics Preferences"),
            subtitle: const Text("Configure data collection and reports"),
            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
            onTap: () => _showFeatureDialog("Analytics Preferences"),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.api_rounded, color: Color(0xFF6366F1)),
            title: const Text("API Settings"),
            subtitle: const Text("Manage external integrations"),
            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
            onTap: () => _showFeatureDialog("API Settings"),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _saveSettings,
                icon: const Icon(Icons.save_rounded),
                label: const Text("Save Settings"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _showResetDialog,
                icon: const Icon(Icons.restore_rounded),
                label: const Text("Reset to Default"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFEF4444),
                  side: const BorderSide(color: Color(0xFFEF4444)),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Icon(Icons.info_outline_rounded, color: Color(0xFF6B7280)),
              const SizedBox(height: 8),
              const Text(
                "App Version 1.0.0",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF374151),
                ),
              ),
              Text(
                "Last updated: ${DateFormat('MMM dd, yyyy').format(DateTime.now())}",
                style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _saveSettings() {
    // Simulate saving settings
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Settings saved successfully"),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xFF10B981),
      ),
    );
  }

  void _showResetDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_rounded, color: Color(0xFFF59E0B)),
            SizedBox(width: 12),
            Text("Reset Settings"),
          ],
        ),
        content: const Text(
          "Are you sure you want to reset all settings to default values? This action cannot be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _popupChecksEnabled = true;
                _popupFrequencySeconds = 120;
                _qrExpiryMinutes = 5;
                _notificationsEnabled = true;
                _autoBackupEnabled = false;
                _backupFrequency = "Daily";
                _darkModeEnabled = false;
              });
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Settings reset to default"),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text("Reset"),
          ),
        ],
      ),
    );
  }

  void _showLanguageDialog() {
    final languages = [
      "English (US)",
      "English (UK)",
      "Spanish",
      "French",
      "German",
    ];
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text("Select Language"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: languages
              .map(
                (lang) => ListTile(
              title: Text(lang),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("Language changed to $lang"),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          )
              .toList(),
        ),
      ),
    );
  }

  void _showExportDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.cloud_download_rounded, color: Color(0xFF6366F1)),
            SizedBox(width: 12),
            Text("Export Data"),
          ],
        ),
        content: const Text("Choose export format and date range:"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Exporting data..."),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
            child: const Text("Export"),
          ),
        ],
      ),
    );
  }

  void _showFeatureDialog(String feature) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                // ignore: deprecated_member_use
                color: const Color(0xFF6366F1).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.construction_rounded,
                color: Color(0xFF6366F1),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(feature)),
          ],
        ),
        content: const Text(
          "This advanced feature is coming soon! We're working on implementing comprehensive settings for enterprise users.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Got it"),
          ),
        ],
      ),
    );
  }
}

/// IMPROVED CLASS ATTENDANCE SCREEN
class ClassAttendanceScreen extends StatefulWidget {
  final String classId;
  final String className;

  const ClassAttendanceScreen({
    super.key,
    required this.classId,
    required this.className,
  });

  @override
  State<ClassAttendanceScreen> createState() => _ClassAttendanceScreenState();
}

class _ClassAttendanceScreenState extends State<ClassAttendanceScreen>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  String _selectedFilter = "All";
  String _searchQuery = "";
  DateTime _selectedDate = DateTime.now();
  bool _isExporting = false;

  final TextEditingController _searchController = TextEditingController();

  // Enhanced student data structure
  List<Student> _students = [];
  List<Student> _filteredStudents = [];

  @override
  void initState() {
    super.initState();
    _initializeStudents();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _animationController.forward();
    _filteredStudents = _students;
  }

  @override
  void dispose() {
    _animationController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _initializeStudents() {
    // Enhanced dummy data - in real app, this would come from API/database
    _students = [
      Student(
        id: "S001",
        name: "Alice Johnson",
        rollNumber: "CSE21001",
        status: AttendanceStatus.present,
        checkInTime: DateTime.now().subtract(
          const Duration(hours: 2, minutes: 15),
        ),
        profileImageUrl: null,
        totalClasses: 45,
        attendedClasses: 42,
      ),
      Student(
        id: "S002",
        name: "Bob Smith",
        rollNumber: "CSE21002",
        status: AttendanceStatus.absent,
        checkInTime: null,
        profileImageUrl: null,
        totalClasses: 45,
        attendedClasses: 38,
      ),
      Student(
        id: "S003",
        name: "Charlie Brown",
        rollNumber: "CSE21003",
        status: AttendanceStatus.present,
        checkInTime: DateTime.now().subtract(
          const Duration(hours: 1, minutes: 45),
        ),
        profileImageUrl: null,
        totalClasses: 45,
        attendedClasses: 44,
      ),
      Student(
        id: "S004",
        name: "Diana Prince",
        rollNumber: "CSE21004",
        status: AttendanceStatus.late,
        checkInTime: DateTime.now().subtract(const Duration(minutes: 30)),
        profileImageUrl: null,
        totalClasses: 45,
        attendedClasses: 40,
      ),
      Student(
        id: "S005",
        name: "Ethan Hunt",
        rollNumber: "CSE21005",
        status: AttendanceStatus.present,
        checkInTime: DateTime.now().subtract(const Duration(hours: 2)),
        profileImageUrl: null,
        totalClasses: 45,
        attendedClasses: 43,
      ),
      Student(
        id: "S006",
        name: "Fiona Green",
        rollNumber: "CSE21006",
        status: AttendanceStatus.absent,
        checkInTime: null,
        profileImageUrl: null,
        totalClasses: 45,
        attendedClasses: 35,
      ),
    ];
  }

  void _filterStudents() {
    setState(() {
      _filteredStudents = _students.where((student) {
        bool matchesSearch =
            student.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                student.rollNumber.toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                );

        bool matchesFilter =
            _selectedFilter == "All" ||
                _getStatusText(student.status).toLowerCase() ==
                    _selectedFilter.toLowerCase();

        return matchesSearch && matchesFilter;
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.className, style: const TextStyle(fontSize: 18)),
            Text(
              DateFormat('MMM dd, yyyy').format(_selectedDate),
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
            ),
          ],
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_today_rounded),
            onPressed: _showDatePicker,
          ),
          IconButton(
            icon: _isExporting
                ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : const Icon(Icons.download_rounded),
            onPressed: _isExporting ? null : _exportAttendance,
          ),
        ],
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
            ),
          ),
          child: Column(
            children: [
              _buildHeader(),
              _buildSearchAndFilter(),
              _buildAttendanceStats(),
              Expanded(child: _buildStudentsList()),
            ],
          ),
        ),
      ),
      floatingActionButton: _buildFloatingActionButton(),
    );
  }

  Widget _buildHeader() {
    final presentCount = _students
        .where((s) => s.status == AttendanceStatus.present)
        .length;
    final absentCount = _students
        .where((s) => s.status == AttendanceStatus.absent)
        .length;
    final lateCount = _students
        .where((s) => s.status == AttendanceStatus.late)
        .length;
    final totalStudents = _students.length;
    final attendancePercentage = totalStudents > 0
        ? ((presentCount + lateCount) / totalStudents * 100)
        : 0;

    return Container(
      margin: const EdgeInsets.all(20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            attendancePercentage >= 80
                ? const Color(0xFF10B981)
                : attendancePercentage >= 60
                ? const Color(0xFFF59E0B)
                : const Color(0xFFEF4444),
            attendancePercentage >= 80
                ? const Color(0xFF059669)
                : attendancePercentage >= 60
                ? const Color(0xFFD97706)
                : const Color(0xFFDC2626),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color:
            (attendancePercentage >= 80
                ? const Color(0xFF10B981)
                : attendancePercentage >= 60
                ? const Color(0xFFF59E0B)
                : const Color(0xFFEF4444))
            // ignore: deprecated_member_use
                .withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Today's Attendance",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "${attendancePercentage.toStringAsFixed(1)}%",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "$presentCount Present • $absentCount Absent • $lateCount Late",
                  style: TextStyle(
                    // ignore: deprecated_member_use
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              // ignore: deprecated_member_use
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.groups_rounded,
              size: 40,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilter() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    // ignore: deprecated_member_use
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (value) {
                  _searchQuery = value;
                  _filterStudents();
                },
                decoration: const InputDecoration(
                  hintText: "Search students...",
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: Color(0xFF6B7280),
                  ),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  // ignore: deprecated_member_use
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: PopupMenuButton<String>(
              icon: const Icon(
                Icons.filter_list_rounded,
                color: Color(0xFF6B7280),
              ),
              onSelected: (value) {
                setState(() {
                  _selectedFilter = value;
                });
                _filterStudents();
              },
              itemBuilder: (context) => [
                const PopupMenuItem<String>(
                  value: 'All',
                  child: Text('All Students'),
                ),
                const PopupMenuItem<String>(
                  value: 'Present',
                  child: Text('Present Only'),
                ),
                const PopupMenuItem<String>(
                  value: 'Absent',
                  child: Text('Absent Only'),
                ),
                const PopupMenuItem<String>(
                  value: 'Late',
                  child: Text('Late Only'),
                ),
              ],
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceStats() {
    final stats = [
      {
        "label": "Present",
        "count": _students
            .where((s) => s.status == AttendanceStatus.present)
            .length,
        "color": Color(0xFF10B981),
      },
      {
        "label": "Absent",
        "count": _students
            .where((s) => s.status == AttendanceStatus.absent)
            .length,
        "color": Color(0xFFEF4444),
      },
      {
        "label": "Late",
        "count": _students
            .where((s) => s.status == AttendanceStatus.late)
            .length,
        "color": Color(0xFFF59E0B),
      },
    ];

    return Container(
      margin: const EdgeInsets.all(20),
      child: Row(
        children: stats
            .map(
              (stat) => Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    // ignore: deprecated_member_use
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Text(
                    "${stat['count']}",
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: stat['color'] as Color,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    stat['label'] as String,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                ],
              ),
            ),
          ),
        )
            .toList(),
      ),
    );
  }

  Widget _buildStudentsList() {
    if (_filteredStudents.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: _filteredStudents.length,
      itemBuilder: (context, index) {
        final student = _filteredStudents[index];
        return _buildStudentCard(student, index);
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              // ignore: deprecated_member_use
              color: const Color(0xFF6B7280).withOpacity(0.1),
              borderRadius: BorderRadius.circular(50),
            ),
            child: const Icon(
              Icons.search_off_rounded,
              size: 50,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            "No students found",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "Try adjusting your search or filter",
            style: TextStyle(fontSize: 14, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentCard(Student student, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showStudentDetails(student),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  // ignore: deprecated_member_use
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _buildStudentAvatar(student),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          student.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          student.rollNumber,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                        if (student.checkInTime != null) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.access_time_rounded,
                                size: 14,
                                color: Color(0xFF6B7280),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                DateFormat(
                                  'HH:mm',
                                ).format(student.checkInTime!),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _buildStatusChip(student.status),
                      const SizedBox(height: 8),
                      Text(
                        "${((student.attendedClasses / student.totalClasses) * 100).toStringAsFixed(0)}%",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _getAttendancePercentageColor(
                            student.attendedClasses / student.totalClasses,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStudentAvatar(Student student) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _getStatusColor(student.status),
            // ignore: deprecated_member_use
            _getStatusColor(student.status).withOpacity(0.7),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Text(
          student.name
              .split(' ')
              .map<String>((e) => e[0])
              .take(2)
              .join()
              .toUpperCase(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip(AttendanceStatus status) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        // ignore: deprecated_member_use
        color: _getStatusColor(status).withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          // ignore: deprecated_member_use
          color: _getStatusColor(status).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: _getStatusColor(status),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _getStatusText(status),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _getStatusColor(status),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingActionButton() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ignore: deprecated_member_use
            color: const Color(0xFF6366F1).withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: FloatingActionButton(
        backgroundColor: Colors.transparent,
        elevation: 0,
        onPressed: _showMarkAttendanceDialog,
        child: const Icon(Icons.edit_rounded, color: Colors.white, size: 28),
      ),
    );
  }

  Color _getStatusColor(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return const Color(0xFF10B981);
      case AttendanceStatus.absent:
        return const Color(0xFFEF4444);
      case AttendanceStatus.late:
        return const Color(0xFFF59E0B);
      case AttendanceStatus.excellent: // Not expected for individual students
      case AttendanceStatus.good: // Not expected for individual students
      case AttendanceStatus.poor: // Not expected for individual students
        return const Color(0xFF6B7280); // Neutral color
    }
  }

  String _getStatusText(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return "Present";
      case AttendanceStatus.absent:
        return "Absent";
      case AttendanceStatus.late:
        return "Late";
      case AttendanceStatus.excellent: // Not expected for individual students
      case AttendanceStatus.good: // Not expected for individual students
      case AttendanceStatus.poor: // Not expected for individual students
        return "Unknown";
    }
  }

  Color _getAttendancePercentageColor(double percentage) {
    if (percentage >= 0.8) return const Color(0xFF10B981);
    if (percentage >= 0.6) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  void _showDatePicker() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF6366F1),
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Color(0xFF1F2937),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
      // In real app, fetch attendance data for selected date
    }
  }

  void _exportAttendance() async {
    setState(() {
      _isExporting = true;
    });

    // Simulate export process
    await Future.delayed(const Duration(seconds: 2));

    setState(() {
      _isExporting = false;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white),
              const SizedBox(width: 12),
              Text("${widget.className} attendance exported successfully!"),
            ],
          ),
          backgroundColor: const Color(0xFF10B981),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showStudentDetails(Student student) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StudentDetailsSheet(student: student),
    );
  }

  void _showMarkAttendanceDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.edit_rounded, color: Color(0xFF6366F1)),
            SizedBox(width: 12),
            Text("Mark Attendance"),
          ],
        ),
        content: const Text("Choose how you want to mark attendance:"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _showBulkMarkDialog();
            },
            icon: const Icon(Icons.groups_rounded),
            label: const Text("Bulk Mark"),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  void _showBulkMarkDialog() {
    AttendanceStatus? selectedStatus;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text("Bulk Mark Attendance"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Mark all students as:"),
              const SizedBox(height: 16),
              ...[
                AttendanceStatus.present,
                AttendanceStatus.absent,
                AttendanceStatus.late,
              ].map(
                    (status) => RadioListTile<AttendanceStatus>(
                  title: Text(_getStatusText(status)),
                  value: status,
                  // ignore: deprecated_member_use
                  groupValue: selectedStatus,
                  // ignore: deprecated_member_use
                  onChanged: (value) =>
                      setDialogState(() => selectedStatus = value),
                  activeColor: _getStatusColor(status),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: selectedStatus != null
                  ? () {
                _bulkMarkAttendance(selectedStatus!);
                Navigator.pop(context);
              }
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
              ),
              child: const Text("Mark All"),
            ),
          ],
        ),
      ),
    );
  }

  void _bulkMarkAttendance(AttendanceStatus status) {
    setState(() {
      for (int i = 0; i < _students.length; i++) {
        _students[i] = _students[i].copyWith(
          status: status,
          checkInTime: status != AttendanceStatus.absent
              ? DateTime.now()
              : null,
        );
      }
    });
    _filterStudents();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "All students marked as ${_getStatusText(status).toLowerCase()}",
        ),
        backgroundColor: _getStatusColor(status),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

// Enhanced Student model
class Student {
  final String id;
  final String name;
  final String rollNumber;
  final AttendanceStatus status;
  final DateTime? checkInTime;
  final String? profileImageUrl;
  final int totalClasses;
  final int attendedClasses;

  Student({
    required this.id,
    required this.name,
    required this.rollNumber,
    required this.status,
    this.checkInTime,
    this.profileImageUrl,
    required this.totalClasses,
    required this.attendedClasses,
  });

  Student copyWith({
    String? id,
    String? name,
    String? rollNumber,
    AttendanceStatus? status,
    DateTime? checkInTime,
    String? profileImageUrl,
    int? totalClasses,
    int? attendedClasses,
  }) {
    return Student(
      id: id ?? this.id,
      name: name ?? this.name,
      rollNumber: rollNumber ?? this.rollNumber,
      status: status ?? this.status,
      checkInTime: checkInTime ?? this.checkInTime,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      totalClasses: totalClasses ?? this.totalClasses,
      attendedClasses: attendedClasses ?? this.attendedClasses,
    );
  }
}

// Student Details Bottom Sheet
class StudentDetailsSheet extends StatelessWidget {
  final Student student;

  const StudentDetailsSheet({super.key, required this.student});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _getStatusColor(student.status),
                      // ignore: deprecated_member_use
                      _getStatusColor(student.status).withOpacity(0.7),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Center(
                  child: Text(
                    student.name
                        .split(' ')
                        .map<String>((e) => e[0])
                        .take(2)
                        .join()
                        .toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    Text(
                      student.rollNumber,
                      style: const TextStyle(
                        fontSize: 16,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildDetailRow(
            "Status",
            _getStatusText(student.status),
            _getStatusColor(student.status),
          ),
          if (student.checkInTime != null)
            _buildDetailRow(
              "Check-in Time",
              DateFormat('MMM dd, yyyy HH:mm').format(student.checkInTime!),
              const Color(0xFF6B7280),
            ),
          _buildDetailRow(
            "Overall Attendance",
            "${((student.attendedClasses / student.totalClasses) * 100).toStringAsFixed(1)}%",
            _getAttendancePercentageColor(
              student.attendedClasses / student.totalClasses,
            ),
          ),
          _buildDetailRow(
            "Classes Attended",
            "${student.attendedClasses} / ${student.totalClasses}",
            const Color(0xFF6B7280),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    // Handle individual status change
                    _showChangeStatusDialog(context, student);
                  },
                  icon: const Icon(Icons.edit_rounded),
                  label: const Text("Change Status"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text("Close"),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF6B7280),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, Color valueColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 16, color: Color(0xFF6B7280)),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return const Color(0xFF10B981);
      case AttendanceStatus.absent:
        return const Color(0xFFEF4444);
      case AttendanceStatus.late:
        return const Color(0xFFF59E0B);
      case AttendanceStatus.excellent: // Not expected for individual students
      case AttendanceStatus.good: // Not expected for individual students
      case AttendanceStatus.poor: // Not expected for individual students
        return const Color(0xFF6B7280); // Neutral color
    }
  }

  String _getStatusText(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return "Present";
      case AttendanceStatus.absent:
        return "Absent";
      case AttendanceStatus.late:
        return "Late";
      case AttendanceStatus.excellent: // Not expected for individual students
      case AttendanceStatus.good: // Not expected for individual students
      case AttendanceStatus.poor: // Not expected for individual students
        return "Unknown";
    }
  }

  Color _getAttendancePercentageColor(double percentage) {
    if (percentage >= 0.8) return const Color(0xFF10B981);
    if (percentage >= 0.6) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  void _showChangeStatusDialog(BuildContext context, Student student) {
    // This would be implemented in the parent widget
    // For now, we'll just show a simple dialog
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text("Change ${student.name}'s Status"),
        content: const Text(
          "Individual status change functionality would be implemented here.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
            child: const Text("Update"),
          ),
        ],
      ),
    );
  }
}



// ------------------- TIMER SCREEN -------------------
class TimerScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const TimerScreen({super.key, required this.onComplete});

  @override
  _TimerScreenState createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  int secondsLeft = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (secondsLeft > 0) {
        setState(() {
          secondsLeft--;
        });
      } else {
        timer.cancel();
        widget.onComplete();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Stay on this page")),
      body: Center(
        child: Text(
          "Please wait: $secondsLeft s",
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
// ------------------- END TIMER SCREEN -------------------











// ------------------- Corrected Code from the Original File -------------------




// ... All other classes from your original file go here.
// Make sure to remove any duplicate definitions and correct any other errors.