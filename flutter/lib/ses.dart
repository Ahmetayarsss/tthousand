/*
 * Tek kelimenin sesi: önce uygulamaya gömülü insan sesi (assets/audio, çevrimdışı), kaydı yoksa ya da çalınamazsa
 * cihazın konuşma sentezi (en-US). Aynı anda tek ses: yenisi başlayınca öncekisi durur.
 * hiz: konuşma sentezinin hızı (1 = normal) — Liste 0,8, Kartlar 0,85, Sözlük 0,9.
 */
import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Ses dosyasının adı (scripts/validate.py → slug_of ile aynı kural): parantez atılır, virgülden önceki ilk biçim,
/// harf/rakam dışı "-".
String slugOf(String w) {
  final b = w.replaceAll(RegExp(r'\(.*?\)'), '').split(',')[0];
  return b.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
}

final Set<String> _sesler = {};

/// Paketteki ses kayıtlarının listesi (açılışta bir kez).
Future<void> sesleriYukle() async {
  try {
    final m = await AssetManifest.loadFromAssetBundle(rootBundle);
    for (final a in m.listAssets()) {
      if (a.startsWith('assets/audio/') && a.endsWith('.mp3')) _sesler.add(a.substring(13, a.length - 4));
    }
  } catch (_) {}
}

bool kayitVar(String w) => _sesler.contains(slugOf(w));
String? kayitYolu(String w) { final s = slugOf(w); return _sesler.contains(s) ? 'audio/$s.mp3' : null; }

final AudioPlayer _calar = AudioPlayer(playerId: 'kelime');
final FlutterTts tts = FlutterTts();
int _nesil = 0;
Timer? _bekci;
StreamSubscription? _bitti;

/// Platforma göre sentez hızı (1 = normal): Android eklentisi 2 ile çarpar, Windows 0,5 ekler.
double ttsHizi(double hiz) => Platform.isAndroid ? hiz / 2 : (Platform.isWindows ? hiz - 0.5 : hiz);

void durdur() {
  _nesil++;
  _bekci?.cancel();
  _bitti?.cancel();
  _bitti = null;
  try { _calar.stop(); } catch (_) {}
  try { tts.stop(); } catch (_) {}
}

/// Metni konuştur; bitince (ya da hata/durdurma) tamam bir kez çağrılır.
Future<void> konus(String metin, String dil, double hiz, void Function() tamam) async {
  var bir = false;
  void son() { if (!bir) { bir = true; tamam(); } }
  try {
    tts.setCompletionHandler(son);
    tts.setCancelHandler(son);
    tts.setErrorHandler((_) => son());
    await tts.setLanguage(dil);
    await tts.setSpeechRate(ttsHizi(hiz));
    await tts.speak(metin);
  } catch (_) {
    son();
  }
}

/// bitti: ses bitince (ya da hiç çalınamazsa) bir kez çağrılır.
void kelimeyiOku(String w, {void Function()? bitti, double hiz = 0.85}) {
  durdur();
  final benim = _nesil;
  var bir = false;
  void son() { if (!bir) { bir = true; if (bitti != null) bitti(); } }
  void sentez() { if (benim == _nesil) konus(w, 'en-US', hiz, son); }
  final yol = kayitYolu(w);
  if (yol == null) { sentez(); return; }
  // Kayıt çalınamazsa cihaz sesine geç; hiç haber gelmezse 10 sn sonra bitmiş say.
  _bekci = Timer(const Duration(seconds: 10), () { if (benim == _nesil) { durdur(); son(); } });
  _bitti = _calar.onPlayerComplete.listen((_) {
    if (benim != _nesil) return;
    _bekci?.cancel();
    son();
  });
  _calar.play(AssetSource(yol)).catchError((_) {
    if (benim != _nesil) return;
    _bekci?.cancel();
    sentez();
  });
}
