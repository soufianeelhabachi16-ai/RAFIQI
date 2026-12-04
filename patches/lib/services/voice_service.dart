import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/rafiqi_language.dart';

class VoiceService {
  VoiceService() {
    _speech = stt.SpeechToText();
    _tts.setStartHandler(() => isSpeaking.value = true);
    _tts.setCompletionHandler(() => isSpeaking.value = false);
    _tts.setCancelHandler(() => isSpeaking.value = false);
    _tts.setErrorHandler((_) => isSpeaking.value = false);
  }

  final FlutterTts _tts = FlutterTts();
  late final stt.SpeechToText _speech;
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isListening = ValueNotifier<bool>(false);
  bool _speechReady = false;
  double _speechRate = 0.46;

  Future<void> initialize() async {
    await _tts.setVolume(1.0);
    await _tts.setSpeechRate(_speechRate);
    await _tts.awaitSpeakCompletion(true);
    _speechReady = await _speech.initialize(
      onStatus: (status) => isListening.value = status == 'listening',
      onError: (_) => isListening.value = false,
    );
  }

  bool get speechReady => _speechReady;

  Future<void> setLanguage(RafiqiLanguage language) async {
    await _tts.setLanguage(language.ttsLocale);
  }

  Future<void> setRate(double rate) async {
    _speechRate = rate.clamp(0.30, 0.65);
    await _tts.setSpeechRate(_speechRate);
  }

  /// Uses a gendered voice only when the device TTS engine exposes matching
  /// metadata. Returns false rather than claiming unsupported selection.
  Future<bool> setVoicePreference(
    RafiqiLanguage language,
    VoicePreference preference,
  ) async {
    try {
      final voices = await _tts.getVoices;
      final localePrefix = language.ttsLocale.toLowerCase().split('-').first;
      final target = preference == VoicePreference.female ? 'female' : 'male';
      for (final raw in voices) {
        if (raw is! Map) continue;
        final voice = Map<String, dynamic>.from(raw);
        final locale = (voice['locale'] ?? '').toString().toLowerCase();
        final name = (voice['name'] ?? '').toString().toLowerCase();
        final gender = (voice['gender'] ?? '').toString().toLowerCase();
        if (locale.startsWith(localePrefix) &&
            (gender.contains(target) || name.contains(target))) {
          await _tts.setVoice({
            'name': voice['name'],
            'locale': voice['locale'],
          });
          return true;
        }
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  Future<void> speak(String text, RafiqiLanguage language) async {
    if (text.trim().isEmpty) return;
    await setLanguage(language);
    await _tts.stop();
    try {
      isSpeaking.value = true;
      await _tts.speak(text.trim());
    } finally {
      isSpeaking.value = false;
    }
  }

  Future<String?> listenOnce(RafiqiLanguage language) async {
    if (!_speechReady) {
      _speechReady = await _speech.initialize(
        onStatus: (status) => isListening.value = status == 'listening',
        onError: (_) => isListening.value = false,
      );
    }
    if (!_speechReady) return null;

    final result = Completer<String?>();
    try {
      isListening.value = true;
      await _speech.listen(
        localeId: language.speechLocale,
        listenFor: const Duration(seconds: 12),
        pauseFor: const Duration(seconds: 2),
        onResult: (speechResult) {
          if (speechResult.finalResult && !result.isCompleted) {
            final words = speechResult.recognizedWords.trim();
            result.complete(words.isEmpty ? null : words);
          }
        },
      );
      return await result.future.timeout(
        const Duration(seconds: 13),
        onTimeout: () => null,
      );
    } finally {
      await _speech.stop();
      isListening.value = false;
    }
  }

  Future<void> stop() async {
    await _speech.stop();
    await _tts.stop();
    isListening.value = false;
    isSpeaking.value = false;
  }

  Future<void> dispose() async {
    await stop();
    isSpeaking.dispose();
    isListening.dispose();
  }
}
