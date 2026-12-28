/*
 * Kartlar ekranının mantığı (Test ve Sınav), ekrandan bağımsız; test/oturum_test.dart denetler.
 *
 * TEST (çalışma): ana sayfadaki yeni kelimeler karışık sırayla. İlerlemeyi değiştirmez. Bilemediğin kart destenin
 *   sonuna döner (yönü aynı kalır); hepsi bilinince test biter.
 * SINAV: önce vadesi gelen tekrarlar, sonra turun yeni kelimeleri (SRS.examQueue). Her cevap anında kaydedilir;
 *   yanlış bilinen aynı sınavda tekrar gelmez. Kuyruğun rastgele %10'u (yukarı yuvarlanır, en az 1) yazılı sorulur.
 * Yön: tr2en (Türkçesi gösterilir) ya da en2tr; Sınav'da önceki yanlışın yönü (SRS.dirOf), yoksa rastgele.
 * Çok anlamlı kelime: her anlam ayrı kart ("anahtar#anlamNo"), hep tr2en. Sınav'da yalnız bekleyen anlamlar gelir;
 *   karar o turun anlamlarının hepsi cevaplanınca verilir (SRS.answerMeaning) ve sayılar kelime başına bir.
 */
import 'dart:convert';

import '../cekirdek/kelime.dart';
import '../cekirdek/srs.dart';

const OTURUM_ANAHTARI = 'ox3000_sessions_v1';   // sınav oturumları (İlerleme sayfası için)

class KartKimligi {
  final String k;
  final int? i;
  const KartKimligi(this.k, this.i);
}

String kartId(String k, [int? i]) => i == null ? k : '$k#$i';
KartKimligi kartCoz(String id) {
  final j = id.lastIndexOf('#');
  return j < 0 ? KartKimligi(id, null) : KartKimligi(id.substring(0, j), int.parse(id.substring(j + 1)));
}

int kelimeSayisi(Iterable<String> ids) => ids.map((id) => kartCoz(id).k).toSet().length;

List<String> _kartlar(Srs srs, String k, int Function(String) anlamSay, bool hepsi) {
  final n = anlamSay(k);
  if (n < 2) return [k];
  final ii = hepsi ? List<int>.generate(n, (i) => i) : srs.pendingMeanings(k, n);
  return ii.map((i) => kartId(k, i)).toList();
}

List<String> dagit(Srs srs, List<List<String>> kelimeKartlari) {
  var l = <String>[];
  for (var n = 0; n < 30; n++) {
    l = _dagitBir(srs, kelimeKartlari);
    var yanyana = false;
    for (var j = 1; j < l.length; j++) { if (kartCoz(l[j]).k == kartCoz(l[j - 1]).k) { yanyana = true; break; } }
    if (!yanyana) break;
  }
  return l;
}

List<String> _dagitBir(Srs srs, List<List<String>> kelimeKartlari) {
  final out = <String>[], digerleri = <String>[];
  for (final ids in kelimeKartlari) {
    final a = srs.shuffle(List.of(ids));
    if (a.isEmpty) continue;
    out.add(a[0]);
    digerleri.addAll(a.skip(1));
  }
  for (final id in srs.shuffle(digerleri)) {
    final k = kartCoz(id).k, yer = <int>[];
    for (var j = 0; j <= out.length; j++) {
      if ((j == 0 || kartCoz(out[j - 1]).k != k) && (j == out.length || kartCoz(out[j]).k != k)) yer.add(j);
    }
    out.insert(yer.isNotEmpty ? yer[srs.rnd.nextInt(yer.length)] : out.length, id);
  }
  return out;
}

class SinavSayilari {
  int rev = 0, revOk = 0, nw = 0, nwOk = 0, ty = 0, tyOk = 0;
  final List<String> yanlis = [];
}

class Oturum {
  final String mod;   // "test" | "sinav"
  String? cur;
  final Map<String, String> yon = {};
  // test
  List<String> kuyruk = [];
  int toplam = 0, kelime = 0;
  // sınav
  List<String> liste = [];
  int tekrar = 0, i = 0;
  Set<String> yazili = {};
  /// Bilgisayarda "yazarak onayla": Test'te de Sınav'da da bütün kartlar yazılı ve hep Türkçeden İngilizceye.
  bool hepsiYazili = false;
  SinavSayilari ot = SinavSayilari();
  int Function(String)? anlamSay;
  Oturum(this.mod);
}

Oturum testKur(Srs srs, int Function(String) anlamSay, {bool hepsiYazili = false}) {
  final sira = dagit(srs, srs.shuffle(srs.newList(srs.listSize())).map((k) => _kartlar(srs, k, anlamSay, true)).toList());
  return Oturum('test')
    ..hepsiYazili = hepsiYazili
    ..cur = sira.isNotEmpty ? sira[0] : null
    ..kuyruk = sira.skip(1).toList()
    ..toplam = sira.length
    ..kelime = kelimeSayisi(sira);
}

