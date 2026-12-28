/*
 * "yüzde yüz" köprüsü (yalnız Windows): günün sonucunu bilgisayardaki ortak klasöre yazar; yüzde yüz uygulaması
 * oradan okur. Protokol: C:\Ortak\Masaustu\yuzde-yuz-baglanma-protokolu.md (sürüm 1). Klasör:
 *   C:\Ortak\yuzde-yuz-kopru\apps\thousand\   app.json, days\YYYY-AA-GG.json  (program.json ve reports\ koçundur)
 * Kurallar: yalnız kendi klasörümüze yazılır; dosya önce .tmp olarak yazılıp taşınır; klasör yoksa ya da
 * yazılamıyorsa sessizce geçilir (köprü uygulamayı asla bozmaz); asıl kayıtlar uygulamanın deposunda kalır,
 * buraya yalnız kopya gider. Gün dosyası günün SON hâlidir: aynı veriden iki kez yazınca içerik değişmez.
 *
 * Telefondaki çalışma eşitlemeyle (hesap.dart → esitle) bu bilgisayara gelir, buradan köprüye düşer.
 *
 * "Yapıldı" kuralı (app.json → doneRule): o günün programındaki (program.json) yeni kelime hedefi tamamlandıysa ve
 * bugün için geciken tekrar kalmadıysa; ya da programdaki sürenin en az %80'i dolup sınavda en az 30 kart
 * cevaplandıysa. Programda o gün çalışma yoksa 30 kart yeter. Başlandı ama yetmediyse "partial".
 * kopruGunu saf işlevdir; test/kopru_test.dart denetler.
 */
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../cekirdek/cekirdek.dart';
import '../cekirdek/deneme.dart';
import '../cekirdek/srs.dart';

const KOPRU_KOK = r'C:\Ortak\yuzde-yuz-kopru';
const KOPRU_KIMLIK = 'thousand';
const int EN_AZ_KART = 30;

const Map<String, dynamic> KOPRU_UYGULAMA = {
  'protocol': 1,
  'id': KOPRU_KIMLIK,
  'name': 'Thousand',
  'description': '3000 İngilizce kelime: aralıklı tekrarla sınav',
  'color': '#2B5AA0',
  'dayStartsAt': '00:00',
  'ifNoRecord': 'missed',
  'doneRule': 'Günün yeni kelime hedefi tamamlanıp geciken tekrar kalmadıysa ya da programdaki sürenin en az %80\'i '
      'dolup sınavda en az 30 kart cevaplandıysa yapıldı sayılır.',
  'metrics': [
    {'id': 'sure', 'name': 'Çalışma süresi', 'unit': 'dk', 'goal': 60, 'better': 'up', 'chart': 'bar'},
    {'id': 'ogrenilen', 'name': 'Öğrenilen kelime', 'unit': 'kelime', 'goal': 3000, 'better': 'up', 'chart': 'line'},
    {'id': 'olgun', 'name': 'Olgun kelime', 'unit': 'kelime', 'goal': null, 'better': 'up', 'chart': 'line'},
    {'id': 'dogruluk', 'name': 'Sınav doğruluğu', 'unit': '%', 'goal': 85, 'better': 'up', 'chart': 'line'},
    {'id': 'kart', 'name': 'Cevaplanan kart', 'unit': 'kart', 'goal': null, 'better': 'up', 'chart': 'bar'},
    {'id': 'geciken', 'name': 'Geciken tekrar', 'unit': 'kelime', 'goal': 0, 'better': 'down', 'chart': 'line'},
  ],
};

class GunPlani {
  final int dakika;
  final int? yeni;
  const GunPlani(this.dakika, [this.yeni]);
}

String _iki(int n) => n.toString().padLeft(2, '0');

/// Gün numarası (1970'ten beri yerel gün) → YYYY-AA-GG.
String gunTarihi(int gun) {
  final d = DateTime.utc(1970, 1, 1).add(Duration(days: gun));
  return '${d.year}-${_iki(d.month)}-${_iki(d.day)}';
}

