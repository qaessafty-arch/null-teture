import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/gesture_event.dart';

class GestureClient extends ChangeNotifier {
  String _url;
  WebSocketChannel? _channel;
  TrackingState _state = TrackingState.offline;
  String? _statusMessage;
  GestureCursor? _lastCursor;
  Uint8List? _previewImage;
  double _fps = 0;
  bool _isDisposed = false;
  Timer? _reconnectTimer;
  int _reconnectDelayMs = 500;

  final _eventController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get events => _eventController.stream;

  GestureClient({String url = 'ws://127.0.0.1:8765'}) : _url = url {
    connect();
  }

  String get url => _url;
  TrackingState get state => _state;
  String? get statusMessage => _statusMessage;
  GestureCursor? get lastCursor => _lastCursor;
  Uint8List? get previewImage => _previewImage;
  double get fps => _fps;
  bool get isConnected => _state == TrackingState.ok || _state == TrackingState.searching;

  set url(String newUrl) {
    if (_url == newUrl) return;
    _url = newUrl;
    disconnect();
    connect();
  }

  void connect() {
    if (_isDisposed) return;
    _reconnectTimer?.cancel();
    _setState(TrackingState.connecting, 'Connecting to $_url...');

    try {
      final uri = Uri.parse(_url);
      _channel = WebSocketChannel.connect(uri);

      _channel!.stream.listen(
        _onMessage,
        onError: (err) {
          _setState(TrackingState.offline, 'Connection error');
          _scheduleReconnect();
        },
        onDone: () {
          _setState(TrackingState.offline, 'Disconnected');
          _scheduleReconnect();
        },
        cancelOnError: true,
      );

      _reconnectDelayMs = 500;
    } catch (e) {
      _setState(TrackingState.offline, 'Failed to connect: $e');
      _scheduleReconnect();
    }
  }

  void disconnect() {
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _channel = null;
    _setState(TrackingState.offline, 'Offline');
  }

  void _scheduleReconnect() {
    if (_isDisposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(milliseconds: _reconnectDelayMs), () {
      connect();
    });
    _reconnectDelayMs = (_reconnectDelayMs * 1.5).clamp(500, 5000).toInt();
  }

  void _onMessage(dynamic raw) {
    try {
      final Map<String, dynamic> data = jsonDecode(raw as String) as Map<String, dynamic>;
      final type = data['type'] as String?;

      if (type == 'status') {
        final st = data['status'] as String?;
        if (st == 'ok') {
          _setState(TrackingState.ok, 'Tracking active');
        } else if (st == 'searching') {
          _setState(TrackingState.searching, 'Searching for hand...');
        } else if (st == 'camera_error' || st == 'hung') {
          _setState(TrackingState.error, 'Camera error / hung');
        }
        if (data['fps'] != null) {
          _fps = (data['fps'] as num).toDouble();
        }
      } else if (type == 'preview') {
        final b64 = data['image'] as String?;
        if (b64 != null && b64.isNotEmpty) {
          _previewImage = base64Decode(b64);
          notifyListeners();
        }
      } else if (type == 'cursor') {
        _lastCursor = GestureCursor.fromJson(data);
        notifyListeners();
      }

      _eventController.add(data);
    } catch (e) {
      // Ignore parse glitches
    }
  }

  void send(Map<String, dynamic> msg) {
    if (_channel != null) {
      _channel!.sink.add(jsonEncode(msg));
    }
  }

  void _setState(TrackingState s, [String? msg]) {
    if (_state != s || _statusMessage != msg) {
      _state = s;
      _statusMessage = msg;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _eventController.close();
    super.dispose();
  }
}