Oturum sinavKur(Srs srs, int Function(String) anlamSay, {bool hepsiYazili = false}) {
  final q = srs.examQueue();
  List<String> ac(List<String> ks) => dagit(srs, ks.map((k) => _kartlar(srs, k, anlamSay, false)).toList());
  final tekrar = ac(q.reviews), liste = tekrar + ac(q.news);
  final nYazili = hepsiYazili ? liste.length : liste.isNotEmpty ? (liste.length / 10).ceil() : 0;
  return Oturum('sinav')
    ..hepsiYazili = hepsiYazili
    ..liste = liste
    ..tekrar = tekrar.length
    ..i = 0
    ..cur = liste.isNotEmpty ? liste[0] : null
    ..anlamSay = anlamSay
    ..yazili = srs.shuffle(List.of(liste)).take(nYazili).toSet();
}

String _rastgeleYon(Srs srs) => srs.rnd.nextDouble() < 0.5 ? 'tr2en' : 'en2tr';

/// Kartın yönü: kart desteye ilk girdiğinde belirlenir, oturum boyunca değişmez. Anlam kartı hep tr2en.
String yonu(Srs srs, Oturum o, String id) {
  return o.yon.putIfAbsent(id, () {
    if (o.hepsiYazili || kartCoz(id).i != null) return 'tr2en';
    return (o.mod == 'sinav' ? srs.dirOf(id) : null) ?? _rastgeleYon(srs);
  });
}

/// Destede derinlikteki kart: 0 üstteki, 1.. arkadakiler.
String? bak(Oturum o, int d) {
  if (o.mod == 'test') return d == 0 ? o.cur : (d - 1 < o.kuyruk.length ? o.kuyruk[d - 1] : null);
  final j = o.i + d;
  return j < o.liste.length ? o.liste[j] : null;
}

bool yaziliMi(Oturum o, String? k) => k != null && (o.hepsiYazili || (o.mod == 'sinav' && o.yazili.contains(k)));

void testCevap(Oturum o, bool bildi) {
  if (!bildi && o.cur != null) o.kuyruk.add(o.cur!);
  o.cur = o.kuyruk.isNotEmpty ? o.kuyruk.removeAt(0) : null;
}

class SinavCevabi {
  final CevapSonucu? sonuc;
  final bool yeniydi;
  SinavCevabi(this.sonuc, this.yeniydi);
}

/// Dönen: kararın sonucu (çok anlamlıda tur bitmediyse null) ve kelime yeni miydi.
SinavCevabi sinavCevap(Srs srs, Oturum o, bool dogru) {
  final id = o.cur!, c = kartCoz(id), yeniydi = srs.isNew(c.k), ot = o.ot;
  final sonuc = c.i == null ? srs.answer(c.k, dogru, o.yon[id]) : srs.answerMeaning(c.k, c.i!, dogru, o.anlamSay!(c.k));
  if (sonuc != null) {
    final ok = c.i == null ? dogru : sonuc.yanlis.isEmpty;
    if (yeniydi) { ot.nw++; if (ok) ot.nwOk++; } else { ot.rev++; if (ok) ot.revOk++; }
    if (!ok) ot.yanlis.add(c.k);
  }
  if (yaziliMi(o, id)) { ot.ty++; if (dogru) ot.tyOk++; }
  o.i++;
  o.cur = o.i < o.liste.length ? o.liste[o.i] : null;
  return SinavCevabi(sonuc, yeniydi);
}

int kalan(Oturum o) => o.kuyruk.length + (o.cur != null ? 1 : 0);

/// İlerleme çubuğu (0..1).
double oran(Oturum o) {
  if (o.mod == 'test') return o.toplam > 0 ? (o.toplam - kalan(o)) / o.toplam : 0;
  return o.liste.isNotEmpty ? (o.i / o.liste.length).clamp(0, 1).toDouble() : 0;
}

String sayac(Oturum o) {
  if (o.mod == 'test') return '${kelimeSayisi(o.cur != null ? [o.cur!, ...o.kuyruk] : const [])} kaldı';
  final L = o.liste, sira = kelimeSayisi(L.take(o.i + 1)), tk = kelimeSayisi(L.take(o.tekrar));
  return o.i < o.tekrar ? 'Tekrar $sira/$tk' : 'Yeni ${sira - tk}/${kelimeSayisi(L.skip(o.tekrar))}';
}

class OturumSonu {
  final String buyuk, kucuk, mesaj, dugme;
  final List<String> yanlis;
  final int n, ok;
  final bool tumu, test;
  OturumSonu({required this.buyuk, required this.kucuk, required this.mesaj, required this.dugme, this.yanlis = const [],
      this.n = 0, this.ok = 0, this.tumu = false, this.test = false});
}