/// Saat farkıyla ISO zaman: 2026-12-28T20:15:00+03:00
String isoYerel(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms), o = d.timeZoneOffset, m = o.inMinutes.abs();
  return '${d.year}-${_iki(d.month)}-${_iki(d.day)}T${_iki(d.hour)}:${_iki(d.minute)}:${_iki(d.second)}'
      '${o.isNegative ? '-' : '+'}${_iki(m ~/ 60)}:${_iki(m % 60)}';
}

String _sayi(num n) => n.toString();

/// Bir günün köprü kaydı (updatedAt hariç). e: günlük kayıt {n, ok, nw, k, sm, dm, b0}. toplam: o günün sonunda
/// döngüdeki kelime sayısı. olgun/geciken yalnız bugün bilinir (geçmiş günde null). Kayıt yoksa null.
Map<String, dynamic>? kopruGunu(String tarih, Map e, {required int toplam, int? olgun, int? geciken, GunPlani? plan}) {
  final n = sayiOf(e['n']), ok = sayiOf(e['ok']), nw = sayiOf(e['nw']);
  final kart = sayiOf(e['k']) > n ? sayiOf(e['k']) : n;
  final ms = sayiOf(e['sm']) + sayiOf(e['dm']), olculdu = e['sm'] != null || e['dm'] != null;
  final dk = (ms / 60000).round();
  if (kart == 0 && ms < 60000) return null;   // o gün kayda değer çalışma yok
  final hedefYeni = plan?.yeni, hedefDk = plan?.dakika ?? 0;
  final yeniTamam = hedefYeni != null && hedefYeni > 0 && nw >= hedefYeni && (geciken == null || geciken == 0);
  final sureTamam = hedefDk > 0 ? (olculdu && dk * 100 >= hedefDk * 80 && kart >= EN_AZ_KART) : kart >= EN_AZ_KART;
  final yapildi = yeniTamam || sureTamam;
  var oran = 0.0;
  if (hedefDk > 0 && olculdu) oran = dk / hedefDk;
  if (hedefYeni != null && hedefYeni > 0 && nw / hedefYeni > oran) oran = nw / hedefYeni;
  if (plan == null) oran = kart / EN_AZ_KART;
  final yuzde = yapildi ? 100 : (oran * 100).round().clamp(0, 99);
  final parca = <String>[
    if (kart > 0) 'Sınav: $kart kart${n > 0 ? ', %${(100 * ok / n).round()} doğru' : ''}',
    if (nw > 0) '$nw yeni kelime',
    if (olculdu && dk > 0) '$dk dk',
  ];
  final ozet = '${parca.isEmpty ? 'Yalnız liste çalışması' : parca.join(' · ')}. Toplam $toplam kelime'
      '${geciken != null && geciken > 0 ? ', $geciken tekrar bekliyor' : ''}.';
  return {
    'protocol': 1,
    'date': tarih,
    'status': yapildi ? 'done' : 'partial',
    'progress': yuzde,
    if (olculdu) 'minutes': dk,
    if (sayiOf(e['b0']) > 0) 'startedAt': isoYerel(sayiOf(e['b0'])),
    'summary': ozet,
    'metrics': {
      if (olculdu) 'sure': dk,
      'ogrenilen': toplam,
      'olgun': ?olgun,
      if (n > 0) 'dogruluk': double.parse(_sayi((1000 * ok / n).round() / 10)),
      if (kart > 0) 'kart': kart,
      'geciken': ?geciken,
    },
  };
}

