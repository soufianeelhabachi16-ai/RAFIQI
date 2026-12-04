import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../models/rafiqi_language.dart';
import '../services/voice_service.dart';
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
  VoicePreference _voicePreference = VoicePreference.male;
  double _speechRate = 0.46;
  bool _voiceInitialized = false;
  bool _voicePreferenceSupported = false;

  String get _avatarAsset => _voicePreference == VoicePreference.female
      ? 'assets/images/rafiqi_female.jpg'
      : 'assets/images/rafiqi_male.jpg';

  @override
  void initState() {
    super.initState();
    _initializeVoice();
  }

  Future<void> _initializeVoice() async {
    try {
      await _voice.initialize();
      await _voice.setLanguage(_language);
      _voicePreferenceSupported =
          await _voice.setVoicePreference(_language, _voicePreference);
      _voiceInitialized = true;
      if (mounted) setState(() {});
    } catch (_) {
      _voiceInitialized = false;
    }
  }

  Future<void> _selectAvatar(VoicePreference preference) async {
    setState(() => _voicePreference = preference);
    final supported =
        await _voice.setVoicePreference(_language, preference);
    if (mounted) setState(() => _voicePreferenceSupported = supported);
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
          _voicePreferenceSupported =
              await _voice.setVoicePreference(value, _voicePreference);
          if (mounted) setState(() {});
        },
        onVoiceChanged: (value) async {
          setState(() => _voicePreference = value);
          final supported = await _voice.setVoicePreference(_language, value);
          if (mounted) setState(() => _voicePreferenceSupported = supported);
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

  Widget _action(String title, String subtitle, IconData icon, Color color,
      VoidCallback onPressed) {
    return SizedBox(
      height: 92,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        onPressed: onPressed,
        child: Row(children: [
          Icon(icon, size: 34),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(subtitle,
                    style: const TextStyle(fontSize: 14),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _avatarPanel() {
    return ValueListenableBuilder<bool>(
      valueListenable: _voice.isSpeaking,
      builder: (context, speaking, _) {
        return ValueListenableBuilder<bool>(
          valueListenable: _voice.isListening,
          builder: (context, listening, _) {
            final active = speaking || listening;
            final status = speaking
                ? 'رفيقي يتحدث إليك الآن'
                : listening
                    ? 'رفيقي يستمع إليك الآن'
                    : _voiceInitialized
                        ? 'رفيقي جاهز لمساعدتك'
                        : 'جارٍ تجهيز الصوت…';
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF123B57), Color(0xFF087A68)],
                ),
                borderRadius: BorderRadius.circular(25),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF123B57).withValues(alpha: 0.16),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(children: [
                const Text(
                  'أنا رفيقي، مساعدك الصوتي والبصري',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 14),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: EdgeInsets.all(active ? 6 : 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: active
                          ? const Color(0xFF9CF5DD)
                          : Colors.white54,
                      width: active ? 3 : 1.5,
                    ),
                    boxShadow: active
                        ? [
                            BoxShadow(
                              color:
                                  const Color(0xFF8AF3D1).withValues(alpha: 0.4),
                              blurRadius: 22,
                              spreadRadius: 2,
                            )
                          ]
                        : const [],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(19),
                    child: Image.asset(
                      _avatarAsset,
                      width: 194,
                      height: 190,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        width: 194,
                        height: 190,
                        child: Icon(Icons.person,
                            size: 100, color: Colors.white),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Row(
                    key: ValueKey(status),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        speaking
                            ? Icons.graphic_eq
                            : listening
                                ? Icons.hearing
                                : Icons.auto_awesome,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Text(status,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<VoicePreference>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                        value: VoicePreference.male,
                        label: Text('رفيقي'),
                        icon: Icon(Icons.person)),
                    ButtonSegment(
                        value: VoicePreference.female,
                        label: Text('رفيقتي'),
                        icon: Icon(Icons.person_2)),
                  ],
                  selected: {_voicePreference},
                  onSelectionChanged: (value) => _selectAvatar(value.first),
                  style: ButtonStyle(
                    foregroundColor: WidgetStateProperty.all(Colors.white),
                    backgroundColor:
                        WidgetStateProperty.resolveWith((states) =>
                            states.contains(WidgetState.selected)
                                ? const Color(0xFF0C6E5F)
                                : Colors.white.withValues(alpha: 0.10)),
                    side: WidgetStateProperty.all(
                        const BorderSide(color: Colors.white54)),
                  ),
                ),
                const SizedBox(height: 8),
                Text('اللغة الحالية: ${_language.label}',
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 14)),
                if (_voiceInitialized && !_voicePreferenceSupported)
                  const Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Text(
                      'صورة الأفاتار تغيّرت، لكن محرك الهاتف قد لا يوفر صوتًا مطابقًا',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ),
              ]),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('رَفِيقي | RAFIQI',
            style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: 'الإعدادات واللغة والصوت',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings, size: 28),
          ),
        ],
      ),
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              _avatarPanel(),
              const SizedBox(height: 20),
              _action('افتح الكاميرا الخلفية',
                  'صف الأشياء والمشاهد الموجودة أمامك', Icons.camera_rear,
                  const Color(0xFF087A68),
                  () => _openCamera(CameraLensDirection.back)),
              const SizedBox(height: 14),
              _action('افتح الكاميرا الأمامية',
                  'اسأل عن مظهرك أو ما يظهر أمام الكاميرا',
                  Icons.camera_front, const Color(0xFF174A78),
                  () => _openCamera(CameraLensDirection.front)),
              const SizedBox(height: 22),
              const Text('كيف تستخدم رفيقي؟',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              const Text(
                'اختر الكاميرا، ثم اطرح سؤالك بالصوت أو الكتابة. يلتقط التطبيق صورة عند طلب التحليل ويصف ما يستطيع التعرف عليه. يمكنك تبديل الكاميرا في أي وقت.',
                style: TextStyle(fontSize: 16, height: 1.55)),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: _openSettings,
                icon: const Icon(Icons.language, size: 25),
                label: const Text('اختيار اللغة والصوت',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(62))),
              const SizedBox(height: 18),
              const Text(
                'تنبيه: الأفاتار في هذه النسخة صورة شخصية مع مؤشرات صوتية متحركة. مزامنة حركة الشفاه بدقة ومحادثة فيديو بشرية مباشرة تحتاجان ربط خدمة أفاتار حية وخادمًا آمنًا؛ لم يتم تفعيلهما بعد.',
                style:
                    TextStyle(fontSize: 13, color: Colors.black54, height: 1.5)),
            ],
          ),
        ),
      ),
    );
  }
}
