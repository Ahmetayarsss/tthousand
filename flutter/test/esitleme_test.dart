// İki cihazın aynı hesapta eşitlenmesi (lib/hesap/birlestir.dart ve hesap.dart → esitle, ilerlemeyiSifirla) ve
// yüzde yüz köprüsünün gün kaydı (lib/kopru/kopru.dart). Sahte sunucu: iki cihaz aynı yedeği paylaşır.
// Çalıştır: TZ=Europe/Istanbul flutter test test/esitleme_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/cekirdek/cekirdek.dart';
import 'package:thousand/cekirdek/deneme.dart';
import 'package:thousand/cekirdek/depo.dart';
import 'package:thousand/cekirdek/log.dart';
import 'package:thousand/cekirdek/srs.dart';
import 'package:thousand/hesap/birlestir.dart';
import 'package:thousand/hesap/hesap.dart' as H;
import 'package:thousand/kopru/kopru.dart';
import 'package:thousand/kopru/sure.dart';

import 'yardimci.dart';

/// Ortak sunucu: tek hesap, bağlı girişler. Bağlı olmayan giriş profil_yok alır (cihaz_bagla ile bağlanır).
class Bulut {
  dynamic yedek;
  final Set<String> bagli = {};
  final List<String> cagri = [];
  int pushSayisi = 0;

  H.Getir cihaz(String kim) => (String url, Map<String, String> _, String govde) async {
        final body = jsonDecode(govde.isEmpty ? '{}' : govde) as Map<String, dynamic>;
        final fn = url.split('/rpc/').last;
        cagri.add('$kim:$fn');
        H.HttpCevap cevap(Object? o, [int st = 200]) => H.HttpCevap(st, o == null ? '' : jsonEncode(o));
        if (fn == 'cihaz_bagla') { bagli.add(kim); return cevap({'ok': true, 'nick': 'T', 'code': 'AB12CD'}); }
        if (fn == 'get_backup') return cevap(bagli.contains(kim) ? yedek : null);
        if (!bagli.contains(kim)) return cevap({'code': 'P0001', 'message': 'profil_yok'}, 400);
        if (fn == 'push_backup') { yedek = jsonDecode(jsonEncode(body['p'])); pushSayisi++; }
        return cevap(null);
      };
}

class Cihaz {
  final Map<String, String> ls;
  late final Srs srs;
  late final H.HesapIsleri A;
  int degisti = 0;
  Cihaz(Bulut b, String kim, [Map<String, String> ek = const {}])
      : ls = {
          'ox3000_hesap_v1': jsonEncode({'nick': 'T', 'code': 'AB12CD', 'recovery': 'ABCD-EFGH-JKLM'}),
          'ox3000_oturum_v1': jsonEncode({'at': 'tok', 'rt': 'r', 'exp': DateTime.now().millisecondsSinceEpoch + 3600000, 'uid': kim}),
          ...ek,
        } {
    final depo = BellekDepo(ls);
    final log = OxLog(depo, zamanla: (f, ms) => 0, iptal: (_) {});
    srs = Srs(depo)..log = log;
    A = H.HesapIsleri(depo: depo, fetch: b.cihaz(kim), SRS: srs, L: log, zamanla: (f, ms) => 0, iptal: (_) {})
      ..veriDegisti = () => degisti++;
  }
  Map<String, dynamic> j(String k) => ls[k] == null ? {} : jsonDecode(ls[k]!) as Map<String, dynamic>;
}

