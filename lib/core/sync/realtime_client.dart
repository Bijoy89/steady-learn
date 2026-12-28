import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/app_config.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../network/session_manager.dart';

class RealtimeClient {
  RealtimeClient(this._session);

  static const _tokenExpiredCode = 4401;
  static const _sessionRevokedCode = 4403;
  static const _syncEvents = {'sync.changed', 'order.updated'};

  final SessionManager _session;
  final _changes = StreamController<void>.broadcast();
  final _random = Random();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  int _failures = 0;
  bool _isWanted = false;

  Stream<void> get onServerChange => _changes.stream;

  void start() {
    if (_isWanted) return;
    _isWanted = true;
    _failures = 0;
    _connect();
  }

  Future<void> stop() async {
    _isWanted = false;
    _reconnectTimer?.cancel();
    await _close();
  }

  Future<void> _connect() async {
    final tokens = await _session.currentTokens();
    if (!_isWanted || tokens == null || _channel != null) return;

    final channel = WebSocketChannel.connect(Uri.parse(AppConfig.webSocketUrl));
    _channel = channel;
    try {
      await channel.ready;
    } on Object {
      if (identical(_channel, channel)) {
        _channel = null;
        _scheduleReconnect();
      }
      return;
    }
    if (!identical(_channel, channel)) return;

    _subscription = channel.stream.listen(
      _onFrame,
      onError: (Object _) {},
      onDone: () => _onClosed(channel),
    );
    _sendFrame({
      'type': 'auth',
      'data': {'token': tokens.accessToken},
    });
    _pingTimer = Timer.periodic(
      const Duration(seconds: 25),
      (_) => _sendFrame({'type': 'ping'}),
    );
  }

  void _onFrame(dynamic frame) {
    if (frame is! String) return;
    final Object? message;
    try {
      message = jsonDecode(frame);
    } on FormatException {
      return;
    }
    if (message is! Map) return;
    final type = message['type'];
    if (type == 'auth.ok') {
      _failures = 0;
      _changes.add(null);
    } else if (_syncEvents.contains(type)) {
      _changes.add(null);
    }
  }

  Future<void> _onClosed(WebSocketChannel channel) async {
    if (!identical(_channel, channel)) return;
    final code = channel.closeCode;
    await _close();
    if (!_isWanted) return;

    if (code == _sessionRevokedCode) {
      _isWanted = false;
      await _session.expire();
      return;
    }
    if (code == _tokenExpiredCode) {
      try {
        await _session.refresh();
      } on ApiException {}
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_isWanted) return;
    final seconds = min(60, 1 << min(_failures++, 6));
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(
      Duration(seconds: seconds, milliseconds: _random.nextInt(1000)),
      _connect,
    );
  }

  void _sendFrame(Map<String, Object?> frame) =>
      _channel?.sink.add(jsonEncode(frame));

  Future<void> _close() async {
    _pingTimer?.cancel();
    final channel = _channel;
    final subscription = _subscription;
    _channel = null;
    _subscription = null;
    await subscription?.cancel();
    if (channel != null) unawaited(channel.sink.close());
  }
}

final realtimeClientProvider = Provider<RealtimeClient>((ref) {
  final client = RealtimeClient(ref.watch(sessionManagerProvider));
  ref.onDispose(client.stop);
  return client;
});
