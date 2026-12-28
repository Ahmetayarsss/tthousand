// Kartlar ekranının mantığı (lib/kartlar/oturum.dart; tests/oturum.test.js'in karşılığı): Test ve Sınav kuralları.
// Çalıştır: TZ=Europe/Istanbul flutter test test/oturum_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/cekirdek/kelime.dart';
import 'package:thousand/cekirdek/srs.dart';
import 'package:thousand/kartlar/oturum.dart' as O;

import 'yardimci.dart';

void main() {
  final depo = KotaliDepo();
  final mem = depo.m;
  final groups = gruplariOku();
  final S = Srs(depo);
  S.setCatalog(Srs.catalogFromGroups(groups));
  // Anlam sayısı: TEK = her kelime tek anlamlı (anlamlardan bağımsız kurallar), ANLAM = gerçek veri.
  int TEK(String _) => 1;
  final BUL = <String, Kelime>{for (final g in groups) for (final d in g.items) d.k: d};
  int ANLAM(String k) => S.meanings(BUL[k]!).length;
  List<String> sirali(Iterable<String> l) => l.toList()..sort();
  void batch(List<String> ks) { mem['ox3000_exam_batch_v1'] = jsonEncode(ks); S.reload(); }

  setUp(() { S.reset(); mem.clear(); S.reload(); });

  test('test: listedeki kelimeler (20), karışık; ilerleme değişmez', () {
    final o = O.testKur(S, TEK);
    expect(O.kalan(o), 20);
    expect(sirali([o.cur!, ...o.kuyruk]), sirali(S.newList(20)));
    expect(O.sayac(o), '20 kaldı');
    O.testCevap(o, true);
    expect(O.kalan(o), 19);
    expect(S.inCycle(), 0);
  });

  test('test: bilemediğin sona döner, yönü aynı kalır; hepsi bilinince biter', () {
    final o = O.testKur(S, TEK), ilk = o.cur!, y = O.yonu(S, o, ilk);
    O.testCevap(o, false);
    expect(o.kuyruk.last, ilk);
    expect(O.yonu(S, o, ilk), y);
    var adim = 0;
    while (o.cur != null && adim++ < 100) { O.testCevap(o, true); }
    expect(o.cur, isNull);
    expect(O.oran(o), 1);
    expect(O.testSonu(o).buyuk, '20');
  });

  test('test: yeni kelime kalmadıysa 🎉', () {
    final o = O.Oturum('test');
    expect(O.testSonu(o).kucuk, 'yeni kelime kalmadı');
  });

  test('sınav: önce tekrarlar, sonra turun yenileri; %10 yazılı (yukarı yuvarlanır)', () {
    final eski = DateTime.now().millisecondsSinceEpoch - 3 * gunMs;
    final k = S.newList(3);
    for (final x in k) { S.answer(x, false, 'tr2en', eski); }
    final o = O.sinavKur(S, TEK);
    expect(o.tekrar, 3);
    expect(sirali(o.liste.sublist(0, 3)), sirali(k));
    expect(o.liste.length, 23);
    expect(o.yazili.length, 3);
    expect(O.sayac(o), 'Tekrar 1/3');
    expect(O.yonu(S, o, o.cur!), 'tr2en');
  });

  test('sınav: cevap kaydedilir, sayaçlar ve yanlışlar tutulur, yanlış aynı sınavda gelmez', () {
    final o = O.sinavKur(S, TEK), ilk = o.cur!, ikinci = o.liste[1];
    O.yonu(S, o, ilk);
    final r = O.sinavCevap(S, o, false);
    expect(r.yeniydi, true);
    expect(S.level(ilk), 1);
    expect(o.cur, ikinci);
    expect(o.ot.yanlis, [ilk]);
    expect(o.liste.sublist(o.i).contains(ilk), false);
    O.yonu(S, o, o.cur!);
    O.sinavCevap(S, o, true);
    expect([o.ot.nw, o.ot.nwOk], [2, 1]);
    expect(O.sayac(o), 'Yeni 3/20');
  });

  test('sınav sonu: oturum kaydı ve özet metni', () {
    final o = O.sinavKur(S, TEK);
    for (var i = 0; i < 4; i++) { O.yonu(S, o, o.cur!); O.sinavCevap(S, o, i % 2 == 0); }
    final s = O.sinavSonu(S, o);
    expect(s.buyuk, '2/4');
    expect(s.dugme, 'Sınava devam');
    expect(s.mesaj.startsWith('Yeni: 2/4'), true, reason: s.mesaj);
    expect(s.mesaj, contains('4 kelime çalışılanlara eklendi.'));
    final kayit = jsonDecode(mem[O.OTURUM_ANAHTARI]!) as List;
    expect(kayit.length, 1);
    expect([kayit[0]['n'], kayit[0]['ok'], kayit[0]['nw']], [4, 2, 4]);
  });

  test("sınav sonu: tur bitince 'Yeni liste'; cevapsız bırakılınca kayıt yok", () {
    final o = O.sinavKur(S, TEK);
    while (o.cur != null) { O.yonu(S, o, o.cur!); O.sinavCevap(S, o, true); }
    final s = O.sinavSonu(S, o);
    expect(s.tumu, true);
    expect(s.dugme, 'Yeni liste');
    expect(s.mesaj, contains('Bu listenin bütün kelimeleri bitti.'));
    mem.clear();
    S.reload();
    final bos = O.sinavKur(S, TEK), s2 = O.sinavSonu(S, bos);
    expect(s2.buyuk, '0');
    expect(mem[O.OTURUM_ANAHTARI], isNull);
  });

  test('deste: arkadaki kartlar sıradakiler', () {
    final o = O.sinavKur(S, TEK);
    expect(O.bak(o, 0), o.liste[0]);
    expect(O.bak(o, 3), o.liste[3]);
    final tt = O.testKur(S, TEK);
    expect(O.bak(tt, 2), tt.kuyruk[1]);
  });

  // ---- çok anlamlı kelimeler ----
  final COK = BUL.keys.firstWhere((k) => ANLAM(k) == 3), IKI = BUL.keys.firstWhere((k) => ANLAM(k) == 2);
  bool yanYana(List<String> l) {
    for (var j = 1; j < l.length; j++) { if (O.kartCoz(l[j]).k == O.kartCoz(l[j - 1]).k) return true; }
    return false;
  }

  test('anlam kartları yan yana gelmez (yalnız o kelime kaldıysa gelir), sıra rastgele', () {
    final kelimeler = [['$COK#0', '$COK#1', '$COK#2'], ['$IKI#0', '$IKI#1'], ['a'], ['b'], ['c']];
    final goruldu = <String>{};
    for (var i = 0; i < 200; i++) {
      final l = O.dagit(S, kelimeler.map(List.of).toList());
      expect(l.length, 8);
      expect(sirali(l), sirali(kelimeler.expand((x) => x)));
      expect(yanYana(l), false, reason: l.join(' '));
      goruldu.add(l.join(' '));
    }
    expect(goruldu.length, greaterThan(20), reason: 'sıra rastgele');
    expect(sirali(O.dagit(S, [['$IKI#0', '$IKI#1']])), ['$IKI#0', '$IKI#1']);
    S.setListSize(60);
    for (var i = 0; i < 20; i++) {
      batch([COK, IKI]);
      expect(yanYana(O.sinavKur(S, ANLAM).liste), false);
    }
    final tt = O.testKur(S, ANLAM);
    expect(yanYana([tt.cur!, ...tt.kuyruk]), false);
  });

  test('anlam kartları: her anlam ayrı kart, hep Türkçeden İngilizceye; test hepsini sorar', () {
    final c = O.kartCoz('$COK#2');
    expect([c.k, c.i], [COK, 2]);
    final c2 = O.kartCoz(COK);
    expect([c2.k, c2.i], [COK, null]);
    for (var i = 0; i < 50; i++) {
      final o = O.Oturum('sinav');
      expect(O.yonu(S, o, '$COK#1'), 'tr2en');
    }
    S.setListSize(5);
    final tt = O.testKur(S, ANLAM);
    final beklenen = S.newList(5).expand((k) => ANLAM(k) > 1 ? List.generate(ANLAM(k), (i) => '$k#$i') : [k]);
    expect(sirali([tt.cur!, ...tt.kuyruk]), sirali(beklenen));
  });

  test('sınav: çok anlamlı kelime turu — sayılar kelime başına, karar hepsi cevaplanınca', () {
    batch([COK, IKI]);
    final o = O.sinavKur(S, ANLAM);
    expect(o.liste.length, 5);
    expect(sirali(o.liste), sirali(['$COK#0', '$COK#1', '$COK#2', '$IKI#0', '$IKI#1']));
    final sira = List.of(o.liste), yanlisAnlam = '$COK#1';
    for (final id in sira) { O.yonu(S, o, id); O.sinavCevap(S, o, id != yanlisAnlam); }
    expect([o.ot.nw, o.ot.nwOk], [2, 1], reason: 'iki kelime, biri doğru');
    expect(o.ot.yanlis, [COK]);
    expect(S.level(COK), 1);
    expect(S.level(IKI), 2);
    expect(S.daily()['${S.today()}'], {'n': 2, 'ok': 1, 'nw': 2, 'k': 5});
  });

  test('sınav yarıda bırakıldı: cevaplanan anlamlar bir daha gelmez, kelime yeni kalır', () {
    batch([COK]);
    final o = O.sinavKur(S, ANLAM), ilk = o.cur!;
    O.yonu(S, o, ilk);
    final r = O.sinavCevap(S, o, true);
    expect(r.sonuc, isNull);
    expect([o.ot.nw, o.ot.rev], [0, 0]);
    expect(S.isNew(COK), true);
    final o2 = O.sinavKur(S, ANLAM);
    expect(o2.liste.length, 2);
    expect(o2.liste.contains(ilk), false);
  });

  test('sayaç ve sonuç kelime sayar: çok anlamlı kelimenin kartları bir kelime', () {
    batch([COK, IKI]);
    final o = O.sinavKur(S, ANLAM);
    expect(o.liste.length, 5);
    expect(O.sayac(o), 'Yeni 1/2');
    final ilk = O.kartCoz(o.cur!).k;
    var i = 0;
    while (o.cur != null && O.kartCoz(o.cur!).k == ilk && i++ < 5) { O.yonu(S, o, o.cur!); O.sinavCevap(S, o, true); }
    expect(O.sayac(o), 'Yeni 2/2', reason: 'ilk kelimenin bütün anlamlarından sonra ikinci kelime');
    final t2 = O.testKur(S, ANLAM);
    expect(t2.toplam, greaterThan(20));
    expect(O.sayac(t2), '20 kaldı');
    var adim = 0;
    while (t2.cur != null && adim++ < 200) { O.testCevap(t2, true); }
    expect(O.testSonu(t2).buyuk, '20');
  });

  test('yarım tur bitirilince: kayıt yok ama cevapların kaydedildiği söylenir', () {
    batch([COK]);
    final o = O.sinavKur(S, ANLAM);
    O.yonu(S, o, o.cur!); O.sinavCevap(S, o, true);
    final r = O.sinavSonu(S, o);
    expect(r.n, 0);
    expect(r.mesaj, contains('Cevapların kaydedildi'));
    expect(mem[O.OTURUM_ANAHTARI], isNull);
  });

  test('başka karşılık: aynı Türkçe anlamın başka kelimesi yazıldı mı', () {
    final dz = O.esAnlamDizini(S, groups);
    expect(O.baskaKarsilik(dz, 'rota', 'course', 'Route'), 'route');
    expect(O.baskaKarsilik(dz, 'rota', 'course', 'course'), isNull, reason: 'doğru cevap başka değil');
    expect(O.baskaKarsilik(dz, 'rota', 'course', 'apple'), isNull);
    expect(O.baskaKarsilik(dz, 'futbol', 'football', 'soccer'), 'soccer');
    expect(O.baskaKarsilik(dz, 'rota', 'course', ''), isNull);
  });

  test('yazarak onayla (bilgisayar): Test ve Sınavda bütün kartlar yazılı, hep Türkçeden İngilizceye', () {
    final S = Srs(KotaliDepo())..setCatalog(Srs.catalogFromGroups(gruplariOku()));
    for (final o in [O.testKur(S, (_) => 1, hepsiYazili: true), O.sinavKur(S, (_) => 1, hepsiYazili: true)]) {
      final kartlar = o.mod == 'test' ? [o.cur!, ...o.kuyruk] : o.liste;
      expect(kartlar, isNotEmpty);
      for (final k in kartlar) {
        expect(O.yaziliMi(o, k), true);
        expect(O.yonu(S, o, k), 'tr2en');
      }
      expect(O.yaziliMi(o, null), false);
    }
    final t = O.testKur(S, (_) => 1);
    expect(O.yaziliMi(t, t.cur), false, reason: 'telefonda Test yazısız kalır');
  });
}