OturumSonu testSonu(Oturum o) {
  if (o.toplam == 0) {
    return OturumSonu(buyuk: '🎉', kucuk: 'yeni kelime kalmadı', mesaj: 'Tüm kelimeler çalışılıyor. Sınav sekmesinden tekrarlara devam et.',
        dugme: 'Tekrar çalış', test: true);
  }
  return OturumSonu(buyuk: '${o.kelime}', kucuk: 'kelime çalışıldı', mesaj: 'Listeyi baştan sona çalıştın. 👏', dugme: 'Tekrar çalış', test: true);
}

/// Sınav bitti ya da bırakıldı: oturum kaydedilir (SRS.yaz: yazılamazsa kullanıcı uyarılır).
OturumSonu sinavSonu(Srs srs, Oturum o) {
  final ot = o.ot, n = ot.rev + ot.nw, ok = ot.revOk + ot.nwOk, tumu = o.liste.isNotEmpty && o.i >= o.liste.length;
  if (n > 0) {
    var L = srs.getJ(OTURUM_ANAHTARI, []);
    if (L is! List) L = [];
    L = List.of(L)..add({'t': srs.now(), 'n': n, 'ok': ok, 'rev': ot.rev, 'revOk': ot.revOk, 'nw': ot.nw, 'nwOk': ot.nwOk, 'ty': ot.ty, 'tyOk': ot.tyOk});
    final son = L.length > 300 ? L.sublist(L.length - 300) : L;
    srs.yaz(OTURUM_ANAHTARI, jsonEncode(son));
  }
  final left = srs.dueList().length, nd = srs.nextDue();
  final nxt = left > 0 ? 'Bugün daha $left tekrar var.' : (nd == null ? '' : 'Sonraki tekrar ${nd == 1 ? 'yarın' : '$nd gün sonra'}.');
  String ozet() => [
        ot.rev > 0 ? 'Tekrar: ${ot.revOk}/${ot.rev}' : '',
        ot.nw > 0 ? 'Yeni: ${ot.nwOk}/${ot.nw}' : '',
        ot.ty > 0 ? 'Yazılı: ${ot.tyOk}/${ot.ty}' : '',
      ].where((x) => x.isNotEmpty).join(' · ');
  String mesaj;
  if (tumu) {
    final nl = srs.newList(1).length;
    mesaj = 'Bu listenin bütün kelimeleri bitti. ${nl > 0 ? 'Ana sayfada yeni kelimeler seni bekliyor; çalışınca sınava dönebilirsin. ' : ''}$nxt';
    if (n > 0) mesaj = '${ozet()}. $mesaj';
  } else if (n == 0 && o.i > 0) {
    mesaj = 'Cevapların kaydedildi; kelime, bütün anlamları cevaplanınca sayılır.${nxt.isNotEmpty ? ' $nxt' : ''}';
  } else if (n == 0) {
    mesaj = ((left > 0 || srs.newList(1).isNotEmpty) ? 'Henüz cevap yok.' : 'Bugün sorulacak kelime yok. 🎉') + (nxt.isNotEmpty ? ' $nxt' : '');
  } else {
    mesaj = '${ozet()}. ${ot.nw > 0 ? '${ot.nw} kelime çalışılanlara eklendi. ' : ''}$nxt';
  }
  return OturumSonu(
    buyuk: n > 0 ? '$ok/$n' : '0', kucuk: n > 0 ? 'doğru' : 'kelime cevaplandı', mesaj: mesaj,
    yanlis: List.of(ot.yanlis), dugme: tumu ? 'Yeni liste' : 'Sınava devam', n: n, ok: ok, tumu: tumu,
  );
}

/// Aynı Türkçe karşılığın kelimeleri: norm(anlam) → kelimeler.
Map<String, Set<String>> esAnlamDizini(Srs srs, List<Grup> gruplar) {
  final m = <String, Set<String>>{};
  for (final g in gruplar) {
    for (final d in g.items) {
      for (final a in srs.meanings(d)) {
        for (final x in Srs.alts(a)) { (m[x] ??= {}).add(d.w); }
      }
    }
  }
  return m;
}

/// Yazılı Türkçeden İngilizceye kartta aynı Türkçe karşılığa sahip başka bir kelime yazıldıysa o kelime döner.
String? baskaKarsilik(Map<String, Set<String>> dizin, String anlam, String w, String yazilan) {
  final y = Srs.norm(yazilan);
  if (y.isEmpty) return null;
  for (final a in Srs.alts(anlam)) {
    for (final w2 in dizin[a] ?? const <String>{}) {
      if (w2 != w && Srs.alts(w2).contains(y)) return w2;
    }
  }
  return null;
}
