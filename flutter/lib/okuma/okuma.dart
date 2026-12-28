/*
 * "Listeyi oku": Android'de okuma servisi (android/…/OkumaServisi.java — bildirim, kilit ekranı, kulaklık, ekran
 * kapalıyken de). Başka yerde (Windows) uygulama açıkken Dart ile okunur; bildirim ve kilit ekranı yok.
 * oku(anahtarlar, baslangic, gap, loop, readTr), durdur(), durum(), bekleme(ms), secenekler(loop, readTr),
 * dinle(f) → f(OkumaDurumu) ve kaldırma işlevi; hata(f) → f(metin).
 */
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../cekirdek/cekirdek.dart';
import '../kopru/sure.dart';
import '../ses.dart';
import 'liste.dart';

const double HIZ = 0.8;
const _kanal = MethodChannel('thousand/okuma');
const _olaylar = EventChannel('thousand/okuma/olaylar');

/// Telefonun servisinde mi (ekran kapalıyken de).
final bool YEREL = Platform.isAndroid;

class OkumaDurumu {
  final bool etkin;
  final String? kelime;
  final int index;
  const OkumaDurumu(this.etkin, [this.kelime, this.index = 0]);
}

final Set<void Function(OkumaDurumu)> _dinleyenler = {};
final Set<void Function(String)> _hataDinleyenler = {};
void _bildir(OkumaDurumu d) {
  if (d.etkin && d.kelime != null) calismaDokun('dm');   // dinleme de çalışma süresidir
  for (final f in _dinleyenler.toList()) { f(d); }
}
void _hataBildir(String m) { for (final f in _hataDinleyenler.toList()) { f(m); } }
void Function() dinle(void Function(OkumaDurumu) f) { _dinleyenler.add(f); return () => _dinleyenler.remove(f); }
void Function() hata(void Function(String) f) { _hataDinleyenler.add(f); return () => _hataDinleyenler.remove(f); }

StreamSubscription? _abone;
OkumaDurumu _sonYerel = const OkumaDurumu(false);

/// Açılışta bir kez: servisin olaylarını dinle.
void okumaKur() {
  if (!YEREL || _abone != null) return;
  _abone = _olaylar.receiveBroadcastStream().listen((e) {
    if (e is! Map) return;
    switch (e['tur']) {
      case 'wordStart':
        _sonYerel = OkumaDurumu(true, e['word'] as String?, (e['index'] as num?)?.toInt() ?? 0);
        _bildir(_sonYerel);
      case 'state':
        final a = e['active'] == true;
        _sonYerel = OkumaDurumu(a, a ? e['word'] as String? : null, (e['index'] as num?)?.toInt() ?? 0);
        _bildir(_sonYerel);
      case 'done':
        _sonYerel = const OkumaDurumu(false);
        _bildir(_sonYerel);
      case 'ttsError':
        _hataBildir((e['msg'] as String?)?.isNotEmpty == true ? e['msg'] as String : 'Ses/bildirim hatası');
    }
  }, onError: (_) {});
}

// ---- Dart ile okuma (servis yoksa) ----
class _J {
  bool calisiyor = false, loop = true, readTr = false;
  OkumaListesi? liste;
  int i = 0, gap = 500, nesil = 0;
  Timer? zaman;
}

final _J _j = _J();

void _jsDurdur() {
  _j.calisiyor = false;
  _j.nesil++;
  _j.zaman?.cancel();
  durdur();
  _bildir(const OkumaDurumu(false));
}

void _jsSonraki(int nesil) {
  if (!_j.calisiyor || nesil != _j.nesil) return;
  if (_j.i >= _j.liste!.words.length) {
    if (_j.loop) { _j.i = 0; } else { _jsDurdur(); return; }
  }
  final i = _j.i, w = _j.liste!.words[i];
  _bildir(OkumaDurumu(true, w, i));
  void ilerle() {
    if (nesil != _j.nesil) return;
    _j.i++;
    if (_j.gap > 0) { _j.zaman = Timer(Duration(milliseconds: _j.gap), () => _jsSonraki(nesil)); } else { _jsSonraki(nesil); }
  }
  kelimeyiOku(w, hiz: HIZ, bitti: () {
    if (nesil != _j.nesil) return;
    final say = _j.readTr ? _j.liste!.says[i] : '';
    if (say.isEmpty) { ilerle(); return; }
    _j.zaman = Timer(const Duration(milliseconds: 400), () {
      if (nesil != _j.nesil) return;
      konus(say, 'tr-TR', HIZ, ilerle);
    });
  });
}

void oku({required List<String> anahtarlar, int baslangic = 0, required int gap, required bool loop, required bool readTr}) {
  final liste = okumaListesi(anahtarlar, (k) => ANAHTARLA[k], YEREL ? (w) { final s = slugOf(w); return kayitVar(w) ? 'flutter_assets/assets/audio/$s.mp3' : ''; } : (w) => '');
  if (liste.words.isEmpty) return;
  if (YEREL) {
    _kanal.invokeMethod('speakGroup', {...liste.harita(), 'rate': HIZ, 'loop': loop, 'readTr': readTr, 'gap': gap, 'start': baslangic}).catchError((e) {
      // Servis başlatılamazsa (ör. Android'in arka plan sınırı) uygulama çökmesin: hata Liste'de gösterilir.
      _hataBildir('Okuma başlatılamadı: ${e is PlatformException ? e.message : e}');
      _bildir(const OkumaDurumu(false));
    });
    return;
  }
  _jsDurdur();
  _j
    ..calisiyor = true
    ..liste = liste
    ..i = baslangic
    ..gap = gap
    ..loop = loop
    ..readTr = readTr;
  _jsSonraki(_j.nesil);
}

void okumayiDurdur() {
  if (YEREL) {
    _kanal.invokeMethod('stop').catchError((_) {});
  } else if (_j.calisiyor) {
    _jsDurdur();
  }
}

Future<OkumaDurumu> durum() async {
  if (YEREL) {
    try {
      final s = await _kanal.invokeMapMethod<String, dynamic>('getState');
      final a = s?['active'] == true;
      return OkumaDurumu(a, a ? s!['word'] as String? : null, (s?['index'] as num?)?.toInt() ?? 0);
    } catch (_) {
      return const OkumaDurumu(false);
    }
  }
  return OkumaDurumu(_j.calisiyor, _j.calisiyor && _j.liste != null && _j.i < _j.liste!.words.length ? _j.liste!.words[_j.i] : null, _j.i);
}

void bekleme(int ms) { if (YEREL) { _kanal.invokeMethod('setGap', ms).catchError((_) {}); } else { _j.gap = ms; } }
void secenekler(bool loop, bool readTr) {
  if (YEREL) { _kanal.invokeMethod('setOptions', {'loop': loop, 'readTr': readTr}).catchError((_) {}); } else { _j.loop = loop; _j.readTr = readTr; }
}
void bildirimAyarlariniAc() { if (YEREL) _kanal.invokeMethod('openNotificationSettings').catchError((_) {}); }
