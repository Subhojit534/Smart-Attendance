// lib/qr_scanner_page.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

// <-- IMPORTANT: change this to your backend URL/port -->
const String BASE_URL = "http://10.78.201.134:8000";

class QRScannerPage extends StatefulWidget {
  final CameraDescription camera;
  const QRScannerPage({super.key, required this.camera});

  @override
  State<QRScannerPage> createState() => _QRScannerPageState();
}

class _QRScannerPageState extends State<QRScannerPage> with WidgetsBindingObserver {
  late CameraController _cameraController;
  late Future<void> _initializeCameraControllerFuture;
  final MobileScannerController _qrScannerController = MobileScannerController();

  bool _isCooldown = false;
  int _cooldownTime = 0;
  Timer? _cooldownTimer;

  String? _qrPayload1;
  String? _qrPayload2;

  bool _isProcessingFace = false;
  bool _faceDone = false; // after successful recognition => true

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkCooldownStatus();
    _initializeCamera(widget.camera);
  }

  void _checkCooldownStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final blockUntilTimestamp = prefs.getInt('blockUntil');
    if (blockUntilTimestamp != null) {
      final blockUntil = DateTime.fromMillisecondsSinceEpoch(blockUntilTimestamp);
      final now = DateTime.now();
      if (blockUntil.isAfter(now)) {
        final remainingSeconds = blockUntil.difference(now).inSeconds;
        _startCooldown(initialTime: remainingSeconds);
      }
    }
  }

  void _initializeCamera(CameraDescription cameraDescription) {
    _cameraController = CameraController(cameraDescription, ResolutionPreset.medium);
    _initializeCameraControllerFuture = _cameraController.initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _qrScannerController.dispose();
    try {
      _cameraController.dispose();
    } catch (_) {}
    _cooldownTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _startCooldown();
    }
  }

  void _startCooldown({int initialTime = 30}) async {
    final prefs = await SharedPreferences.getInstance();
    final blockUntil = DateTime.now().add(Duration(seconds: initialTime));
    await prefs.setInt('blockUntil', blockUntil.millisecondsSinceEpoch);

    _qrScannerController.stop();
    setState(() {
      _isCooldown = true;
      _cooldownTime = initialTime;
    });

    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (_cooldownTime > 1) {
        setState(() => _cooldownTime--);
      } else {
        timer.cancel();
        await prefs.remove('blockUntil');
        setState(() {
          _isCooldown = false;
        });
        _qrScannerController.start();
      }
    });
  }

  /// Capture picture using camera controller, send to backend as multipart
  Future<void> _takePictureAndRecognize() async {
    if (_isProcessingFace) return;
    setState(() => _isProcessingFace = true);

    try {
      // ensure controller is ready
      await _initializeCameraControllerFuture;

      // take picture
      final XFile image = await _cameraController.takePicture();

      // build multipart request
      final uri = Uri.parse("$BASE_URL/student/scan_face");
      final request = http.MultipartRequest("POST", uri);
      request.files.add(await http.MultipartFile.fromPath("file", image.path));

      final streamedResp = await request.send();
      final respStr = await streamedResp.stream.bytesToString();

      // parse response
      final data = jsonDecode(respStr);
      if (streamedResp.statusCode == 200 && data['status'] == 'ok') {
        final studentId = data['student'] ?? 'Unknown';
        _showStatusDialog(
          "Success",
          "Face recognized as $studentId. Now scan the second QR code.",
          Colors.green,
          onClose: () {
            setState(() => _faceDone = true);
            // restart QR scanner so second QR is detected
            _qrScannerController.start();
          },
        );
      } else {
        _showStatusDialog("Error", data['message'] ?? "Face not recognized", Colors.red);
      }
    } catch (e) {
      _showStatusDialog("Error", "Network / capture error: $e", Colors.red);
    } finally {
      setState(() => _isProcessingFace = false);
    }
  }

  /// Called when MobileScanner detects barcodes
  void _onQRDetect(BarcodeCapture capture) {
    if (_isCooldown) return;
    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;
    final rawValue = barcodes.first.rawValue;
    if (rawValue == null) return;

    // If first payload not present -> first QR
    if (_qrPayload1 == null) {
      _qrScannerController.stop();
      setState(() => _qrPayload1 = rawValue);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("✅ First QR scanned. Please capture your face."),
          behavior: SnackBarBehavior.floating,
        ),
      );
      // keep camera preview running (camera preview and MobileScanner overlay both active)
      return;
    }

    // Only accept second QR if face step finished
    if (_qrPayload2 == null && _faceDone) {
      _qrScannerController.stop();
      setState(() => _qrPayload2 = rawValue);

      // You can call backend mark attendance here if desired.
      // e.g. await http.post("$BASE_URL/student/mark_attendance", body: {...});

      _showStatusDialog(
        "Attendance Complete",
        "🎉 Second QR scanned. Attendance marked!",
        Colors.green,
        onClose: () {
          // reset
          setState(() {
            _qrPayload1 = null;
            _qrPayload2 = null;
            _faceDone = false;
          });
        },
      );
    }
  }

  void _showStatusDialog(String title, String message, Color color, {VoidCallback? onClose}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: [
          Icon(color == Colors.green ? Icons.check_circle : Icons.error, color: color),
          const SizedBox(width: 8),
          Text(title, style: TextStyle(color: color)),
        ]),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              if (onClose != null) onClose();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      appBar: AppBar(title: const Text('Scan QR Code'), centerTitle: true),
      body: _isCooldown
          ? Center(child: Text("🔒 Scanner locked for $_cooldownTime sec"))
          : FutureBuilder<void>(
        future: _initializeCameraControllerFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Center(
                child: SizedBox(
                  width: size.width * 0.8,
                  height: size.width * 0.8,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(children: [
                      CameraPreview(_cameraController),
                      // mobile_scanner overlay — keeps listening (controller controls start/stop)
                      MobileScanner(controller: _qrScannerController, onDetect: _onQRDetect),
                    ]),
                  ),
                ),
              ),
              if (_qrPayload1 != null && !_faceDone)
                Positioned(
                  bottom: 110,
                  child: ElevatedButton.icon(
                    onPressed: _isProcessingFace ? null : _takePictureAndRecognize,
                    icon: _isProcessingFace
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.camera_alt),
                    label: Text(_isProcessingFace ? "Processing..." : "Capture & Recognize"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.purple,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
