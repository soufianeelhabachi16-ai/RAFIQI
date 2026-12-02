import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/rafiqi_language.dart';
import '../services/live_avatar_service.dart';
import '../services/vision_service.dart';

class AvatarScreen extends StatefulWidget {
  const AvatarScreen({
    required this.language,
    super.key,
  });

  final RafiqiLanguage language;

  @override
  State<AvatarScreen> createState() => _AvatarScreenState();
}

class _AvatarScreenState extends State<AvatarScreen>
    with WidgetsBindingObserver {
  final LiveAvatarService _avatarService = LiveAvatarService();
  final VisionService _visionService = VisionService();
  final Room _room = Room();
  final TextEditingController _accessCode = TextEditingController();
  final TextEditingController _message = TextEditingController();

  late final EventsListener<RoomEvent> _roomListener =
      _room.createListener();

  CameraController? _camera;
  List<CameraDescription> _cameras = [];
  CameraLensDirection _lens = CameraLensDirection.back;
  VideoTrack? _avatarVideoTrack;

  String? _sessionId;
  String _status = 'أدخل رمز الوصول ثم ابدأ المحادثة مع رفيقي.';
  String _visualAnswer = '';
  bool _starting = false;
  bool _connected = false;
  bool _busyVision = false;
  bool _cameraStarting = false;
  bool _microphoneEnabled = false;
  bool _ending = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _roomListener
      ..on<TrackSubscribedEvent>((event) {
        if (event.track is VideoTrack && mounted) {
          setState(() => _avatarVideoTrack = event.track as VideoTrack);
        }
      })
      ..on<TrackUnsubscribedEvent>((event) {
        if (identical(event.track, _avatarVideoTrack) && mounted) {
          setState(() => _avatarVideoTrack = null);
        }
      })
      ..on<RoomDisconnectedEvent>((_) {
        if (mounted && !_ending) {
          setState(() {
            _connected = false;
            _microphoneEnabled = false;
            _status = 'انقطع الاتصال. يمكنك إنهاء الجلسة ثم المحاولة مجدداً.';
          });
        }
      });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed && _connected) {
      _initializeCamera();
    }
  }

  Future<void> _startSession() async {
    if (_starting || _connected) return;
    setState(() {
      _starting = true;
      _status = 'جارٍ التحقق من الأذونات وبدء الأفاتار...';
    });

    String? newSessionId;
    try {
      final microphonePermission = await Permission.microphone.request();
      if (!microphonePermission.isGranted) {
        throw StateError('يحتاج رفيقي إلى إذن الميكروفون للمحادثة الصوتية.');
      }

      final session = await _avatarService.startSession(
        accessCode: _accessCode.text,
      );
      newSessionId = session.sessionId;
      _sessionId = newSessionId;

      await _room.connect(
        session.liveKitUrl,
        session.liveKitClientToken,
        roomOptions: RoomOptions(adaptiveStream: true, dynacast: true),
      );
      await _room.localParticipant?.setMicrophoneEnabled(true);

      if (!mounted) return;
      setState(() {
        _connected = true;
        _microphoneEnabled = true;
        _status = 'رفيقي متصل. تحدث معه الآن بصوتك.';
      });
      await _initializeCamera();
    } catch (error) {
      if (newSessionId != null) {
        try {
          await _avatarService.stopSession(
            sessionId: newSessionId,
            accessCode: _accessCode.text,
          );
        } catch (_) {
          // Preserve the original connection error.
        }
        _sessionId = null;
      }
      if (mounted) {
        setState(() {
          _connected = false;
          _microphoneEnabled = false;
          _status = error.toString().replaceFirst('Bad state: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _initializeCamera() async {
    if (!mounted || !_connected || _cameraStarting) return;
    _cameraStarting = true;
    try {
      final permission = await Permission.camera.request();
      if (!permission.isGranted) {
        if (mounted) {
          setState(() => _status =
              'المحادثة الصوتية تعمل، لكن إذن الكاميرا غير متاح.');
        }
        return;
      }

      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) setState(() => _status = 'لم يتم العثور على كاميرا.');
        return;
      }

      final selected = _cameras.firstWhere(
        (item) => item.lensDirection == _lens,
        orElse: () => _cameras.first,
      );

      final previous = _camera;
      _camera = null;
      await previous?.dispose();

      final controller = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      _camera = controller;
      await controller.initialize();

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _status = 'الكاميرا ${_lensLabel} جاهزة. رفيقي يستمع إليك.');
    } catch (_) {
      if (mounted) {
        setState(() => _status = 'تعذر تشغيل الكاميرا. ما زالت المحادثة الصوتية متاحة.');
      }
    } finally {
      _cameraStarting = false;
    }
  }

  String get _lensLabel =>
      _lens == CameraLensDirection.front ? 'الأمامية' : 'الخلفية';

  Future<void> _switchCamera() async {
    if (!_connected || _busyVision || _cameraStarting) return;
    setState(() {
      _lens = _lens == CameraLensDirection.back
          ? CameraLensDirection.front
          : CameraLensDirection.back;
      _status = 'جارٍ تبديل الكاميرا...';
    });
    await _initializeCamera();
  }

  Future<void> _sendText(String rawText) async {
    final text = rawText.trim();
    if (!_connected || text.isEmpty) return;

    try {
      await _room.localParticipant?.sendText(
        text,
        options: SendTextOptions(topic: 'lk.chat'),
      );
      if (mounted) {
        _message.clear();
        setState(() => _status = 'أُرسل سؤالك إلى رفيقي. يمكنك متابعة الحديث.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _status = 'لم يصل السؤال النصي. تحقق من الاتصال.');
      }
    }
  }

  Future<void> _askAboutCamera() async {
    if (!_connected || _busyVision) return;
    final controller = _camera;
    if (controller == null || !controller.value.isInitialized) {
      setState(() => _status = 'الكاميرا غير جاهزة. تحقق من إذن الكاميرا.');
      return;
    }

    setState(() {
      _busyVision = true;
      _status = 'يلتقط رفيقي صورة واحدة لتحليل ما يظهر أمامك...';
      _visualAnswer = '';
    });

    try {
      final picture = await controller.takePicture();
      final question = _message.text.trim().isEmpty
          ? 'صف ما يظهر في الصورة بدقة، واذكر فقط الأشياء التي تستطيع تمييزها.'
          : _message.text.trim();

      final answer = await _visionService.ask(
        image: File(picture.path),
        question: question,
        language: widget.language,
        isFrontCamera: _lens == CameraLensDirection.front,
      );

      if (!mounted) return;
      setState(() {
        _visualAnswer = answer;
        _status = 'اكتمل تحليل الصورة. أرسل الوصف إلى رفيقي ليتحدث معك عنه.';
      });

      final instruction =
          'هذه نتيجة تحليل لقطة اختار المستخدم إرسالها من الكاميرا $_lensLabel:\n'
          '$answer\n'
          'استعمل هذه المعلومات فقط للإجابة عن سؤال المستخدم، ولا تخترع تفاصيل غير موجودة. '
          'أجب باللغة التي يتحدث بها المستخدم، بصوتك وبأسلوب طبيعي ومختصر.';

      await _sendText(instruction);
    } catch (_) {
      if (mounted) {
        setState(() => _status =
            'تعذر تحليل الصورة. حسّن الإضاءة وجرّب توجيه الكاميرا مرة أخرى.');
      }
    } finally {
      if (mounted) setState(() => _busyVision = false);
    }
  }

  Future<void> _toggleMicrophone() async {
    if (!_connected) return;
    try {
      final next = !_microphoneEnabled;
      await _room.localParticipant?.setMicrophoneEnabled(next);
      if (mounted) {
        setState(() {
          _microphoneEnabled = next;
          _status = next ? 'الميكروفون مفتوح. رفيقي يستمع.' : 'تم كتم الميكروفون.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _status = 'تعذر تغيير حالة الميكروفون.');
    }
  }

  Future<void> _endSession() async {
    if (_ending) return;
    _ending = true;
    final id = _sessionId;
    _sessionId = null;

    try {
      await _room.localParticipant?.setMicrophoneEnabled(false);
      await _room.disconnect();
      if (id != null) {
        await _avatarService.stopSession(
          sessionId: id,
          accessCode: _accessCode.text,
        );
      }
    } catch (_) {
      // The room is disconnected locally even if the provider stop call fails.
    }

    if (mounted) {
      setState(() {
        _connected = false;
        _microphoneEnabled = false;
        _avatarVideoTrack = null;
        _status = 'انتهت جلسة رفيقي.';
      });
    }
    _ending = false;
  }

  Future<void> _disposeCamera() async {
    final old = _camera;
    _camera = null;
    await old?.dispose();
  }

  Future<void> _shutdown() async {
    if (_closed) return;
    _closed = true;
    final id = _sessionId;
    _sessionId = null;
    try {
      await _room.localParticipant?.setMicrophoneEnabled(false);
      await _room.disconnect();
      if (id != null) {
        await _avatarService.stopSession(
          sessionId: id,
          accessCode: _accessCode.text,
        );
      }
    } catch (_) {
      // Best-effort cleanup when the page is dismissed.
    }
    await _room.dispose();
    await _disposeCamera();
    await _visionService.close();
    _avatarService.close();
    await _roomListener.dispose();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accessCode.dispose();
    _message.dispose();
    unawaited(_shutdown());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      appBar: AppBar(
        title: const Text('رفيقي — الأفاتار الحي'),
        actions: [
          if (_connected)
            IconButton(
              tooltip: 'تبديل الكاميرا الأمامية والخلفية',
              onPressed: _switchCamera,
              icon: const Icon(Icons.cameraswitch),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              height: 300,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFF10232D),
                borderRadius: BorderRadius.circular(20),
              ),
              child: _avatarVideoTrack != null
                  ? VideoTrackRenderer(_avatarVideoTrack!)
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.face_retouching_natural,
                              color: Colors.white70, size: 64),
                          const SizedBox(height: 12),
                          Text(
                            _connected
                                ? 'جارٍ انتظار صورة الأفاتار...'
                                : 'ستظهر هنا الشخصية البشرية عندما تتصل الجلسة',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 16),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                _status,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            if (!_connected) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _accessCode,
                obscureText: true,
                keyboardType: TextInputType.visiblePassword,
                decoration: const InputDecoration(
                  labelText: 'رمز الوصول الخاص برفيقي',
                  hintText: 'أدخِل الرمز الذي أُعدّ على الخادم',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 58,
                child: ElevatedButton.icon(
                  onPressed: _starting ? null : _startSession,
                  icon: const Icon(Icons.video_call, size: 27),
                  label: Text(
                    _starting ? 'جارٍ الاتصال...' : 'ابدأ المحادثة مع رفيقي',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
            if (_connected) ...[
              const SizedBox(height: 12),
              Container(
                height: 210,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: camera != null && camera.value.isInitialized
                    ? CameraPreview(camera)
                    : const Center(
                        child: Text(
                          'معاينة الكاميرا غير متاحة',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              Text(
                'معاينة محلية بالكاميرا $_lensLabel. لا تُرسل صورة إلى خدمة الرؤية إلا عند ضغطك على زر التحليل.',
                style: const TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _message,
                onSubmitted: _sendText,
                textInputAction: TextInputAction.send,
                decoration: const InputDecoration(
                  labelText: 'اكتب سؤالاً أو حدّد ما تريد وصفه',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 58,
                child: ElevatedButton.icon(
                  onPressed: _busyVision ? null : _askAboutCamera,
                  icon: const Icon(Icons.visibility, size: 26),
                  label: Text(
                    _busyVision ? 'جارٍ تحليل الصورة...' : 'حلّل ما أراه بالكاميرا',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _sendText(_message.text),
                icon: const Icon(Icons.send),
                label: const Text('أرسل السؤال إلى الأفاتار'),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54)),
              ),
              if (_visualAnswer.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _visualAnswer,
                    style: const TextStyle(fontSize: 15, height: 1.5),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _toggleMicrophone,
                      icon: Icon(_microphoneEnabled ? Icons.mic_off : Icons.mic),
                      label: Text(_microphoneEnabled ? 'كتم الميكروفون' : 'فتح الميكروفون'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          foregroundColor: Colors.white),
                      onPressed: _endSession,
                      icon: const Icon(Icons.call_end),
                      label: const Text('إنهاء الجلسة'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'تنبيه: المحادثة الحية وتحليل الصور يحتاجان اتصالاً بالإنترنت وخدمات مفعّلة. تحليل الكاميرا يتم كلقطة يختار المستخدم إرسالها، وليس كبث فيديو مستمر. لا تعتمد على الوصف وحده لاتخاذ قرارات طبية أو لتجنب الأخطار.',
              style: TextStyle(fontSize: 13, height: 1.45, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
