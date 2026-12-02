import 'dart:convert';

import 'package:http/http.dart' as http;

class LiveAvatarSessionInfo {
  const LiveAvatarSessionInfo({
    required this.sessionId,
    required this.liveKitUrl,
    required this.liveKitClientToken,
    this.maxSessionDuration,
  });

  final String sessionId;
  final String liveKitUrl;
  final String liveKitClientToken;
  final int? maxSessionDuration;

  factory LiveAvatarSessionInfo.fromJson(Map<String, dynamic> json) {
    final sessionId = json['sessionId'];
    final liveKitUrl = json['liveKitUrl'];
    final liveKitClientToken = json['liveKitClientToken'];
    if (sessionId is! String ||
        liveKitUrl is! String ||
        liveKitClientToken is! String ||
        sessionId.isEmpty ||
        liveKitUrl.isEmpty ||
        liveKitClientToken.isEmpty) {
      throw const FormatException('بيانات جلسة الأفاتار غير مكتملة.');
    }
    return LiveAvatarSessionInfo(
      sessionId: sessionId,
      liveKitUrl: liveKitUrl,
      liveKitClientToken: liveKitClientToken,
      maxSessionDuration: json['maxSessionDuration'] is int
          ? json['maxSessionDuration'] as int
          : null,
    );
  }
}

class LiveAvatarService {
  LiveAvatarService({http.Client? client})
      : _client = client ?? http.Client();

  static const String _backendBaseUrl = String.fromEnvironment(
    'RAFIQI_API_BASE_URL',
    defaultValue: '',
  );

  final http.Client _client;

  String get _baseUrl =>
      _backendBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');

  Future<LiveAvatarSessionInfo> startSession({
    required String accessCode,
  }) async {
    if (_baseUrl.isEmpty) {
      throw StateError(
        'خادم رفيقي غير مربوط بعد. يجب نشر الخادم وضبط RAFIQI_API_BASE_URL.',
      );
    }
    if (accessCode.trim().length < 8) {
      throw ArgumentError('أدخل رمز الوصول الذي أُعدّ على خادم رفيقي.');
    }

    final response = await _client
        .post(
          Uri.parse('$_baseUrl/api/avatar/session/start'),
          headers: {
            'Content-Type': 'application/json',
            'X-RAFIQI-ACCESS-CODE': accessCode.trim(),
          },
          body: jsonEncode({'language': 'auto'}),
        )
        .timeout(const Duration(seconds: 50));

    final payload = _decodeResponse(response);
    if (response.statusCode != 200) {
      throw StateError(
        payload['error']?.toString() ??
            'تعذر بدء جلسة الأفاتار (' + response.statusCode.toString() + ').',
      );
    }
    return LiveAvatarSessionInfo.fromJson(payload);
  }

  Future<void> stopSession({
    required String sessionId,
    required String accessCode,
  }) async {
    if (_baseUrl.isEmpty || sessionId.isEmpty) return;

    final response = await _client
        .post(
          Uri.parse('$_baseUrl/api/avatar/session/stop'),
          headers: {
            'Content-Type': 'application/json',
            'X-RAFIQI-ACCESS-CODE': accessCode.trim(),
          },
          body: jsonEncode({'sessionId': sessionId}),
        )
        .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      final payload = _decodeResponse(response);
      throw StateError(
        payload['error']?.toString() ??
            'تعذر إنهاء جلسة الأفاتار (' + response.statusCode.toString() + ').',
      );
    }
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // The caller receives a safe, localized fallback below.
    }
    return <String, dynamic>{};
  }

  void close() => _client.close();
}
