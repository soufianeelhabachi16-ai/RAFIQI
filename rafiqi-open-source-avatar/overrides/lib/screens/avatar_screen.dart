import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/rafiqi_language.dart';
import '../services/vision_service.dart';

class AvatarScreen extends StatefulWidget {
  const AvatarScreen({required this.language, super.key});
  final RafiqiLanguage language;

  @override
  State<AvatarScreen> createState() => _AvatarScreenState();
}

class _AvatarScreenState extends State<AvatarScreen> {
  static const _storage = FlutterSecureStorage();
  static const _storageKey = 'rafiqi_mynah_channel_url';

  final _url = TextEditingController();
  final _vision = VisionService();

  WebViewController? _web;
  CameraController? _camera;
  String? _endpoint;
  String? _slug;
  String? _token;
  String _status = 'اربط رفيقي بخادم الأفاتار مفتوح المصدر للبدء.';
  bool _configure = true;
  bool _connecting = false;
  bool _connected = false;
  bool _front = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final saved = await _storage.read(key: _storageKey);
    if (saved == null || saved.isEmpty) return;
    _url.text = saved;
    try {
      _parse(saved);
      if (mounted) setState(() => _configure = false);
    } catch (_) {
      if (mounted) setState(() => _configure = true);
    }
  }

  void _parse(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('الرابط يجب أن يبدأ بـ https://');
    }
    final parts = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    if (parts.length != 2 || parts.first != 'channel' || uri.userInfo.isNotEmpty) {
      throw const FormatException('الصق رابط القناة الكامل: https://host/channel/slug');
    }
    _endpoint = Uri(
      scheme: 'https',
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
    ).toString();
    _slug = parts[1];
    _token = uri.queryParameters['k'] ?? uri.queryParameters['token'] ?? '';
  }

  Future<void> _save() async {
    try {
      _parse(_url.text);
      await _storage.write(key: _storageKey, value: _url.text.trim());
      if (mounted) {
        setState(() {
          _configure = false;
          _status = 'تم حفظ رابط قناة رفيقي بأمان. اضغط اتصال.';
        });
      }
    } on FormatException catch (e) {
      _message(e.message);
    } catch (_) {
      _message('تعذر حفظ رابط القناة.');
    }
  }

  Future<void> _connect() async {
    if (_connecting || _endpoint == null || _slug == null) return;
    setState(() {
      _connecting = true;
      _status = 'جارٍ تحميل محرك الأفاتار المفتوح المصدر...';
    });
    try {
      final html = await rootBundle.loadString('assets/avatar/rafiqi_mynah_embed.html');
      final endpoint = _endpoint!;
      final controller = WebViewController(
        onPermissionRequest: (request) async {
          final mic = request.types.contains(WebViewPermissionResourceType.microphone);
          final other = request.types.any(
            (type) => type != WebViewPermissionResourceType.microphone,
          );
          if (!mic || other) {
            await request.deny();
            return;
          }
          final p = await Permission.microphone.request();
          if (p.isGranted) {
            await request.grant();
          } else {
            await request.deny();
            _message('اسمح للميكروفون حتى يسمعك رفيقي.');
          }
        },
      );
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setBackgroundColor(const Color(0xFF0B2536));
      await controller.addJavaScriptChannel(
        'RafiqiBridge',
        onMessageReceived: (message) {
          try {
            final data = jsonDecode(message.message) as Map;
            final type = data['type']?.toString() ?? '';
            final detail = data['message']?.toString() ?? '';
            if (!mounted) return;
            if (type == 'connected') {
              setState(() {
                _connected = true;
                _status = 'رفيقي متصل ويستمع إليك. تحدث معه الآن.';
              });
              unawaited(_startCamera());
            } else if (type == 'disconnected') {
              setState(() {
                _connected = false;
                _status = 'انتهت جلسة رفيقي.';
              });
              unawaited(_disposeCamera());
            } else if (type == 'error') {
              setState(() => _status = 'مشكلة في الاتصال: $detail');
            } else if (type == 'subtitle' && detail.isNotEmpty) {
              setState(() => _status = 'رفيقي: $detail');
            } else if (type == 'user' && detail.isNotEmpty) {
              setState(() => _status = 'سمع رفيقي: $detail');
            }
          } catch (_) {}
        },
      );

      var injected = false;
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (url) async {
            if (injected || !mounted) return;
            injected = true;
            final cfg = jsonEncode({
              'endpoint': endpoint,
              'slug': _slug,
              'token': _token ?? '',
              'language': widget.language.name,
            });
            await controller.runJavaScript('window.initRafiqi($cfg);');
          },
          onNavigationRequest: (request) {
            final target = Uri.tryParse(request.url);
            return target != null && target.host == Uri.parse(endpoint).host
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onWebResourceError: (error) {
            if (mounted && error.isForMainFrame == true) {
              _message('تعذر تحميل الأفاتار: ' + error.description);
            }
          },
        ),
      );
      if (!mounted) return;
      setState(() {
        _web = controller;
        _status = 'اضغط «ابدأ المحادثة» داخل نافذة رفيقي للسماح بالميكروفون.';
      });
      await controller.loadHtmlString(html, baseUrl: endpoint);
    } catch (e) {
      _message('تعذر الاتصال بخادم رفيقي: $e');
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _startCamera() async {
    if (!_connected || !mounted) return;
    try {
      final permission = await Permission.camera.request();
      if (!permission.isGranted) return;
      final cameras = await availableCameras();
      if (cameras.isEmpty) return;
      final wanted = _front ? CameraLensDirection.front : CameraLensDirection.back;
      final selected = cameras.firstWhere(
        (c) => c.lensDirection == wanted,
        orElse: () => cameras.first,
      );
      await _disposeCamera();
      final c = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      _camera = c;
      await c.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      _message('تعذر تشغيل الكاميرا. يمكنك متابعة المحادثة الصوتية.');
    }
  }

  Future<void> _switchCamera() async {
    _front = !_front;
    await _startCamera();
  }

  Future<void> _describe() async {
    final camera = _camera;
    if (!_connected || _busy || camera == null || !camera.value.isInitialized) {
      _message('الكاميرا غير جاهزة بعد.');
      return;
    }
    setState(() {
      _busy = true;
      _status = 'يلتقط رفيقي صورة واحدة لتحليلها. لا يوجد بث مستمر للكاميرا.';
    });
    XFile? shot;
    try {
      shot = await camera.takePicture();
      final answer = await _vision.ask(
        image: File(shot.path),
        question: 'صف الأشياء والنصوص الواضحة فقط. لا تخمّن.',
        language: widget.language,
        isFrontCamera: _front,
      );
      if (!mounted) return;
      setState(() => _status = 'تم تحليل الصورة. رفيقي يشرح النتيجة بصوته.');
      final lensName = _front ? 'الأمامية' : 'الخلفية';
      final prompt = 'هذه لقطة اختار المستخدم إرسالها من الكاميرا $lensName. '
          'نتيجة التحليل: $answer. اشرح ما تدعمه النتيجة فقط، واذكر عدم اليقين، ولا تخترع تفاصيل.';
      await _web?.runJavaScript(
        'window.RafiqiAvatar && window.RafiqiAvatar.ask(' +
            jsonEncode(prompt) +
            ');',
      );
    } catch (_) {
      _message('تعذر تحليل الصورة. حسّن الإضاءة وحاول مجدداً.');
    } finally {
      if (shot != null) {
        try {
          await File(shot.path).delete();
        } catch (_) {}
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _end() async {
    try {
      await _web?.runJavaScript('window.RafiqiAvatar && window.RafiqiAvatar.disconnect();');
    } catch (_) {}
    await _disposeCamera();
    if (mounted) {
      setState(() {
        _web = null;
        _connected = false;
        _status = 'انتهى الاتصال. يمكنك إعادة المحاولة.';
      });
    }
  }

  Future<void> _disposeCamera() async {
    final old = _camera;
    _camera = null;
    await old?.dispose();
    if (mounted) setState(() {});
  }

  void _message(String text) {
    if (!mounted) return;
    setState(() => _status = text);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void dispose() {
    _url.dispose();
    unawaited(_disposeCamera());
    unawaited(_vision.close());
    unawaited(
      _web?.runJavaScript('window.RafiqiAvatar && window.RafiqiAvatar.disconnect();') ??
          Future<void>.value(),
    );
    super.dispose();
  }

  Widget _setup() => Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            const Icon(Icons.face_retouching_natural, size: 62, color: Color(0xFF087A68)),
            const SizedBox(height: 14),
            const Text(
              'ربط الأفاتار المفتوح المصدر',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            const Text(
              'الصق رابط القناة الذي أنشأته في خادم Mynah. يجب أن يبدأ بـ HTTPS ويتضمن /channel/اسم-القناة. إذا كانت القناة خاصة، اترك رمز الوصول في نهاية الرابط (?k=...).',
              style: TextStyle(fontSize: 16, height: 1.6),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _url,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'رابط قناة رفيقي',
                hintText: 'https://example.com/channel/rafiqi',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('حفظ رابط القناة'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: const Color(0xFF087A68),
                foregroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'يُحفظ الرابط ورمز القناة في التخزين الآمن للهاتف. لا تضع مفتاحاً سرياً للخادم هنا.',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('رفيقي البشري | RAFIQI'),
          actions: [
            IconButton(
              tooltip: 'تغيير رابط قناة الأفاتار',
              onPressed: () async {
                await _end();
                if (mounted) setState(() => _configure = true);
              },
              icon: const Icon(Icons.settings),
            ),
          ],
        ),
        body: SafeArea(
          child: _configure
              ? _setup()
              : Directionality(
                  textDirection: TextDirection.rtl,
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        color: const Color(0xFFE5F1EE),
                        padding: const EdgeInsets.all(10),
                        child: Text(_status, style: const TextStyle(fontSize: 14)),
                      ),
                      Expanded(
                        child: _web == null
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.face_6, size: 76, color: Color(0xFF087A68)),
                                      const SizedBox(height: 12),
                                      const Text(
                                        'أفاتار رفيقي جاهز للاتصال',
                                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                                      ),
                                      const SizedBox(height: 14),
                                      ElevatedButton.icon(
                                        onPressed: _connecting ? null : _connect,
                                        icon: _connecting
                                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                            : const Icon(Icons.video_call),
                                        label: const Text('اتصال برفيقي'),
                                        style: ElevatedButton.styleFrom(
                                          minimumSize: const Size.fromHeight(54),
                                          backgroundColor: const Color(0xFF087A68),
                                          foregroundColor: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : WebViewWidget(controller: _web!),
                      ),
                      if (_web != null) ...[
                        if (_camera?.value.isInitialized == true)
                          SizedBox(
                            height: 145,
                            width: double.infinity,
                            child: CameraPreview(_camera!),
                          )
                        else
                          Container(
                            height: 54,
                            alignment: Alignment.center,
                            color: const Color(0xFFF1F4F3),
                            child: const Text('معاينة الكاميرا تظهر بعد اتصال رفيقي'),
                          ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: _connected ? _switchCamera : null,
                                      icon: const Icon(Icons.cameraswitch),
                                      label: Text(_front ? 'الكاميرا الخلفية' : 'الكاميرا الأمامية'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: _connected && !_busy ? _describe : null,
                                      icon: _busy
                                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                          : const Icon(Icons.camera_alt),
                                      label: const Text('صف ما أراه'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF087A68),
                                        foregroundColor: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ElevatedButton.icon(
                                onPressed: _end,
                                icon: const Icon(Icons.call_end),
                                label: const Text('إنهاء الاتصال'),
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(46),
                                  backgroundColor: Colors.red,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      );
}
