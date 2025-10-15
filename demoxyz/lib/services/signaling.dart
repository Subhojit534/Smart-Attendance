import 'dart:convert';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import "package:web_socket_channel/io.dart";

class Signaling {
  final String roomId;
  final String userId;
  final String serverUrl;
  RTCPeerConnection? _peerConnection;
  final _localRenderer = RTCVideoRenderer();
  final _remoteRenderer = RTCVideoRenderer();
  late IOWebSocketChannel _channel;

  RTCVideoRenderer get localRenderer => _localRenderer;
  RTCVideoRenderer get remoteRenderer => _remoteRenderer;

  Signaling({required this.roomId, required this.userId, required this.serverUrl});

  Future<void> init() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();

    // Connect to signaling server
    _channel = IOWebSocketChannel.connect("$serverUrl/ws/$roomId/$userId");
    _channel.stream.listen((event) {
      final data = jsonDecode(event);
      _onMessage(data);
    });

    // Setup WebRTC
    final config = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ]
    };
    _peerConnection = await createPeerConnection(config);

    // Local stream
    final mediaStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': {'facingMode': 'user'},
    });
    _localRenderer.srcObject = mediaStream;
    for (var track in mediaStream.getTracks()) {
      _peerConnection?.addTrack(track, mediaStream);
    }

    // Remote stream
    _peerConnection?.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _remoteRenderer.srcObject = event.streams[0];
      }
    };

    // ICE candidates
    _peerConnection?.onIceCandidate = (candidate) {
      _send({
        'type': 'ice',
        'to': 'broadcast',
        'payload': candidate.toMap(),
      });
    };
  }

  void _onMessage(dynamic data) async {
    switch (data['type']) {
      case 'offer':
        await _peerConnection?.setRemoteDescription(
          RTCSessionDescription(data['payload']['sdp'], data['payload']['type']),
        );
        final answer = await _peerConnection!.createAnswer();
        await _peerConnection!.setLocalDescription(answer);
        _send({'type': 'answer', 'to': data['from'], 'payload': answer.toMap()});
        break;

      case 'answer':
        await _peerConnection?.setRemoteDescription(
          RTCSessionDescription(data['payload']['sdp'], data['payload']['type']),
        );
        break;

      case 'ice':
        final candidate = RTCIceCandidate(
          data['payload']['candidate'],
          data['payload']['sdpMid'],
          data['payload']['sdpMLineIndex'],
        );
        await _peerConnection?.addCandidate(candidate);
        break;
    }
  }

  Future<void> makeCall() async {
    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);
    _send({'type': 'offer', 'to': 'broadcast', 'payload': offer.toMap()});
  }

  void _send(Map<String, dynamic> msg) {
    _channel.sink.add(jsonEncode(msg));
  }

  Future<void> dispose() async {
    await _localRenderer.dispose();
    await _remoteRenderer.dispose();
    await _peerConnection?.close();
    await _channel.sink.close();
  }
}
