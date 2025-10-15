import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:visibility_detector/visibility_detector.dart';

class StudentQRScreen extends StatefulWidget {
  const StudentQRScreen({super.key});

  @override
  State<StudentQRScreen> createState() => _StudentQRScreenState();
}

class _StudentQRScreenState extends State<StudentQRScreen>
    with WidgetsBindingObserver {
  bool _isStayTimerRunning = false;
  int _stayTimeLeft = 0;
  Timer? _stayTimer;

  bool _isCooldown = false;
  int _cooldownTimeLeft = 0;
  Timer? _cooldownTimer;

  bool _hasScanned = false; // avoid duplicate scans

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stayTimer?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  // Detect background
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isStayTimerRunning &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.inactive)) {
      _invalidateSession();
    }
  }

  void _startStayTimer() {
    if (_isStayTimerRunning || _isCooldown) return;

    setState(() {
      _isStayTimerRunning = true;
      _stayTimeLeft = 30;
    });

    _stayTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_stayTimeLeft > 1) {
        setState(() => _stayTimeLeft--);
      } else {
        timer.cancel();
        setState(() => _isStayTimerRunning = false);
        _showSnack("✅ You stayed for 30 sec");
      }
    });
  }

  void _invalidateSession() {
    _stayTimer?.cancel();
    setState(() {
      _isStayTimerRunning = false;
      _stayTimeLeft = 0;
    });
    _startCooldown();
    _showSnack("❌ Session invalidated. Cooldown started.");
  }

  void _startCooldown() {
    setState(() {
      _isCooldown = true;
      _cooldownTimeLeft = 30;
    });

    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_cooldownTimeLeft > 1) {
        setState(() => _cooldownTimeLeft--);
      } else {
        timer.cancel();
        setState(() => _isCooldown = false);
        _showSnack("👍 You can scan again now");
      }
    });
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: const Key("student-qr-visibility"),
      onVisibilityChanged: (info) {
        if (_isStayTimerRunning && info.visibleFraction < 1.0) {
          _invalidateSession();
        }
      },
      child: WillPopScope(
        onWillPop: () async {
          if (_isStayTimerRunning) {
            _showSnack("⚠ Please wait 30 sec before leaving");
            return false;
          }
          return true;
        },
        child: Scaffold(
          appBar: AppBar(title: const Text("Student QR Scan")),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Expanded(
                  child: !_isStayTimerRunning && !_isCooldown
                      ? MobileScanner(
                    onDetect: (capture) {
                      if (_hasScanned) return;
                      _hasScanned = true; // lock scan
                      final barcode = capture.barcodes.first;
                      if (barcode.rawValue != null) {
                        _showSnack("📸 QR Detected: ${barcode.rawValue}");
                        _startStayTimer(); // start lock after scan
                      }
                    },
                  )
                      : Center(
                    child: Card(
                      elevation: 6,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_isStayTimerRunning) ...[
                              const Text("Please stay in app for:",
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 10),
                              Text(
                                "$_stayTimeLeft sec",
                                style: const TextStyle(
                                    fontSize: 36,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blue),
                              ),
                              const SizedBox(height: 20),
                              const Text(
                                  "⚠ Don’t minimize, split, or overlay apps or your scan is invalid!",
                                  textAlign: TextAlign.center),
                            ] else if (_isCooldown) ...[
                              const Text(
                                  "⏳ Cooldown active. Wait before scanning again.",
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600)),
                              const SizedBox(height: 10),
                              Text(
                                "$_cooldownTimeLeft sec",
                                style: const TextStyle(
                                    fontSize: 36,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.red),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
