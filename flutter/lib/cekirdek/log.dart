/*
 * log.dart — Kullanım kaydı (olay günlüğü). Eski log.js'in karşılığı, anahtarlar ve biçim aynı. Olaylar cihazda
 * birikir; hesap VE kullanıcı izni varsa hesap.dart arada bir sunucuya da gönderir (yoksa yalnız cihazda kalır).
 *
 * Her olay: [zaman(ms), tür, veri?]. Türler: sayfa {p}, test_bas {n}, test {k, ok}, sinav_bas {rev,nw,yz},
 * cevap {k, y, ok, b, ms, yz, g?}, baska_karsilik {k, w}, sinav_bit {n,ok,tum}, okuma {…}, okuma_hata {m},
 * hesap {a}, hesap_hata {f, m}, bildirim {a, …}, durt {s}, ayar {...}, dev {a}, hata {m, f, l}.
 * Yazma toplu ve ertelenmiş: olay önce bellekte birikir, en geç BEKLE ms sonra tek seferde yazılır; uygulama arka plana
 * geçerken hemen yazılır. En fazla MAX olay tutulur. sira(): şimdiye dek eklenen olay sayısı (silinenler dahil).
 */
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'depo.dart';

class OxLog {
  static const KEY = 'ox3000_log_v1', UIDK = 'ox3000_uid', SEQK = 'ox3000_log_sira';
  static const int MAX = 5000, BEKLE = 1000;

  final Depo depo;
  final int Function() saat;
  /// Zamanlayıcı (testte elle ilerletilir).
  final Object? Function(void Function() f, int ms) zamanla;
  final void Function(Object? z) iptal;

  List<dynamic>? _buf;
  int _seq = -1;
  bool _kirli = false;
  Object? _zaman;

  OxLog(this.depo, {int Function()? saat, Object? Function(void Function() f, int ms)? zamanla, void Function(Object? z)? iptal})
      : saat = saat ?? (() => DateTime.now().millisecondsSinceEpoch),
        zamanla = zamanla ?? ((f, ms) => Timer(Duration(milliseconds: ms), f)),
        iptal = iptal ?? ((z) { if (z is Timer) z.cancel(); });

  List<dynamic> _load() {
    if (_buf != null) return _buf!;
    dynamic v;
    try { v = jsonDecode(depo.getItem(KEY) ?? '[]'); } catch (_) { v = []; }
    _buf = v is List ? v : <dynamic>[];
    return _buf!;
  }

  int sira() {
    if (_seq >= 0) return _seq;
    var n = 0;
    try { n = int.tryParse(depo.getItem(SEQK) ?? '') ?? 0; } catch (_) {}
    _seq = max(n, _load().length);
    return _seq;
  }

  String uid() {
    try {
      var u = depo.getItem(UIDK);
      if (u == null || u.isEmpty) {
        final r = Random();
        final a = List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join();
        final t = saat().toRadixString(16);
        u = a + t.substring(max(0, t.length - 4));
        depo.setItem(UIDK, u);
      }
      return u;
    } catch (_) {
      return '';
    }
  }

  void add(String type, [Object? data]) {
    try {
      final b = _load(), s = sira() + 1;
      final e = <dynamic>[saat(), type];
      if (data != null) e.add(data);
      b.add(e);
      _seq = s;
      if (b.length > MAX) b.removeRange(0, b.length - MAX);
      _kirli = true;
      _zaman ??= zamanla(yaz, BEKLE);
    } catch (_) {}
  }

  /// Biriken olayları depoya yaz. Yazılamazsa sessizce geçilir (kayıt en önemsiz veri).
  void yaz() {
    if (_zaman != null) { iptal(_zaman); _zaman = null; }
    if (!_kirli) return;
    _kirli = false;
    try {
      depo.setItem(KEY, jsonEncode(_load()));
      depo.setItem(SEQK, '$_seq');
    } catch (_) {}
  }

  int count() => _load().length;
  List<dynamic> events() => _load();
  int size() {
    yaz();
    try { return (depo.getItem(KEY) ?? '').length; } catch (_) { return 0; }
  }

  void clear() {
    _buf = [];
    _kirli = false;
    try { depo.removeItem(KEY); } catch (_) {}
  }

  /// Hafıza dolunca yer açar: en eski yarıyı siler. Silinen bir şey olduysa true.
  bool yerAc() {
    final b = _load();
    if (b.length < 2) {
      if (b.isEmpty) return false;
      clear();
      return true;
    }
    b.removeRange(0, (b.length / 2).ceil());
    _kirli = false;
    try { depo.setItem(KEY, jsonEncode(b)); } catch (_) { clear(); }
    return true;
  }

  /// Dışa aktarılacak tüm veri: olaylar + ilerleme durumu.
  Map<String, dynamic> snapshot({String? surum, String? cihaz}) {
    dynamic j(String k, dynamic d) {
      try { final v = jsonDecode(depo.getItem(k) ?? 'null'); return v ?? d; } catch (_) { return d; }
    }
    return {
      'uygulama': 'thousand', 'kimlik': uid(), 'surum': surum,
      'zaman': saat(), 'cihaz': cihaz,
      'ayar': j('ox3000_settings_v1', {}), 'gelistirici': j('ox3000_dev_v1', {}),
      'kelimeler': j('ox3000_srs_v1', {}), 'gunluk': j('ox3000_daily_v1', {}),
      'sinavlar': j('ox3000_sessions_v1', []),
      'olaylar': _load(),
    };
  }
}
