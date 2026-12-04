// İlerleme ve İstatistikler hesapları (lib/ilerleme/veri.dart; tests/ilerleme.test.js'in karşılığı).
// Çalıştır: TZ=Europe/Istanbul flutter test test/ilerleme_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/cekirdek/cekirdek.dart';
import 'package:thousand/cekirdek/srs.dart';
import 'package:thousand/ilerleme/veri.dart';

import 'yardimci.dart';

void main() {
  final depo = KotaliDepo();
  final gruplar = gruplariOku();
  cekirdekBagla(depo, gruplar);
  final S = SRS;
  final simdi = DateTime.now().millisecondsSinceEpoch;
  int once(int g) => simdi - g * gunMs;
  String yeni() => S.newList(1)[0];

  setUp(() { S.reset(); depo.m.clear(); });

  test('seviyeler ve kısımlar: başta hepsi yeni', () {
    expect(seviyeler(S, gruplar).map((x) => [x.lv, x.total, x.mature]).toList(),
        [['A1', 900, 0], ['A2', 800, 0], ['B1', 700, 0], ['B2', 600, 0]]);
    final k = kisimlar(S, gruplar);
    expect(k.length, 30);
    expect([k[0].no, k[0].c.fresh, k[0].durum], [1, 100, '']);
  });

  test('kısım durumu: çalışılan var → açık', () {
    S.answer(yeni(), true, 'en2tr', once(0));
    expect(kisimlar(S, gruplar)[0].durum, 'acik');
  });

  test('son sınavlar: en yeni üstte, yüzde ve renk sınıfı', () {
    final s = sonSinavlar([
      {'t': once(1), 'n': 10, 'ok': 9, 'rev': 4, 'revOk': 4, 'nw': 6, 'nwOk': 5},
      {'t': once(0), 'n': 4, 'ok': 2, 'nw': 4, 'nwOk': 2},
    ]);
    expect([s[0].yuzde, s[0].sinif, s[1].yuzde, s[1].sinif], [50, 'dusuk', 90, 'iyi']);
    expect(s[1].ayrinti.endsWith('Tekrar 4/4 · Yeni 5/6'), true, reason: s[1].ayrinti);
    expect(sonSinavlar(null), isEmpty);
  });

  test('seri: art arda günler; bugün çalışılmadıysa dünden sayılır', () {
    for (final g in [3, 2, 1]) { S.answer(yeni(), true, 'en2tr', once(g)); }
    S.answer(yeni(), true, 'en2tr', once(6));
    var r = seriler(S);
    expect([r.simdi, r.enUzun, r.bugun], [3, 3, false]);
    S.answer(yeni(), true, 'en2tr', once(0));
    r = seriler(S);
    expect([r.simdi, r.enUzun, r.bugun], [4, 4, true]);
  });

  test('tahmini bitiş: ilk gün o günün kartları ortalama', () {
    expect(bitisTahmini(S).yok, true);
    for (var i = 0; i < 14; i++) { S.answer(yeni(), true, 'en2tr', once(0)); }
    final b = bitisTahmini(S);
    expect(b.ort, 14);
    expect(b.kalan, 14 * 2 + 2986 * 3);
    expect(b.gun, (b.kalan / 14).ceil());
  });

  test('tahmini bitiş: ortalama ilk günden bugüne (çalışılmayan gün 0, bugün çalışılmadıysa dünkü)', () {
    for (var i = 0; i < 10; i++) { S.answer(yeni(), true, 'en2tr', once(3)); }
    expect(bitisTahmini(S).ort, 10 / 3);
    for (var i = 0; i < 30; i++) { S.answer(yeni(), true, 'en2tr', once(0)); }
    expect(bitisTahmini(S).ort, 10);
  });

  test('tahmini bitiş: yanlışlar kalan kartı artırır, kutu süreleri en erken tarihi belirler', () {
    final k = S.newList(4);
    S.answer(k[0], true, 'en2tr', once(0)); S.answer(k[1], false, 'en2tr', once(0));
    final b = bitisTahmini(S);
    expect(b.kalan, greaterThan(2 + 3 + 2998 * 3));
    for (var i = 0; i < 3000; i++) { S.answer(S.catalogKey(i)!, true, 'en2tr', once(0)); }
    expect(bitisTahmini(S).gun, greaterThanOrEqualTo(10));
  });

  test('tahmini bitiş: hepsi olgunsa bitti; çok anlamlıda her anlam bir kart', () {
    final R = {for (var i = 0; i < 3000; i++) S.catalogKey(i)!: {'b': 4, 'n': 3, 'l': 0, 'f': 0, 'due': S.today() + 7}};
    depo.setItem(Srs.KEY, jsonEncode(R)); S.reload();
    expect(bitisTahmini(S).bitti, true);
    S.reset();
    final k = yeni();
    expect(S.answerMeaning(k, 0, true, 2), isNull);
    S.answerMeaning(k, 1, true, 2);
    final g = S.daily()['${S.today()}'] as Map;
    expect([g['k'], g['n']], [2, 1]);
    expect(bitisTahmini(S, (x) => x == k ? 2 : 1).ort, 2);
  });

  test('kutucuklar: toplam cevap ve doğruluk', () {
    S.answer(yeni(), true, 'en2tr', once(0));
    S.answer(yeni(), false, 'en2tr', once(0));
    final k = kutucuklar(S);
    expect(k[0].sublist(0, 2), ['Toplam cevap', '2']);
    expect(k[1].sublist(0, 2), ['Doğruluk', '%50']);
    final s30 = son30(S);
    expect(s30.length, 30);
    final x = s30[29];
    expect([x.d, x.n, x.ok, x.bad, x.nw], [S.today(), 2, 1, 1, 2]);
  });

  test('kutu dağılımı, 7 gün, en çok yanlış', () {
    final l = S.newList(3), a = l[0], b = l[1], c = l[2];
    S.answer(a, false, 'tr2en', once(3));
    S.answer(b, true, 'en2tr', once(0));
    S.answer(c, false, 'en2tr', once(0)); S.answer(c, false, 'en2tr', once(0));
    final kay = kayitlar(S, ANAHTARLA);
    expect(kutuDagilimi(kay), [2, 1, 0, 0]);
    expect(yediGun(S, kay).map((x) => x.n).toList(), [1, 1, 0, 1, 0, 0, 0]);
    expect(enCokYanlis(kay).map((r) => r.k).toList(), [c, a]);
  });

  test('eksen: 1/2/5 adımları', () {
    List<double> e(num v) { final x = eksen(v, 4); return [x.step, x.max]; }
    expect(e(0), [1, 1]);
    expect(e(37), [10, 40]);
    expect(e(130), [50, 150]);
  });

  test('gün adları', () {
    expect(gunAdi(S, 0, S.today()), 'Bugün');
    expect(gunAdi(S, 1, S.today() + 1), 'Yarın');
    expect(['Paz', 'Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt'], contains(gunAdi(S, 3, S.today() + 3)));
  });
}
