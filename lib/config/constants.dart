// lib/config/constants.dart

// IMPORTANT: This IP must be the local IP of the computer running the Python backend.
// Find it on Windows with `ipconfig` or on macOS/Linux with `ifconfig` or `ip a`.
const String YOUR_BACKEND_IP = "10.78.201.134";

// --- Server URLs ---
const String API_BASE_URL = "http://$YOUR_BACKEND_IP:8000"; // For main API (QR, Face)
const String SIGNALING_SERVER_URL = "ws://$YOUR_BACKEND_IP:8765"; // For Video Call Server (WebSocket)