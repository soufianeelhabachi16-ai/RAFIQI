import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../models/rafiqi_language.dart';
import '../services/voice_service.dart';
import 'avatar_screen.dart';
import 'camera_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final VoiceService _voice = VoiceService();
  RafiqiLanguage _language = RafiqiLanguage.moroccanDarija;
  VoicePreference _voicePreference = VoicePreference.female;
  double _speechRate = 0.46;
  bool _voiceInitialized = false;

  @override
  void initState() {
    super.initState();
    _initializeVoice();
  }

  Future<void> _initializeVoice() async {
    try {
      await _voice.initialize();
      await _voice.setLanguage(_language);
      await _voice.setVoicePreference(_language, _voicePreference);
      _voiceInitialized = true;
      if (mounted) setState(() {});
    } catch (_) {
      _voiceInitialized = false;
    }
  }

  Future<void> _openAvatar() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AvatarScreen(language: _language),
    ));
  }

  Future<void> _openCamera(CameraLensDirection direction) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CameraScreen(
        initialCamera: direction,
        language: _language,
        voiceService: _voice,
      ),
    ));
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SettingsScreen(
        language: _language,
        voicePreference: _voicePreference,
        speechRate: _speechRate,
        onLanguageChanged: (value) async {
          setState(() => _language = value);
          await _voice.setLanguage(value);
          await _voice.setVoicePreference(value, _voicePreference);
        },
        onVoiceChanged: (value) async {
          setState(() => _voicePreference = value);
          final supported = await _voice.setVoicePreference(_language, value);
          if (mounted && !supported) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('لم يعثر الهاتف على صوت يحدد نوعه بوضوح. سيُستخدم الصوت الافتراضي.')),
            );
          }
        },
        onSpeechRateChanged: (value) async {
          setState(() => _speechRate = value);
          await _voice.setRate(value);
        },
      ),
    ));
    await _voice.setLanguage(_language);
  }

  @override
  void dispose() {
    _voice.dispose();
    super.dispose();
  }

  Widget _largeAction({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onPressed,
    required Color color,
  }) {
    return SizedBox(
      height: 94,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        onPressed: onPressed,
        child: Row(
          children: [
            Icon(icon, size: 36),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(subtitle, style: const TextStyle(fontSize: 14), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('رَفِيقي | RAFIQI', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(tooltip: 'الإعدادات واللغة والصوت', onPressed: _openSettings, icon: const Icon(Icons.settings, size: 28)),
        ],
      ),
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Semantics(
                header: true,
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF153F59), Color(0xFF087A68)]),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.record_voice_over, color: Colors.white, size: 42),
                      const SizedBox(height: 12),
                      const Text('أنا رفيقي، مساعدك الصوتي والبصري', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      Text('اللغة الحالية: ${_language.label}', style: const TextStyle(color: Colors.white, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text(_voiceInitialized ? 'الصوت الأساسي جاهز' : 'يمكنك المتابعة حتى إذا لم يتوفر الصوت بعد', style: const TextStyle(color: Colors.white70, fontSize: 14)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _largeAction(
                title: 'تحدث مع رفيقي البشري',
                subtitle: 'أفاتار حيّ بالصوت والصورة والكاميرتين',
                icon: Icons.face_retouching_natural,
                color: const Color(0xFF154F64),
                onPressed: _openAvatar,
              ),
              const SizedBox(height: 14),
              _largeAction(
                title: 'افتح الكاميرا الخلفية',
                subtitle: 'حلّل الأشياء والمشاهد أمامك',
                icon: Icons.camera_rear,
                color: const Color(0xFF087A68),
                onPressed: () => _openCamera(CameraLensDirection.back),
              ),
              const SizedBox(height: 14),
              _largeAction(
                title: 'افتح الكاميرا الأمامية',
                subtitle: 'اسأل عن الملابس والمظهر',
                icon: Icons.camera_front,
                color: const Color(0xFF174A78),
                onPressed: () => _openCamera(CameraLensDirection.front),
              ),
              const SizedBox(height: 22),
              const Text('كيف تستخدم رفيقي؟', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              const Text(
                'ابدأ جلسة الأفاتار لتتحدث معه بصوتك. عند رغبتك في معرفة ما يظهر بالكاميرا، التقط لقطة وأرسلها للتحليل؛ ثم يناقشك رفيقي في النتيجة.',
                style: TextStyle(fontSize: 16, height: 1.55),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: _openSettings,
                icon: const Icon(Icons.language, size: 25),
                label: const Text('اختيار اللغة والصوت الأساسي', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(62)),
              ),
              const SizedBox(height: 18),
              const Text(
                'تحتاج المحادثة البشرية الحية إلى رابط قناة على خادم Mynah مفتوح المصدر. احفظ الرابط من إعدادات الأفاتار، ولا تضع مفاتيح الخادم داخل التطبيق.',
                style: TextStyle(fontSize: 13, color: Colors.black54, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
