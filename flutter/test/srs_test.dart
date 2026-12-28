// srs.dart kurallarının testi (tests/srs.test.js'in karşılığı). Çalıştır: TZ=Europe/Istanbul flutter test test/srs_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/cekirdek/kelime.dart';
import 'package:thousand/cekirdek/log.dart';
import 'package:thousand/cekirdek/srs.dart';

import 'yardimci.dart';

class SahteLog extends OxLog {
  final void Function(String, Object?) ekle;
  final bool Function() yer;
  SahteLog(super.depo, this.ekle, this.yer);
  @override
  void add(String type, [Object? data]) => ekle(type, data);
  @override
  bool yerAc() => yer();
}

void main() {
  final depo = KotaliDepo();
  final mem = depo.m;
  final groups = gruplariOku();
  final S = Srs(depo);
  S.setCatalog(Srs.catalogFromGroups(groups));

  const D = gunMs;
  final t0 = DateTime.utc(2026, 1, 10, 12).millisecondsSinceEpoch;   // gün ortası
  int at(int d) => t0 + d * D;
  int simdi() => DateTime.now().millisecondsSinceEpoch;
  final k1 = Srs.key(1, groups[0].items[0].w), k2 = Srs.key(1, groups[0].items[1].w);
  Map<String, dynamic> json(String k) => jsonDecode(mem[k]!) as Map<String, dynamic>;
  List<int> say(Sayilar c) => [c.mature, c.learning, c.fresh, c.total];

  setUp(S.reset);

  test('katalog: 3000 benzersiz anahtar', () {
    final ks = Srs.catalogFromGroups(gruplariOku()).map((x) => x.k).toList();
    expect(ks.length, 3000);
    expect(ks.toSet().length, 3000);
  });

  test('başta her şey yeni, döngü 0, liste 100', () {
    expect(S.inCycle(), 0);
    expect(S.newList(100).length, 100);
    expect(S.newList(100)[0], k1);
    expect(S.dueList(at(0)), isEmpty);
  });

  test('yeni doğru → kutu 2, 3 gün sonra vade', () {
    final r = S.answer(k1, true, 'en2tr', at(0));
    expect([r.from, r.to], [0, 2]);
    expect(S.isNew(k1), false);
    expect(S.isDue(k1, at(2)), false);
    expect(S.isDue(k1, at(3)), true);
  });

  test('yeni yanlış → kutu 1, ertesi gün vade, yön kilitli', () {
    S.answer(k1, false, 'tr2en', at(0));
    expect(S.level(k1), 1);
    expect(S.dirOf(k1), 'tr2en');
    expect(S.isDue(k1, at(1)), true);
  });

  test('cevaplanan listeden düşer, alttan sıradaki gelir', () {
    final before = S.newList(100);
    S.answer(k1, true, null, at(0));
    final after = S.newList(100);
    expect(after.length, 100);
    expect(after[0], k2);
    expect(after[99], S.newList(101)[99]);
    expect(!after.contains(k1) && before.contains(k1), true);
    expect(S.inCycle(), 1);
  });

  test("kutu yolculuğu 1→2→3→olgun 4→5→6→7 (7'de kalır), aralıklar 1/3/7/7/14/30/60", () {
    S.answer(k1, false, null, at(0));
    var d = 1;
    for (final (to, iv) in [(2, 3), (3, 7), (4, 7), (5, 14), (6, 30), (7, 60), (7, 60)]) {
      final r = S.answer(k1, true, null, at(d));
      expect([r.to, r.due - S.today(at(d))], [to, iv]);
      d += iv;
    }
    expect(Srs.BMAX, 7);
  });

  test("yanlış → bir kutu aşağı (olgun 4–7 → 2, 1'de 1 kalır)", () {
    S.answer(k1, true, null, at(0));
    S.answer(k1, true, null, at(3));
    S.answer(k1, true, null, at(10));
    var r = S.answer(k1, false, null, at(17));
    expect([r.to, r.due - S.today(at(17))], [2, 3]);
    expect(S.answer(k1, false, null, at(20)).to, 1);
    expect(S.answer(k1, false, null, at(21)).to, 1);
    S.answer(k2, true, null, at(0));
    S.answer(k2, true, null, at(3));
    expect(S.answer(k2, false, null, at(10)).to, 2);
    final k3 = S.newList(1)[0];
    for (final d in [0, 3, 10, 17, 31, 61]) { S.answer(k3, true, null, at(d)); }
    expect(S.level(k3), 7);
    r = S.answer(k3, false, null, at(121));
    expect([r.from, r.to, r.due - S.today(at(121))], [7, 2, 3]);
  });

  test('doğru cevap yön kilidini kaldırır', () {
    S.answer(k1, false, 'tr2en', at(0));
    S.answer(k1, true, 'tr2en', at(1));
    expect(S.dirOf(k1), isNull);
  });

  test('sınav sırası: yüksek kutu önce, eşitse en çok geciken', () {
    final l = S.newList(3), a = l[0], b = l[1], c = l[2];
    S.answer(a, false, null, at(0));
    S.answer(b, true, null, at(0));
    S.answer(c, false, null, at(2));
    expect(S.dueList(at(5)), [b, a, c]);
    expect(S.dueList(at(1)), [a]);
  });

  test('sınav kuyruğu: tekrarlar kutu yüksekten düşüğe, sonra turun yenileri', () {
    final ks = S.newList(6);
    S.answer(ks[0], false, null, at(0));
    S.answer(ks[1], false, null, at(0));
    S.answer(ks[2], true, null, at(0));
    S.answer(ks[3], true, null, at(0)); S.answer(ks[3], true, null, at(3));
    final q = S.examQueue(at(30));
    expect(q.reviews.length, 4);
    expect(q.reviews.map(S.level).toList(), [3, 2, 1, 1]);
    expect(q.reviews.sublist(2).toSet(), {ks[0], ks[1]});
    expect(q.news.length, 20);
    expect(q.news.toSet(), S.newList(20).toSet());
  });

  test('sınav kuyruğu: olgun 5–7 de gelir, seviye yüksekten düşüğe', () {
    void up(String k, int b) {
      var r = S.answer(k, b > 1, null, at(0));
      while (r.to < b) { r = S.answer(k, true, null, at(r.due - S.today(at(0)))); }
    }
    final ks = S.newList(10), lv = [5, 1, 7, 3, 6, 2, 4, 7, 5, 6];
    for (var i = 0; i < ks.length; i++) { up(ks[i], lv[i]); }
    final q = S.examQueue(at(200));
    expect(q.reviews.map(S.level).toList(), [7, 7, 6, 6, 5, 5, 4, 3, 2, 1]);
    expect(q.reviews.toSet(), ks.toSet());
    expect(S.examQueue(at(60)).reviews.map(S.level).toList(), [5, 5, 4, 3, 2, 1]);
  });

  test('aynı kutudaki tekrarlar karışık gelir', () {
    final ks = S.newList(8);
    for (final k in ks) { S.answer(k, false, null, at(0)); }
    final seen = <String>{};
    for (var i = 0; i < 40; i++) { seen.add(S.examQueue(at(5)).reviews.join(',')); }
    expect(seen.length, greaterThan(1));
  });

  test('tur: yarıda bırakılınca kalanlarla sürer, bitince yeni tur kurulur', () {
    S.setListSize(10);
    final first = S.examQueue(at(0)).news;
    expect(first.length, 10);
    for (final k in first.sublist(0, 4)) { S.answer(k, true, null, at(0)); }
    final again = S.examQueue(at(0)).news;
    expect(again.toSet(), first.sublist(4).toSet());
    for (final k in again) { S.answer(k, true, null, at(0)); }
    final next = S.examQueue(at(0)).news;
    expect(next.toSet(), S.newList(10).toSet());
    expect(next.every((k) => !first.contains(k)), true);
    S.setListSize(100);
  });

  test('liste sayısı ayarı: sınırlar, varsayılan 20, değişince tur sıfırlanır', () {
    depo.removeItem(Srs.SETK);
    expect(S.listSize(), 20);
    expect(S.examQueue(at(0)).news.length, 20);
    expect(S.setListSize(30), 30);
    expect(S.topLevel(), 'A1');
    expect(S.examQueue(at(0)).news.length, 30);
    S.setListSize(12);
    expect(S.examQueue(at(0)).news.length, 12);
    expect(S.setListSize(1), Srs.LMIN);
    expect(S.setListSize(9999), Srs.LMAX);
    S.setListSize(100);
  });

  test("liste sayısı: elle 100 seçmiş kullanıcı 100'de kalır (varsayılan değişse de)", () {
    depo.setItem(Srs.SETK, jsonEncode({'listN': 100, 'loop': true}));
    expect(S.listSize(), 100);
    expect(S.examQueue(at(0)).news.length, 100);
  });

  test('geliştirici: gün kaydırma vadeyi öne çeker', () {
    S.answer(k1, false, null);
    expect(S.isDue(k1), false);
    S.setDev(on: true, off: 1);
    expect(S.isDue(k1), true);
    expect(S.today(), S.today(simdi()) + 1);
    S.setDev(on: false, off: 0);
  });

  test('geliştirici: mod kapalıyken gün kaydırma yok sayılır, açılınca geri gelir', () {
    bool near(int a, int b) => (a - b).abs() < 1000;
    List<Object> dev() { final d = S.dev(); return [d.on, d.off]; }
    S.answer(k1, false, null);
    depo.setItem(Srs.DEVK, jsonEncode({'off': 3, 'noCheat': true}));
    expect(dev(), [false, 0]);
    expect(near(S.now(), simdi()), true);
    expect(S.today(), S.today(simdi()));
    expect(S.isDue(k1), false);
    S.setDev(on: true);
    expect(dev(), [true, 3]);
    expect(near(S.now(), simdi() + 3 * D), true);
    expect(S.isDue(k1), true);
    S.setDev(on: false);
    expect(dev(), [false, 0]);
    expect(near(S.now(), simdi()), true);
    expect(json(Srs.DEVK), {'on': false, 'off': 3});
    S.setDev(on: true);
    expect(dev(), [true, 3]);
    S.setDev(on: false, off: 0);
  });

  test('günlük özet: cevap, doğru ve yeni sayıları', () {
    S.answer(k1, true, null, at(0));
    S.answer(k2, false, null, at(0));
    S.answer(k1, true, null, at(3));
    final d = S.daily();
    expect(d['${S.today(at(0))}'], {'n': 2, 'ok': 1, 'nw': 2, 'k': 2});
    expect(d['${S.today(at(3))}'], {'n': 1, 'ok': 1, 'nw': 0, 'k': 1});
  });

  test('gün değişimi yerel gece 00:00', () {
    int L(int y, int a, int g, int s, int d, [int sn = 0]) => DateTime(y, a, g, s, d, sn).millisecondsSinceEpoch;
    S.answer(k1, false, null, L(2026, 1, 10, 23, 59));
    expect(S.isDue(k1, L(2026, 1, 10, 23, 59, 59)), false);
    expect(S.isDue(k1, L(2026, 1, 11, 0, 0, 1)), true);
  });

  test('seviye etiketi: listede bir üst seviyeden tek kelime girince değişir', () {
    expect(S.topLevel(), 'A1');
    final a1 = Srs.catalogFromGroups(groups).where((x) => x.lv == 'A1').map((x) => x.k).toList();
    for (final k in a1.sublist(0, a1.length - 100)) { S.answer(k, true, null, at(0)); }
    expect(S.topLevel(), 'A1');
    S.answer(a1[a1.length - 100], true, null, at(0));
    expect(S.topLevel(), 'A2');
  });

  test('kısım sayaçları: olgun · öğreniliyor · yeni', () {
    final ks = S.newList(3);
    S.answer(ks[0], false, null, at(0));
    S.answer(ks[1], true, null, at(0)); S.answer(ks[1], true, null, at(3)); S.answer(ks[1], true, null, at(10));
    expect(say(S.groupCounts(0)), [1, 1, 98, 100]);
    expect(say(S.groupCounts(1)), [0, 0, 100, 100]);
    expect(S.totals().fresh, 2998);
    for (final d in [17, 31, 61]) { S.answer(ks[1], true, null, at(d)); }
    expect(S.level(ks[1]), 7);
    expect(say(S.groupCounts(0)), [1, 1, 98, 100]);
    expect(S.totals().mature, 1);
  });

  test('veri kalıcı (yeniden yükleme sonrası aynı)', () {
    S.answer(k1, true, null, at(0));
    S.reload();
    expect(S.level(k1), 2);
  });

  test('sonraki vade günü', () {
    expect(S.nextDue(at(0)), isNull);
    S.answer(k1, true, null, at(0));
    expect(S.nextDue(at(0)), 3);
  });

  Kelime W(String w) {
    for (final g in groups) { for (final it in g.items) { if (it.w == w) return it; } }
    throw StateError(w);
  }
  YaziliSonuc C(String w, String dir, List<String> ins) => Srs.checkTyped(W(w), dir, ins);

  test('yazılı: kutu sayısı = anlam sayısı, parantezli not kutu açmaz', () {
    expect(Srs.answerSlots(W('live'), 'en2tr').length, 2);
    expect(Srs.answerSlots(W('course'), 'en2tr').length, 3);
    expect(Srs.answerSlots(W('reason'), 'en2tr').length, 1);
    expect(Srs.answerSlots(W('to'), 'en2tr').length, 1);
    expect(Srs.answerSlots(W('live'), 'tr2en').length, 1);
  });

  test('yazılı: harf büyüklüğü, noktalama, Türkçe harf farkı önemsiz', () {
    expect(C('winter', 'en2tr', ['KIŞ']).ok, true);
    expect(C('winter', 'en2tr', ['kis']).ok, true);
    expect(C('winter', 'en2tr', ['  Kış. ']).ok, true);
    expect(C('boring', 'tr2en', ['Boring!']).ok, true);
    expect(C('winter', 'en2tr', ['kiş yaz']).ok, false);
  });

  test('yazılı: çok anlamlıda her anlam ayrı kutu, sıra serbest', () {
    expect(C('live', 'en2tr', ['yaşamak', 'canlı']).ok, true);
    expect(C('live', 'en2tr', ['canli', 'yasamak']).ok, true);
    final r = C('live', 'en2tr', ['yaşamak', '']);
    expect(r.ok, false); expect(r.marks, [true, false]);
    expect(C('live', 'en2tr', ['yaşamak', 'yaşamak']).ok, false);
  });

  test('yazılı: eş anlamlılardan biri yeterli, ikisi birlikte de olur', () {
    expect(C('reason', 'en2tr', ['sebep']).ok, true);
    expect(C('reason', 'en2tr', ['neden']).ok, true);
    expect(C('reason', 'en2tr', ['neden, sebep']).ok, true);
    expect(C('reason', 'en2tr', ['neden, araba']).ok, false);
    expect(C('paint', 'en2tr', ['resim yapmak', 'boya']).ok, true);
    expect(C('grandparent', 'en2tr', ['büyükbaba']).ok, true);
  });

  test('yazılı: parantez ve tire yazılmasa da olur', () {
    expect(C('he', 'en2tr', ['o']).ok, true);
    expect(C('he', 'en2tr', ['o (erkek)']).ok, true);
    expect(C('from', 'en2tr', ['dan']).ok, true);
    expect(C("o'clock", 'tr2en', ['oclock']).ok, true);
    expect(C('a, an', 'tr2en', ['an']).ok, true);
    expect(C('ice cream', 'tr2en', ['Ice-cream']).ok, true);
    expect(C('last (final)', 'tr2en', ['last']).ok, true);
  });

  test('yazılı: başka kelimenin karşılığı ve yazım hatası kabul edilmez', () {
    expect(C('sick', 'tr2en', ['ill']).ok, false);
    expect(C('receive', 'tr2en', ['recieve']).ok, false);
    expect(C('winter', 'en2tr', ['kışş']).ok, false);
  });

  // ---- Hafıza dolu (kota): ilerleme sessizce kaybolmamalı ----
  test('hafıza dolu, kullanım kaydı var → kayıt kısaltılır, cevap yine kaydedilir', () {
    mem['ox3000_log_v1'] = 'x' * 4000;
    var acildi = 0;
    S.log = SahteLog(depo, (_, _) {}, () { acildi++; mem['ox3000_log_v1'] = '[]'; return true; });
    final dolu = mem.values.fold<int>(0, (t, v) => t + v.length);
    depo.sinir = dolu + 30;
    try {
      S.answer(k1, true, 'en2tr', at(0));
      S.reload();
      expect(acildi, 1, reason: 'yer açılmalıydı');
      expect(S.level(k1), 2, reason: 'cevap kaydedilmiş olmalı');
      expect(S.sonKayitHatasi, isNull);
    } finally { depo.sinir = null; S.log = null; mem.remove('ox3000_log_v1'); }
  });

  test('hafıza dolu, açılacak yer yok → hata kaydedilir ve görünür (sessiz değil)', () {
    final olaylar = <(String, Object?)>[];
    var uyari = 0;
    S.log = SahteLog(depo, (t, d) => olaylar.add((t, d)), () => false);
    S.kayitUyarisi = () => uyari++;
    depo.sinir = 10;
    try {
      expect(S.yaz(Srs.KEY, '{"a":1}'), false);
      expect(S.sonKayitHatasi, isNotNull, reason: 'son hata tutulmalı');
      expect(olaylar.any((o) => o.$1 == 'hata' && (o.$2 as Map)['f'] == 'kayit'), true, reason: 'kayda düşmeli');
      expect(uyari, 1, reason: 'kullanıcıya uyarı');
    } finally { depo.sinir = null; S.log = null; S.kayitUyarisi = null; }
  });

  // ---- çok anlamlı kelimeler ----
  final item = Kelime(w: 'course', tr: 'kurs; rota; yemek servisi');
  final kc = k1;
  int kutu() => S.level(kc);
  List<int> bekleyen() => S.pendingMeanings(kc, 3);
  void kayitKoy(Map<String, dynamic> r) { depo.setItem(Srs.KEY, jsonEncode({kc: r})); S.reload(); }

  test("anlamlar: ';' ile; yalnız parantezden oluşan not anlam değil", () {
    expect(S.meanings(item), ['kurs', 'rota', 'yemek servisi']);
    expect(S.meanings(Kelime(w: 'to', tr: '-e, -a; (mastar eki)')), ['-e, -a']);
    expect(S.meanings(Kelime(w: 'apple', tr: 'elma')), ['elma']);
  });

  test('hepsi cevaplanmadan kutu değişmez; hepsi doğru → üst kutu, günlük sayı bir, kart üç', () {
    expect(bekleyen(), [0, 1, 2]);
    expect(S.answerMeaning(kc, 0, true, 3, at(0)), isNull);
    expect(S.isNew(kc), true, reason: 'karar yokken kelime hâlâ yeni');
    expect(bekleyen(), [1, 2]);
    expect(S.answerMeaning(kc, 2, true, 3, at(0)), isNull);
    final r = S.answerMeaning(kc, 1, true, 3, at(0))!;
    expect([r.from, r.to, r.yanlis], [0, 2, <int>[]]);
    expect(S.daily()['${S.today(at(0))}'], {'n': 1, 'ok': 1, 'nw': 1, 'k': 3});
    expect(bekleyen(), [0, 1, 2]);
  });

  test("kullanıcının örneği: kutu 3'te rota yanlış → 2; doğrular 4'e park; 2 ve 3'te yalnız rota; 4'te üçü", () {
    final g = S.today(at(0));
    kayitKoy({'b': 3, 'n': 2, 'l': 0, 'f': g, 'due': g, 'a': g});
    S.answerMeaning(kc, 0, true, 3, at(0)); S.answerMeaning(kc, 1, false, 3, at(0));
    final r = S.answerMeaning(kc, 2, true, 3, at(0))!;
    expect([r.from, r.to, r.yanlis], [3, 2, [1]]);
    expect(bekleyen(), [1], reason: 'kutu 2: yalnız rota');
    expect(S.answerMeaning(kc, 1, true, 3, at(3))!.to, 3);
    expect(bekleyen(), [1], reason: "kutu 3: hâlâ yalnız rota (doğrular 4'te bekliyor)");
    expect(S.answerMeaning(kc, 1, true, 3, at(10))!.to, 4);
    expect(bekleyen(), [0, 1, 2], reason: 'kutu 4: üçü birden');
    expect((json(Srs.KEY)[kc] as Map).containsKey('pk'), false);
  });

  test('yanlış sürdükçe kelime çıkamaz; park edilenler yerinde kalır', () {
    kayitKoy({'b': 5, 'n': 4, 'l': 0, 'f': 0, 'due': S.today(at(0)), 'a': 0});
    S.answerMeaning(kc, 0, true, 3, at(0)); S.answerMeaning(kc, 1, false, 3, at(0)); S.answerMeaning(kc, 2, false, 3, at(0));
    expect(kutu(), 2, reason: 'olgunda yanlış → 2');
    expect(bekleyen(), [1, 2]);
    S.answerMeaning(kc, 1, true, 3, at(1));
    expect(S.answerMeaning(kc, 2, false, 3, at(1))!.to, 1, reason: 'biri yanlış → yine iner');
    expect(bekleyen(), [2], reason: "rota doğru bilindi: kurs gibi park (kutu 3'e)");
    expect((json(Srs.KEY)[kc] as Map)['pk'], {'0': 6, '1': 3});
  });

  test('yarım kalan tur saklanır; tekrar sorulmaz; sıfırlama siler', () {
    S.answerMeaning(kc, 1, false, 3, at(0));
    S.reload();
    expect(bekleyen(), [0, 2]);
    expect(S.isNew(kc), true, reason: 'karar yok: kayıt açılmadı');
    S.reset();
    expect(bekleyen(), [0, 1, 2]);
  });

  test('eski kayıt (pk yok) geçerli: kutusu ve tarihi değişmeden bütün anlamlar sorulur', () {
    final r = {'b': 6, 'n': 5, 'l': 1, 'f': 1, 'due': 99999, 'a': 2};
    kayitKoy(r);
    expect(bekleyen(), [0, 1, 2]);
    expect(json(Srs.KEY)[kc], r);
  });

  test('sona alınan gruplar: yeni kelimeleri seviyelerinin sonunda gelir', () {
    final gruplar = gruplariOku(), S = Srs(KotaliDepo())..setCatalog(Srs.catalogFromGroups(gruplariOku()));
    final once = S.newList();
    S.examQueue();   // eski sırayla tur kuruldu
    S.sonaAl(const [1, 2, 3]);
    final l = S.newList();
    int no(String k) => int.parse(k.split('|').first);
    expect(l.length, once.length);
    expect(l.toSet(), once.toSet());
    expect(no(l.first), 4);
    expect(l.take(600).every((k) => no(k) >= 4 && no(k) <= 9), true);
    expect(l.sublist(600, 900).map(no).toSet(), {1, 2, 3});
    expect(no(l[900]), 10);
    expect(gruplar[8].level, 'A1');
    expect(S.newList(700).sublist(600), l.sublist(600, 700), reason: 'sınırlı istek de aynı sırada');
    expect(S.examQueue().news.every((k) => no(k) == 4), true, reason: 'sınavın yeni turu da 4. gruptan');
    S.answer(l.first, true, 'en2tr');
    expect(S.newList(1), [l[1]]);
    S.sonaAl(const []);
    expect(S.newList(3), once.take(3));
  });
}
