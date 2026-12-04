/*
 * İlerleme ve İstatistikler ekranlarının hesapları, ekrandan bağımsız; test/ilerleme_test.dart denetler.
 * Hepsi SRS'in kayıtlarından (ox3000_srs_v1), günlük özetten (ox3000_daily_v1) ve sınav oturumlarından
 * (ox3000_sessions_v1) okur; hiçbir şey yazmaz.
 */
import 'dart:math' as math;

import '../cekirdek/kelime.dart';
import '../cekirdek/srs.dart';

String _p2(int n) => n.toString().padLeft(2, '0');
const SEVIYELER = ['A1', 'A2', 'B1', 'B2'];

// ---------- İlerleme ----------
class SeviyeSayisi { final String lv; int total = 0, mature = 0; SeviyeSayisi(this.lv); }

/// Seviye başına olgun / toplam (yalnız katalogda olan seviyeler).
List<SeviyeSayisi> seviyeler(Srs srs, List<Grup> gruplar) {
  final L = <String, SeviyeSayisi>{};
  for (var i = 0; i < gruplar.length; i++) {
    final c = srs.groupCounts(i), x = L.putIfAbsent(gruplar[i].level, () => SeviyeSayisi(gruplar[i].level));
    x.total += c.total; x.mature += c.mature;
  }
  return [for (final l in SEVIYELER) if (L[l] != null) L[l]!];
}

class Kisim { final int no; final String level, durum; final Sayilar c; Kisim(this.no, this.level, this.c, this.durum); }

/// Kısım kutucukları: durum "tamam" (hepsi olgun), "acik" (çalışılan var), "" (hepsi yeni).
List<Kisim> kisimlar(Srs srs, List<Grup> gruplar) => [
      for (var i = 0; i < gruplar.length; i++)
        () {
          final c = srs.groupCounts(i);
          return Kisim(gruplar[i].no, gruplar[i].level, c, c.mature == c.total ? 'tamam' : c.fresh < c.total ? 'acik' : '');
        }(),
    ];

String tarihSaat(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  return '${_p2(d.day)}.${_p2(d.month)}.${d.year} ${_p2(d.hour)}:${_p2(d.minute)}';
}

class SinavSatiri { final int ok, n, yuzde; final String sinif, ayrinti; SinavSatiri(this.ok, this.n, this.yuzde, this.sinif, this.ayrinti); }

/// Son 30 sınav, en yeni üstte.
List<SinavSatiri> sonSinavlar(Object? oturumlar) {
  final l = oturumlar is List ? oturumlar : const [];
  final son = l.length > 30 ? l.sublist(l.length - 30) : l;
  return son.reversed.whereType<Map>().map((e) {
    final n = sayiOf(e['n']), ok = sayiOf(e['ok']);
    final p = n > 0 ? (ok / n * 100).round() : 0;
    final parca = [
      if (sayiOf(e['rev']) > 0) 'Tekrar ${sayiOf(e['revOk'])}/${sayiOf(e['rev'])}',
      if (sayiOf(e['nw']) > 0) 'Yeni ${sayiOf(e['nwOk'])}/${sayiOf(e['nw'])}',
    ];
    return SinavSatiri(ok, n, p, p >= 90 ? 'iyi' : p >= 70 ? 'orta' : 'dusuk', '${tarihSaat(sayiOf(e['t']))} · ${parca.join(' · ')}');
  }).toList();
}

// ---------- İstatistikler ----------
const HAFTA = ['Paz', 'Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt'];

/// Gün numarası (yerel) → o güne denk gelen an (yalnız gösterim için).
DateTime gunTarihi(Srs srs, int d) => DateTime.fromMillisecondsSinceEpoch(srs.now() + (d - srs.today()) * gunMs);
String gunAy(Srs srs, int d) { final x = gunTarihi(srs, d); return '${_p2(x.day)}.${_p2(x.month)}'; }
String gunAyYil(Srs srs, int d) => '${gunAy(srs, d)}.${gunTarihi(srs, d).year}';
String gunAdi(Srs srs, int i, int d) => i == 0 ? 'Bugün' : i == 1 ? 'Yarın' : HAFTA[gunTarihi(srs, d).weekday % 7];

/// Binlik ayraçlı (tr-TR: 1.234).
String sayi(num n) {
  final s = n.round().abs().toString(), b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return (n < 0 ? '-' : '') + b.toString();
}