void main() {
  group('birlestir', () {
    test('kelime: en son cevaplanan kazanır; eşit günde cevabı çok olan', () {
      final y = {SRSK: {'1|a': {'b': 3, 'a': 10, 'n': 2, 'l': 0}, '1|b': {'b': 2, 'a': 12, 'n': 1, 'l': 0}, '1|c': {'b': 1, 'a': 5, 'n': 0, 'l': 1}}};
      final u = {SRSK: {'1|a': {'b': 4, 'a': 11, 'n': 3, 'l': 0}, '1|b': {'b': 1, 'a': 9, 'n': 0, 'l': 1}, '1|c': {'b': 2, 'a': 5, 'n': 1, 'l': 1}, '1|d': {'b': 2, 'a': 3, 'n': 1, 'l': 0}}};
      final s = birlestir(y, 0, u, 0).keys[SRSK] as Map;
      expect(s['1|a']['b'], 4, reason: 'uzak daha yeni');
      expect(s['1|b']['b'], 2, reason: 'yerel daha yeni');
      expect(s['1|c']['b'], 2, reason: 'aynı gün: cevabı çok olan');
      expect(s['1|d']['b'], 2, reason: 'yalnız uzakta');
    });

    test('günlük: cevabı çok olan giriş, süreler en büyük, ilk başlangıç en erken', () {
      final y = {GUNK: {'100': {'n': 30, 'ok': 25, 'nw': 10, 'sm': 600000, 'b0': 5000}, '101': {'n': 5, 'ok': 5, 'nw': 0}}};
      final u = {GUNK: {'100': {'n': 80, 'ok': 70, 'nw': 20, 'sm': 200000, 'dm': 90000, 'b0': 9000}, '102': {'n': 1, 'ok': 1, 'nw': 1}}};
      final g = birlestir(y, 0, u, 0).keys[GUNK] as Map;
      expect(g['100'], {'n': 80, 'ok': 70, 'nw': 20, 'sm': 600000, 'dm': 90000, 'b0': 5000});
      expect(g.keys.toSet(), {'100', '101', '102'});
    });

    test('oturumlar birleşir, yarım tur öteki cihazdan gelen kelimede atılır', () {
      final y = {SRSK: {'1|a': {'b': 2, 'a': 5, 'n': 1, 'l': 0}}, OTK: [{'t': 2, 'n': 5}, {'t': 9, 'n': 1}], PARK: {'1|a': {'0': 1}, '1|z': {'0': 0}}};
      final u = {SRSK: {'1|a': {'b': 3, 'a': 6, 'n': 2, 'l': 0}}, OTK: [{'t': 2, 'n': 5}, {'t': 4, 'n': 7}]};
      final k = birlestir(y, 0, u, 0).keys;
      expect((k[OTK] as List).map((x) => x['t']), [2, 4, 9]);
      expect((k[PARK] as Map).keys, ['1|z']);
    });

    test('sıfırlama damgası: eski taraf atılır, ayarlar yerelde kalır', () {
      final y = {SRSK: {'1|a': {'b': 5, 'a': 10}}, GUNK: {'100': {'n': 9}}, AYARK: {'listN': 30}};
      final u = {SRSK: {'1|q': {'b': 2, 'a': 20}}, AYARK: {'listN': 100}};
      final uzakYeni = birlestir(y, 0, u, 500);
      expect(uzakYeni.sifir, 500);
      expect((uzakYeni.keys[SRSK] as Map).keys, ['1|q']);
      expect(uzakYeni.keys.containsKey(GUNK), false);
      expect(uzakYeni.keys[AYARK], {'listN': 30});
      final yerelYeni = birlestir(y, 900, u, 500);
      expect(yerelYeni.sifir, 900);
      expect((yerelYeni.keys[SRSK] as Map).keys, ['1|a']);
      expect(birlestir(y, 0, null, 0).keys[SRSK], y[SRSK], reason: 'sunucuda yedek yoksa yerel');
    });

    test('kelime sırası (sona) en son değiştirenden gelir, öteki ayarlar yerelde kalır', () {
      final y = {AYARK: {'listN': 100}, TURK: ['1|a']};
      final u = {AYARK: {'listN': 20, 'sona': {'g': [1, 2, 3], 't': 50}}, TURK: ['4|q']};
      final k = birlestir(y, 0, u, 0).keys;
      expect(k[AYARK], {'listN': 100, 'sona': {'g': [1, 2, 3], 't': 50}});
      expect(k[TURK], ['4|q'], reason: 'eski sıranın turu sürmesin');
      final geri = {AYARK: {'listN': 100, 'sona': {'g': [], 't': 90}}, TURK: ['1|a']};
      expect(birlestir(geri, 0, u, 0).keys, geri, reason: 'yerelde daha sonra geri alınmış');
      expect((birlestir(y, 0, u, 7).keys[AYARK] as Map)['sona'], {'g': [1, 2, 3], 't': 50}, reason: 'sıfırlamada da geçer');
    });

    test('kanonik: anahtar sırası fark etmez', () {
      expect(kanonik({'b': 1, 'a': {'y': 2, 'x': [1, {'k': 1, 'j': 2}]}}), kanonik({'a': {'x': [1, {'j': 2, 'k': 1}], 'y': 2}, 'b': 1}));
    });
  });

  group('esitle', () {
    final gruplar = gruplariOku();
    final kat = Srs.catalogFromGroups(gruplar);

    test('iki cihaz: birinde çalışılan ötekine gelir, ikisi de aynı olur', () async {
      final b = Bulut()..bagli.add('pc');
      final pc = Cihaz(b, 'pc'), tel = Cihaz(b, 'tel');
      pc.srs.setCatalog(kat); tel.srs.setCatalog(kat);
      final k1 = kat[0].k, k2 = kat[1].k;
      pc.srs.answer(k1, true, 'en2tr');
      expect(await pc.A.esitle(true), false, reason: 'sunucuda yedek yoktu: yerel değişmez');
      expect(b.yedek['keys'][SRSK].keys, [k1]);
      tel.srs.answer(k2, true, 'en2tr');
      expect(await tel.A.esitle(true), true, reason: 'telefon bağlı değildi: bağlanıp birleştirir');
      expect(b.cagri.where((c) => c == 'tel:cihaz_bagla').length, 1);
      expect(tel.j(SRSK).keys.toSet(), {k1, k2});
      expect(tel.degisti, 1);
      expect(await pc.A.esitle(true), true);
      expect(pc.j(SRSK).keys.toSet(), {k1, k2});
      expect(kanonik(pc.j(GUNK)), kanonik(tel.j(GUNK)));
      final n = b.pushSayisi;
      expect(await pc.A.esitle(true), false);
      expect(await tel.A.esitle(true), false);
      expect(b.pushSayisi, n, reason: 'değişiklik yokken yedek yeniden gönderilmez');
    });

    test('arka plana geçerken az önce eşitlenmiş olsa da yeni çalışma gönderilir', () async {
      final b = Bulut()..bagli.add('tel');
      final tel = Cihaz(b, 'tel');
      tel.srs.setCatalog(kat);
      await tel.A.esitle(true);
      tel.srs.answer(kat[0].k, true, 'en2tr');
      tel.A.arkaPlan();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(b.yedek['keys'][SRSK].keys, [kat[0].k]);
    });

    test('sıfırlama öteki cihaza da geçer', () async {
      final b = Bulut()..bagli.addAll(['pc', 'tel']);
      final pc = Cihaz(b, 'pc'), tel = Cihaz(b, 'tel');
      pc.srs.setCatalog(kat); tel.srs.setCatalog(kat);
      pc.srs.answer(kat[0].k, true, 'en2tr');
      await pc.A.esitle(true);
      await tel.A.esitle(true);
      tel.srs.answer(kat[1].k, false, 'en2tr');   // telefonda eşitlenmemiş eski çalışma
      await pc.A.ilerlemeyiSifirla();
      expect(pc.j(SRSK), isEmpty);
      expect(pc.A.sifirDamgasi(), greaterThan(0));
      expect(b.yedek['sifir'], pc.A.sifirDamgasi());
      expect(await tel.A.esitle(true), true);
      expect(tel.j(SRSK), isEmpty, reason: 'telefonun eski ilerlemesi de silinir');
      expect(tel.j(GUNK), isEmpty);
      expect(tel.A.sifirDamgasi(), pc.A.sifirDamgasi());
      tel.srs.answer(kat[2].k, true, 'en2tr');   // sıfırlamadan sonra yeni çalışma
      await tel.A.esitle(true);
      await pc.A.esitle(true);
      expect(pc.j(SRSK).keys, [kat[2].k]);
    });

    test('gün silme: süre her cihazdan gider, geri gelmez; cevaplı gün silinmez, başka veri kalır', () async {
      final b = Bulut()..bagli.addAll(['pc', 'tel']);
      final pc = Cihaz(b, 'pc'), tel = Cihaz(b, 'tel');
      pc.srs.setCatalog(kat); tel.srs.setCatalog(kat);
      pc.ls[GUNK] = jsonEncode({'100': {'n': 0, 'ok': 0, 'nw': 0, 'sm': 15000, 'dm': 82000, 'b0': 5}, '101': {'n': 3, 'ok': 3, 'nw': 0, 'sm': 9000}});
      await pc.A.esitle(true);
      await tel.A.esitle(true);
      expect(tel.j(GUNK).keys, ['100', '101']);
      expect(await pc.A.gunSil(100), true);
      expect(await pc.A.gunSil(101), false, reason: 'kart cevabı var');
      await tel.A.esitle(true);
      await pc.A.esitle(true);
      for (final c in [pc, tel]) { expect(c.j(GUNK).keys, ['101']); }
      expect((b.yedek['keys'][GUNK] as Map).keys, ['101']);
    });

    test('eski sürümün damgasız yedeği sıfırlanmış cihazı geri doldurmaz', () async {
      final b = Bulut()..bagli.add('pc');
      final pc = Cihaz(b, 'pc');
      pc.srs.setCatalog(kat);
      await pc.A.ilerlemeyiSifirla();
      b.yedek = {'v': 1, 't': 1, 'keys': {SRSK: {kat[5].k: {'b': 4, 'a': 1, 'n': 3, 'l': 0, 'due': 1}}}};
      expect(await pc.A.esitle(true), false);
      expect(pc.j(SRSK), isEmpty);
      expect(b.yedek['sifir'], pc.A.sifirDamgasi(), reason: 'sunucuya sıfırlanmış hâli yeniden yazılır');
    });

    test('süre ölçümü: aralıksız dokunuşlar eklenir, uzun ara eklenmez', () {
      var t = DateTime(2026, 12, 29, 20).millisecondsSinceEpoch;
      final srs = Srs(BellekDepo(), saat: () => t);
      srs.sureDokun('sm');
      t += 5000; srs.sureDokun('sm');
      t += 20000; srs.sureDokun('sm');
      t += 5 * 60000; srs.sureDokun('sm');   // 5 dk ara
      t += 10000; srs.sureDokun('dm');
      final e = srs.daily()['${srs.today()}'] as Map;
      expect(e['sm'], 25000);
      expect(e['dm'], 10000);
      expect(e['b0'], DateTime(2026, 12, 29, 20, 5, 25).millisecondsSinceEpoch, reason: 'kısa göz atmadan sonra asıl çalışma');
      t += 50000; srs.sureDokun('sm');   // toplam 1 dk'yı geçti
      t += 60 * 60000; srs.sureDokun('sm');
      expect((srs.daily()['${srs.today()}'] as Map)['b0'], DateTime(2026, 12, 29, 20, 5, 25).millisecondsSinceEpoch, reason: 'çalışma başladıktan sonra ara başlangıcı değiştirmez');
    });
  });

  group('köprü', () {
    setUp(() => DENEME = false);
    tearDown(() => DENEME = true);
    test('gün kaydı ve yapıldı kuralı', () {
      final e = {'n': 380, 'ok': 342, 'nw': 100, 'k': 410, 'sm': 50 * 60000, 'dm': 8 * 60000, 'b0': DateTime(2026, 12, 29, 20, 15).millisecondsSinceEpoch};
      final g = kopruGunu('2026-12-29', e, toplam: 100, olgun: 0, geciken: 0, plan: const GunPlani(60, 100))!;
      expect(g['status'], 'done');
      expect(g['progress'], 100);
      expect(g['minutes'], 58);
      expect(g['startedAt'], startsWith('2026-12-29T20:15:00'));
      expect(g['metrics'], {'sure': 58, 'ogrenilen': 100, 'olgun': 0, 'dogruluk': 90.0, 'kart': 410, 'geciken': 0});
      expect(g['summary'], contains('410 kart'));
      // yeni hedefi tamam ama tekrar bekliyor ve süre az: yarım
      final y = kopruGunu('2026-12-29', {...e, 'sm': 10 * 60000, 'dm': 0}, toplam: 100, olgun: 0, geciken: 40, plan: const GunPlani(60, 100))!;
      expect(y['status'], 'partial');
      expect(y['progress'], 99);
      // süre kuralı: %80 + 30 kart
      expect(kopruGunu('2026-12-29', {'n': 40, 'ok': 30, 'nw': 0, 'sm': 49 * 60000}, toplam: 5, plan: const GunPlani(60, 100))!['status'], 'done');
      expect(kopruGunu('2026-12-29', {'n': 20, 'ok': 20, 'nw': 0, 'sm': 55 * 60000}, toplam: 5, plan: const GunPlani(60, 100))!['status'], 'partial');
      // programsız gün: 30 kart yeter; eski günlerde süre yoksa minutes yazılmaz
      final eski = kopruGunu('2026-10-13', {'n': 210, 'ok': 204, 'nw': 210}, toplam: 210)!;
      expect(eski['status'], 'done');
      expect(eski.containsKey('minutes'), false);
      expect((eski['metrics'] as Map).containsKey('sure'), false);
      expect(kopruGunu('2026-10-16', {'n': 1, 'ok': 1, 'nw': 0}, toplam: 240)!['status'], 'partial');
      expect(kopruGunu('2026-10-16', {'n': 0, 'ok': 0, 'nw': 0, 'dm': 20000}, toplam: 240), isNull, reason: 'kayda değer çalışma yok');
    });

    test('deneme modu: süre sayılmaz, köprüye yazılmaz', () {
      final tmp = Directory.systemTemp.createTempSync('kopru_deneme');
      addTearDown(() => tmp.deleteSync(recursive: true));
      cekirdekBagla(BellekDepo(), gruplariOku());
      SRS.answer(GRUPLAR[0].items[0].k, true, 'en2tr');
      DENEME = true;   // testlerde varsayılan da budur
      calismaDokun('sm');
      expect((SRS.daily()['${SRS.today()}'] as Map).containsKey('b0'), false);
      expect(kopruYaz(kok: tmp.path, heryerde: true), -1);
      expect(tmp.listSync(), isEmpty);
      bool mi(List<String> a, String exe, [List<String> o = const [], bool y = true]) => denemeMi(a, yayin: y, exe: exe, ortam: o);
      const kurulu = r'C:\Users\x\AppData\Local\Programs\Thousand\thousand.exe';
      expect(mi([], kurulu, ['PATH']), false, reason: 'kullanıcının açtığı');
      expect(mi(['--arka'], kurulu), false, reason: 'zamanlanmış görev');
      expect(mi(['--deneme'], kurulu), true);
      expect(mi([], kurulu, ['CLAUDE_CODE_SESSION_ID']), true);
      expect(mi([], r'C:\p\flutter\build\windows\x64\runner\Release\thousand.exe'), true);
      expect(mi([], kurulu, [], false), true, reason: 'hata ayıklama derlemesi');
    });

    test('program okunur: aynı günün çalışmaları toplanır', () {
      final p = programiOku(jsonEncode({'sessions': [
        {'date': '2026-12-29', 'minutes': 45, 'newWords': 60}, {'date': '2026-12-29', 'minutes': 15, 'newWords': 40}, {'date': '2026-12-30', 'minutes': 60},
      ]}));
      expect([p['2026-12-29']!.dakika, p['2026-12-29']!.yeni], [60, 100]);
      expect([p['2026-12-30']!.dakika, p['2026-12-30']!.yeni], [60, null]);
      expect(programiOku('bozuk{'), isEmpty);
    });

    test('dosyalar: iki kez yazınca değişmez, klasör yoksa sessiz, başkasına dokunmaz', () {
      final tmp = Directory.systemTemp.createTempSync('kopru_test');
      addTearDown(() => tmp.deleteSync(recursive: true));
      cekirdekBagla(BellekDepo(), gruplariOku());
      expect(kopruYaz(kok: '${tmp.path}/yok', heryerde: true), -1, reason: 'köprü klasörü yok: sessizce geç');
      final komsu = File('${tmp.path}/apps/tentype/app.json')..createSync(recursive: true)..writeAsStringSync('{"id":"tentype"}');
      for (var i = 0; i < 35; i++) { SRS.answer(GRUPLAR[0].items[i].k, i % 5 != 0, 'en2tr'); }
      SRS.sureDokun('sm');
      expect(kopruYaz(kok: tmp.path, heryerde: true), 1);
      final dizin = '${tmp.path}/apps/thousand';
      final uyg = jsonDecode(File('$dizin/app.json').readAsStringSync()) as Map;
      expect([uyg['protocol'], uyg['id'], uyg['ifNoRecord'], uyg['dayStartsAt']], [1, 'thousand', 'missed', '00:00']);
      final f = File('$dizin/days/${gunTarihi(SRS.today())}.json');
      final ilk = f.readAsStringSync();
      expect(ilk.codeUnitAt(0), isNot(0xFEFF), reason: 'BOM yok');
      final g = jsonDecode(ilk) as Map;
      expect([g['status'], g['metrics']['kart'], g['metrics']['ogrenilen'], g['metrics']['dogruluk']], ['done', 35, 35, 80.0]);
      expect(kopruYaz(kok: tmp.path, heryerde: true), 0, reason: 'aynı veri: dosya yeniden yazılmaz');
      expect(f.readAsStringSync(), ilk);
      expect(Directory('$dizin/days').listSync().where((x) => x.path.endsWith('.tmp')), isEmpty);
      expect(komsu.readAsStringSync(), '{"id":"tentype"}');
      SRS.answer(GRUPLAR[0].items[40].k, true, 'en2tr');
      expect(kopruYaz(kok: tmp.path, heryerde: true), 1);
      expect((jsonDecode(f.readAsStringSync()) as Map)['metrics']['kart'], 36, reason: 'gün dosyası günün son hâli');
    });
  });
}