/// program.json → tarih başına plan (aynı günün çalışmaları toplanır). Okunamazsa boş.
Map<String, GunPlani> programiOku(String metin) {
  final out = <String, GunPlani>{};
  try {
    final p = jsonDecode(metin);
    final l = p is Map ? p['sessions'] : null;
    if (l is! List) return out;
    for (final s in l) {
      if (s is! Map || s['date'] is! String) continue;
      final t = s['date'] as String, o = out[t];
      final y = s['newWords'] is num ? (s['newWords'] as num).toInt() : null;
      out[t] = GunPlani((o?.dakika ?? 0) + sayiOf(s['minutes']), y == null ? o?.yeni : (o?.yeni ?? 0) + y);
    }
  } catch (_) {}
  return out;
}

bool _ayni(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);

void _yaz(File f, Object veri) {
  final tmp = File('${f.path}.tmp');
  tmp.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(veri)}\n', flush: true);   // UTF-8, BOM'suz
  if (f.existsSync()) f.deleteSync();
  tmp.renameSync(f.path);
}

/// Köprüyü şimdi yaz (değişen dosyalar). Dönen: yazılan gün dosyası sayısı; köprü yoksa ya da hata olursa -1.
int kopruYaz({String kok = KOPRU_KOK, bool heryerde = false}) {
  if (DENEME || (!heryerde && !Platform.isWindows)) return -1;
  try {
    if (!Directory(kok).existsSync()) return -1;
    final dizin = Directory('$kok${Platform.pathSeparator}apps${Platform.pathSeparator}$KOPRU_KIMLIK');
    final gunler = Directory('${dizin.path}${Platform.pathSeparator}days')..createSync(recursive: true);
    final uyg = File('${dizin.path}${Platform.pathSeparator}app.json');
    Object? eskiUyg;
    try { eskiUyg = jsonDecode(uyg.readAsStringSync()); } catch (_) {}
    if (!_ayni(eskiUyg, KOPRU_UYGULAMA)) _yaz(uyg, KOPRU_UYGULAMA);

    var plan = <String, GunPlani>{};
    try { plan = programiOku(File('${dizin.path}${Platform.pathSeparator}program.json').readAsStringSync()); } catch (_) {}

    final dl = SRS.daily(), bugun = SRS.today();
    final sirali = dl.keys.map(int.tryParse).whereType<int>().where((d) => d <= bugun).toList()..sort();
    final olgun = SRS.totals().mature, geciken = SRS.dueList().length, dongu = SRS.inCycle();
    var toplam = 0, yazilan = 0;
    for (final d in sirali) {
      final e = dl['$d'];
      if (e is! Map) continue;
      toplam += sayiOf(e['nw']);
      final tarih = gunTarihi(d), f = File('${gunler.path}${Platform.pathSeparator}$tarih.json');
      Map? eski;
      try { final v = jsonDecode(f.readAsStringSync()); if (v is Map) eski = v; } catch (_) {}
      final yeni = kopruGunu(tarih, e,
          toplam: d == bugun ? dongu : toplam, olgun: d == bugun ? olgun : null, geciken: d == bugun ? geciken : null, plan: plan[tarih]);
      if (yeni == null) continue;
      if (d != bugun && eski != null && eski['metrics'] is Map) {   // geçmiş günün o gün ölçülen değerleri korunur
        final em = eski['metrics'] as Map, ym = yeni['metrics'] as Map<String, dynamic>;
        for (final k in ['olgun', 'geciken']) { if (em[k] != null) ym[k] = em[k]; }
      }
      final karsilastir = eski == null ? null : (Map.of(eski)..remove('updatedAt'));
      if (_ayni(karsilastir, yeni)) continue;
      _yaz(f, {...yeni, 'updatedAt': isoYerel(DateTime.now().millisecondsSinceEpoch)});
      yazilan++;
    }
    return yazilan;
  } catch (_) {
    return -1;
  }
}

Timer? _zaman;

/// Kısa süre sonra yaz (art arda cevaplarda tek yazma).
void kopruPlanla() {
  if (DENEME || !Platform.isWindows) return;
  _zaman?.cancel();
  _zaman = Timer(const Duration(seconds: 3), kopruYaz);
}