class GunSayisi { final int d, n, ok, bad, nw; GunSayisi(this.d, this.n, this.ok, this.bad, this.nw); }

Map<String, dynamic>? _gun(Map<String, dynamic> DL, int d) { final e = DL['$d']; return e is Map<String, dynamic> ? e : (e is Map ? Map<String, dynamic>.from(e) : null); }

List<GunSayisi> son30(Srs srs) {
  final T = srs.today(), DL = srs.daily(), out = <GunSayisi>[];
  for (var d = T - 29; d <= T; d++) {
    final e = _gun(DL, d);
    final n = sayiOf(e?['n']), ok = sayiOf(e?['ok']);
    out.add(GunSayisi(d, n, ok, n - ok, sayiOf(e?['nw'])));
  }
  return out;
}

class Seri { final int simdi, enUzun; final bool bugun; Seri(this.simdi, this.enUzun, this.bugun); }

/// Çalışma serisi: art arda en az bir sınav cevabı olan günler. Bugün henüz çalışılmadıysa dünden geriye sayılır.
Seri seriler(Srs srs) {
  final T = srs.today(), DL = srs.daily();
  final gun = DL.keys.map(int.tryParse).whereType<int>().where((d) => sayiOf(_gun(DL, d)?['n']) > 0 && d <= T).toList()..sort();
  var enUzun = 0, run = 0;
  int? once;
  for (final d in gun) { run = once != null && d == once + 1 ? run + 1 : 1; enUzun = math.max(enUzun, run); once = d; }
  final set = gun.toSet();
  var simdi = 0, d = set.contains(T) ? T : T - 1;
  while (set.contains(d)) { simdi++; d--; }
  return Seri(simdi, enUzun, set.contains(T));
}

class Bitis { final bool bitti, yok; final int tarih, gun, kalan; final double ort;
  Bitis({this.bitti = false, this.yok = false, this.tarih = 0, this.gun = 0, this.kalan = 0, this.ort = 0}); }

/// Tahmini bitiş (bütün kelimeler olgun): ilk sınav gününden beri günde ortalama sınav kartıyla kalan kartlar.
Bitis bitisTahmini(Srs srs, [int Function(String)? anlamSay]) {
  anlamSay ??= (_) => 1;
  final tot = srs.totals();
  if (tot.fresh == 0 && tot.learning == 0) return Bitis(bitti: true);
  final T = srs.today(), DL = srs.daily(), R = srs.records(), IV = Srs.IV;
  int kartOf(Map<String, dynamic>? e) => e == null ? 0 : (e['k'] != null ? sayiOf(e['k']) : sayiOf(e['n']));
  final gunler = DL.keys.map(int.tryParse).whereType<int>().where((d) => d <= T && kartOf(_gun(DL, d)) > 0).toList();
  if (gunler.isEmpty) return Bitis(yok: true);
  final ilk = gunler.reduce(math.min), son = kartOf(_gun(DL, T)) > 0 ? T : T - 1;
  var kart = 0, n = 0, ok = 0;
  for (final d in gunler) {
    if (d <= son) { final e = _gun(DL, d); kart += kartOf(e); n += sayiOf(e?['n']); ok += sayiOf(e?['ok']); }
  }
  final ort = kart / math.max(1, son - ilk + 1);
  final p = math.min(1.0, math.max(0.3, n > 0 ? ok / n : 1.0));
  final E2 = (1 + p + (1 - p) / p) / (p * p), E3 = 1 + (1 - p) * E2, E1 = 1 / p + E2;
  final E = [1 + p * E2 + (1 - p) * E1, E1, E2, E3];
  var kalan = 0.0;
  var enErken = tot.fresh > 0 ? T + IV[2] + IV[3] : T;
  for (var i = 0; i < tot.total; i++) {
    final k = srs.catalogKey(i)!, r = R[k], b = r is Map ? sayiOf(r['b']) : 0;
    if (b >= 4) continue;
    kalan += E[b] * anlamSay(k);
    if (r is Map) enErken = math.max(enErken, math.max(sayiOf(r['due']), T) + (b == 1 ? IV[2] + IV[3] : b == 2 ? IV[3] : 0));
  }
  final tarih = math.max(T + (kalan / ort).ceil(), enErken);
  return Bitis(tarih: tarih, gun: tarih - T, ort: ort, kalan: kalan.round());
}

