/*
 * İki cihazın ilerlemesini birleştirir (hesap.dart → esitle). Saf işlev; test/esitleme_test.dart denetler.
 * Yedek biçimi: {v, t, sifir, keys: {ox3000_*: değer}}. sifir: ilerlemenin en son sıfırlandığı an (ms; hiç
 * sıfırlanmadıysa 0). Sıfırlama damgası eski olan tarafın ilerlemesi atılır (sıfırlama öteki cihaza da geçsin).
 * Damgalar eşitse anahtar anahtar birleşir:
 *   ox3000_srs_v1      kelime başına en son cevaplanan kayıt (a büyük olan; eşitse cevap sayısı çok olan; o da eşitse yerel)
 *   ox3000_daily_v1    gün başına cevabı çok olan giriş; süre alanları (sm, dm) ayrıca en büyüğü, ilk başlangıç (b0) en küçüğü
 *   ox3000_sessions_v1 sınav oturumlarının birleşimi (zamana göre, son 300)
 *   ox3000_parca_v1    yerel; kaydı öteki cihazdan gelen kelimelerin yarım turu atılır
 *   ox3000_exam_batch_v1, ox3000_settings_v1   yerel varsa yerel (ayarlar cihaza göre kalır); yalnız kelime sırası
 *                      (ayarlarda sona: {g, t}) en son değişen cihazdan alınır ve süren yeni kelime turu da onunla gelir
 * İki cihazda AYNI gün eşitlemeden çalışılırsa o günün sayıları toplanmaz, büyüğü alınır.
 */
import 'dart:convert';

import '../cekirdek/srs.dart' show sayiOf;

const SRSK = 'ox3000_srs_v1', GUNK = 'ox3000_daily_v1', OTK = 'ox3000_sessions_v1', PARK = 'ox3000_parca_v1',
    TURK = 'ox3000_exam_batch_v1', AYARK = 'ox3000_settings_v1';
const ILERLEME_ANAHTARLARI = [SRSK, GUNK, OTK, PARK, TURK];
const SURE_ALANLARI = ['sm', 'dm'];

class Birlesim {
  final Map<String, dynamic> keys;
  final int sifir;
  const Birlesim(this.keys, this.sifir);
}

/// Anahtar sırasından bağımsız metin (iki yedek aynı mı diye karşılaştırmak için).
String kanonik(Object? v) {
  Object? sirala(Object? x) {
    if (x is Map) { final k = x.keys.map((e) => '$e').toList()..sort(); return {for (final a in k) a: sirala(x[a])}; }
    if (x is List) return [for (final a in x) sirala(a)];
    return x;
  }
  return jsonEncode(sirala(v));
}

Map<String, dynamic> _h(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
dynamic _kopya(Object? v) => v == null ? null : jsonDecode(jsonEncode(v));

int _sonaAni(Map<String, dynamic> k) => sayiOf(_h(_h(k[AYARK])['sona'])['t']);

/// Ayarlar: yerel; kelime sırası (sona) en son değiştirenden.
Map<String, dynamic>? _ayar(Map<String, dynamic> y, Map<String, dynamic> u) {
  if (y[AYARK] == null) return u[AYARK] == null ? null : _h(u[AYARK]);
  final a = _h(y[AYARK]);
  if (_sonaAni(u) > _sonaAni(y)) a['sona'] = _h(u[AYARK])['sona'];
  return a;
}

Birlesim birlestir(Map<String, dynamic> yerel, int yerelSifir, Map<String, dynamic>? uzak, int uzakSifir) {
  final y = _h(_kopya(yerel)), u = _h(_kopya(uzak));
  if (uzak == null || yerelSifir > uzakSifir) {
    final a = _ayar(y, u);
    if (a != null) y[AYARK] = a;
    return Birlesim(y, yerelSifir);
  }
  if (uzakSifir > yerelSifir) {
    final out = <String, dynamic>{};
    for (final k in ILERLEME_ANAHTARLARI) { if (u[k] != null) out[k] = u[k]; }
    final a = _ayar(y, u);
    if (a != null) out[AYARK] = a;
    return Birlesim(out, uzakSifir);
  }
  final out = <String, dynamic>{};
  // kelime kayıtları
  final ys = _h(y[SRSK]), us = _h(u[SRSK]), s = <String, dynamic>{}, uzaktan = <String>{};
  for (final k in {...ys.keys, ...us.keys}) {
    final a = ys[k], b = us[k];
    if (a is! Map) { if (b is Map) { s[k] = b; uzaktan.add(k); } continue; }
    if (b is! Map) { s[k] = a; continue; }
    final ta = sayiOf(a['a']), tb = sayiOf(b['a']);
    final na = sayiOf(a['n']) + sayiOf(a['l']), nb = sayiOf(b['n']) + sayiOf(b['l']);
    if (tb > ta || (tb == ta && nb > na)) { s[k] = b; uzaktan.add(k); } else { s[k] = a; }
  }
  if (s.isNotEmpty) out[SRSK] = s;
  // günlük sayılar
  final yg = _h(y[GUNK]), ug = _h(u[GUNK]), g = <String, dynamic>{};
  for (final k in {...yg.keys, ...ug.keys}) {
    final a = yg[k], b = ug[k];
    if (a is! Map) { if (b is Map) g[k] = b; continue; }
    if (b is! Map) { g[k] = a; continue; }
    final na = sayiOf(a['n']), nb = sayiOf(b['n']);
    final e = _h(nb > na || (nb == na && sayiOf(b['k']) > sayiOf(a['k'])) ? b : a);
    for (final f in SURE_ALANLARI) {
      final m = sayiOf(a[f]) > sayiOf(b[f]) ? sayiOf(a[f]) : sayiOf(b[f]);
      if (m > 0) e[f] = m;
    }
    final ba = sayiOf(a['b0']), bb = sayiOf(b['b0']);
    final b0 = ba == 0 ? bb : (bb == 0 ? ba : (ba < bb ? ba : bb));
    if (b0 > 0) e['b0'] = b0;
    g[k] = e;
  }
  if (g.isNotEmpty) out[GUNK] = g;
  // sınav oturumları
  final ot = <int, dynamic>{};
  for (final l in [u[OTK], y[OTK]]) {
    if (l is List) { for (final x in l) { if (x is Map) ot[sayiOf(x['t'])] = x; } }
  }
  if (ot.isNotEmpty) {
    final sirali = ot.keys.toList()..sort();
    final son = sirali.length > 300 ? sirali.sublist(sirali.length - 300) : sirali;
    out[OTK] = [for (final t in son) ot[t]];
  }
  // yarım turlar: kaydı öteki cihazdan gelen kelimenin yerel yarım turu geçersiz
  final yp = _h(y[PARK])..removeWhere((k, _) => uzaktan.contains(k));
  if (yp.isNotEmpty) out[PARK] = yp;
  final tur = _sonaAni(u) > _sonaAni(y) ? u[TURK] : y[TURK] ?? u[TURK];
  if (tur != null) out[TURK] = tur;
  final ayar = _ayar(y, u);
  if (ayar != null) out[AYARK] = ayar;
  return Birlesim(out, yerelSifir);
}