String _ondalik1(double x) => x.toStringAsFixed(1).replaceAll('.', ',');

/// Genel kutucuklar: [başlık, değer, açıklama]
List<List<String>> kutucuklar(Srs srs, [int Function(String)? anlamSay]) {
  final DL = srs.daily(), g30 = son30(srs);
  var n = 0, ok = 0, n30 = 0, ok30 = 0;
  for (final k in DL.keys) { final e = _gun(DL, int.tryParse(k) ?? -1) ?? (DL[k] is Map ? Map<String, dynamic>.from(DL[k]) : null); n += sayiOf(e?['n']); ok += sayiOf(e?['ok']); }
  for (final x in g30) { n30 += x.n; ok30 += x.ok; }
  final st = seriler(srs), fe = bitisTahmini(srs, anlamSay), tot = srs.totals();
  return [
    ['Toplam cevap', sayi(n), 'Son 30 gün: ${sayi(n30)}'],
    ['Doğruluk', n > 0 ? '%${(ok / n * 100).round()}' : '—', n30 > 0 ? 'Son 30 gün: %${(ok30 / n30 * 100).round()}' : 'Son 30 gün: —'],
    ['Çalışma serisi', '${st.simdi} gün', st.simdi > 0 && !st.bugun ? 'Bugün çalışırsan seri sürer' : 'Art arda sınav yapılan gün'],
    ['En uzun seri', '${st.enUzun} gün', ''],
    ['Çalışılan', sayi(tot.mature + tot.learning), 'Olgun: ${sayi(tot.mature)}'],
    [
      'Tahmini bitiş',
      fe.bitti ? 'Bitti' : fe.yok ? '—' : gunAyYil(srs, fe.tarih),
      fe.bitti ? 'Tüm kelimeler olgun' : fe.yok ? 'Henüz sınav yok' : '≈${sayi(fe.gun)} gün · günde ort. ${_ondalik1(fe.ort)} kart',
    ],
  ];
}

class Kayit { final String k; final int b, due, l; Kayit(this.k, this.b, this.due, this.l); }

/// Katalogdaki kayıtlar.
List<Kayit> kayitlar(Srs srs, Map<String, Object?> anahtarla) {
  final R = srs.records();
  return [
    for (final k in R.keys)
      if (anahtarla.containsKey(k) && R[k] is Map) Kayit(k, sayiOf(R[k]['b']), sayiOf(R[k]['due']), sayiOf(R[k]['l'])),
  ];
}

/// Kutu dağılımı: Kutu 1, 2, 3, olgun (4–7).
List<int> kutuDagilimi(List<Kayit> kayit) {
  final c = [0, 0, 0, 0];
  for (final r in kayit) { c[math.min(4, math.max(1, r.b)) - 1]++; }
  return c;
}

class GunTekrar { final int d; int n = 0; GunTekrar(this.d); }

/// Önümüzdeki 7 gün: her gün vadesi gelecek tekrar (bugün = gecikenler dahil).
List<GunTekrar> yediGun(Srs srs, List<Kayit> kayit) {
  final T = srs.today(), out = [for (var i = 0; i < 7; i++) GunTekrar(T + i)];
  for (final r in kayit) { final i = math.max(0, r.due - T); if (i < 7) out[i].n++; }
  return out;
}

/// En çok yanlış yapılan 10 kelime (eşitse düşük kutu önce).
List<Kayit> enCokYanlis(List<Kayit> kayit) {
  final l = kayit.where((r) => r.l > 0).toList();
  // JS sort kararlı; Dart'ın sort'u değil: eşitlikte özgün sırayı koru.
  final sira = {for (var i = 0; i < l.length; i++) l[i]: i};
  l.sort((a, b) { final f = b.l - a.l; if (f != 0) return f; final g = a.b - b.b; return g != 0 ? g : sira[a]! - sira[b]!; });
  return l.take(10).toList();
}

class Eksen { final double step, max; const Eksen(this.step, this.max); }

/// Temiz eksen: adım 1/2/5×10^k, üst sınır adımın katı.
Eksen eksen(num v, int n) {
  final raw = math.max(1, v) / n, p = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble(), m = raw / p;
  final step = math.max(1.0, (m <= 1 ? 1 : m <= 2 ? 2 : m <= 5 ? 5 : 10) * p);
  return Eksen(step, (math.max(1, v) / step).ceil() * step);
}
