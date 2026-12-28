// Uygulamanın hesabı (lib/hesap/hesap.dart; tests/hesap_yeni.test.js'in karşılığı): sunucu çağrıları
// (supabase/kurulum.sql), depo anahtarları, hatırlatma planı. Sahte sunucu; srs.dart ve log.dart gerçek.
// Çalıştır: TZ=Europe/Istanbul flutter test test/hesap_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/cekirdek/depo.dart';
import 'package:thousand/cekirdek/log.dart';
import 'package:thousand/cekirdek/srs.dart';
import 'package:thousand/hesap/hesap.dart' as H;

class Sunucu {
  final List<String> cagri = [];
  dynamic yedek;
  final bool yenilemeYok;
  List<dynamic>? son;
  final List<dynamic> loglar = [];
  int anahtarNo = 0;
  Sunucu({this.yedek, this.yenilemeYok = false});

  Future<H.HttpCevap> getir(String url, Map<String, String> _, String govde) async {
    final body = jsonDecode(govde.isEmpty ? '{}' : govde) as Map<String, dynamic>;
    final yol = url.replaceFirst(RegExp(r'^https://[^/]+'), '');
    cagri.add(yol.replaceFirst('/rest/v1/rpc/', ''));
    H.HttpCevap cevap(Object? o, [int st = 200]) => H.HttpCevap(st, o == null ? '' : jsonEncode(o));
    if (yol == '/auth/v1/signup') return cevap({'access_token': 'yeni', 'refresh_token': 'r2', 'expires_in': 3600, 'user': {'id': 'u2'}});
    if (yol.startsWith('/auth/v1/token')) {
      return yenilemeYok ? cevap({'msg': 'Invalid Refresh Token'}, 400) : cevap({'access_token': 't3', 'refresh_token': 'r3', 'expires_in': 3600});
    }
    final fn = yol.split('/rpc/')[1];
    son = [fn, body];
    switch (fn) {
      case 'create_profile': return cevap({'nick': body['p_nick'], 'code': 'AB12CD', 'recovery': 'ABCD-EFGH-JKLM'});
      case 'claim_account':
      case 'cihaz_bagla':
        return cevap((body['p_recovery'] as String).replaceAll('-', '').length == 12 ? {'ok': true, 'nick': 'Eski', 'code': 'ZZ99YY'} : {'ok': false});
      case 'get_backup': return cevap(yedek);
      case 'push_backup': yedek = jsonDecode(jsonEncode(body['p'])); return cevap(null);
      case 'push_logs': loglar.add(body['p']); return cevap(null);
      case 'dashboard':
        return cevap({'me': {'nick': 'Test'}, 'friends': [], 'incoming': [{'id': 'i1', 'at': '2026-10-20T10:00:00.123456+00:00'}], 'outgoing': [],
          'durtmeler': [{'id': 'd1', 'from': 'f', 'at': '2026-10-20T11:00:00.5+00:00'}]});
      case 'bildirim_anahtari': anahtarNo++; return cevap({'anahtar': 'k$anahtarNo'});
    }
    return cevap(null);
  }
}

/// Android bildirim kodunun taklidi: çağrıları kaydeder.
class SahteB implements H.BildirimKoprusu {
  final List<List<Object?>> c = [];
  final String izin;
  final List<String> gecersiz;
  SahteB({this.izin = 'granted', this.gecersiz = const []});
  @override
  Future<Map<String, dynamic>> configure(Map<String, dynamic> o) async {
    c.add(['configure', o['secret'], o['arkadas'], o['durt'], o['son']]);
    return gecersiz.contains(o['secret']) ? {'ok': false, 'gecersiz': true} : {'ok': true, 'izin': izin};
  }
  @override
  Future<void> disable() async => c.add(['disable']);
  @override
  Future<Map<String, dynamic>> planla(List<Map<String, dynamic>> items) async { c.add(['planla', items.length]); return {'ok': true, 'n': items.length}; }
  @override
  Future<void> seen(String son) async => c.add(['seen', son]);
  @override
  Future<String?> permission() async => izin;
  @override
  Future<String?> requestPermission() async { c.add(['izinIste']); return 'granted'; }
  @override
  Future<void> openSettings() async => c.add(['ayarlar']);
  @override
  Future<Map<String, dynamic>> cihaz() async => {'marka': 'xiaomi redmi', 'sdk': 34, 'otobas': true};
  @override
  Future<String> otomatikBaslatma() async { c.add(['otobas']); return 'otobas'; }
}

class Ortam {
  final Map<String, String> ls;
  final Sunucu sv;
  late final Srs SRS;
  late final OxLog L;
  late final H.HesapIsleri A;
  Ortam([Map<String, String>? ilk, Sunucu? sunucu, H.BildirimKoprusu? B, Object? Function(void Function(), int)? zamanla])
      : ls = ilk ?? {}, sv = sunucu ?? Sunucu() {
    final depo = BellekDepo(ls);
    L = OxLog(depo, zamanla: (f, ms) => 0, iptal: (_) {});
    SRS = Srs(depo)..log = L;
    A = H.HesapIsleri(depo: depo, fetch: sv.getir, SRS: SRS, L: L, B: B, cihaz: 'Android 14; Test', surum: '2.5',
        zamanla: zamanla ?? (f, ms) => 0, iptal: (_) {});
  }
}

String oturum() => jsonEncode({'at': 'tok', 'rt': 'r', 'exp': DateTime.now().millisecondsSinceEpoch + 3600000, 'uid': 'u1'});
Map<String, String> hesapli([Map<String, String> ek = const {}]) =>
    {'ox3000_hesap_v1': jsonEncode({'nick': 'T', 'code': 'AB12CD'}), 'ox3000_oturum_v1': oturum(), ...ek};
Map<String, dynamic> js(String? s) => jsonDecode(s!) as Map<String, dynamic>;

void main() {
  test('hesap aç: giriş + create_profile, kayıt biçimi', () async {
    final o = Ortam();
    final a = await o.A.create(' Ayşe ');
    expect(o.sv.cagri, ['/auth/v1/signup', 'create_profile']);
    expect(o.sv.son, ['create_profile', {'p_nick': 'Ayşe'}]);
    expect(a.nick, 'Ayşe');
    final y = js(o.ls['ox3000_hesap_v1']);
    expect(y['at'], greaterThan(0));
    y.remove('at');
    expect(y, {'nick': 'Ayşe', 'code': 'AB12CD', 'recovery': 'ABCD-EFGH-JKLM'});
    expect(js(o.ls['ox3000_oturum_v1']).keys.toList(), ['at', 'rt', 'exp', 'uid']);
  });

  test('kurtarma koduyla hesap al, yedeği geri yükle', () async {
    final yedek = {'v': 1, 't': 1, 'keys': {
      'ox3000_srs_v1': {'1|apple': {'b': 3, 'n': 2, 'l': 1, 'f': 20000, 'due': 20010, 'a': 20003}},
      'ox3000_daily_v1': {'20003': {'n': 4, 'ok': 3, 'nw': 1}}}};
    final o = Ortam({'ox3000_sessions_v1': '[1]', 'ox3000_parca_v1': jsonEncode({'1|apple': {'0': 1}})}, Sunucu(yedek: yedek));
    final r = await o.A.claim('abcdefghjklm');
    expect(r.ok, true);
    expect(r.account!.recovery, 'ABCD-EFGH-JKLM');
    expect(o.sv.cagri.sublist(o.sv.cagri.length - 2), ['cihaz_bagla', 'get_backup']);
    final g = o.A.restore(r.backup);
    expect([g.ok, g.eksik], [true, <String>[]]);
    expect(o.SRS.records()['1|apple'], isNotNull);
    expect(o.ls['ox3000_sessions_v1'], isNull, reason: 'yedekte olmayan anahtar silinir');
    expect(o.ls['ox3000_parca_v1'], isNull, reason: 'telefondaki yarım anlam turu eski yedeğe uygulanmaz');
    final k = o.A.karsilastirma(yedek);
    expect(k['yedek']!.startsWith('1 kelime'), true, reason: k['yedek']);
    expect((await Ortam().A.claim('kısa')).ok, false);
  });

  test('oturum yenilenemezse yeni giriş + kayıtlı kurtarma koduyla hesap geri alınır', () async {
    final o = Ortam({
      'ox3000_hesap_v1': jsonEncode({'nick': 'T', 'code': 'AB12CD', 'recovery': 'ABCD-EFGH-JKLM'}),
      'ox3000_oturum_v1': jsonEncode({'at': 'eski', 'rt': 'r', 'exp': 0}),
      'ox3000_bildirim_v1': jsonEncode({'anahtar': 'x', 'izin': 1}),
    }, Sunucu(yenilemeYok: true), null, (f, ms) { f(); return 0; });
    await o.A.dashboard();
    expect(o.sv.cagri, ['/auth/v1/token?grant_type=refresh_token', '/auth/v1/signup', 'cihaz_bagla', 'dashboard']);
    expect(js(o.ls['ox3000_oturum_v1'])['at'], 'yeni');
    expect(js(o.ls['ox3000_bildirim_v1']), {'izin': 1}, reason: 'eski bildirim anahtarı silinir');
    expect(o.ls['ox3000_pano_v1'], isNotNull, reason: 'pano saklanır (bağlantı yokken gösterilir)');
  });

  test('özet dakikada en çok bir; yedek yalnız değişince', () async {
    final o = Ortam(hesapli());
    expect(await o.A.pushStats(false), true);
    expect(await o.A.pushStats(false), false);
    expect(await o.A.pushStats(true), true);
    expect(await o.A.pushBackup(true), true);
    expect(await o.A.pushBackup(true), false, reason: 'değişmedi');
    o.SRS.setListSize(30);
    expect(await o.A.pushBackup(true), true);
    expect(o.sv.yedek['keys']['ox3000_settings_v1']['listN'], 30);
  });

  test('kullanım kayıtları: izinsiz gitmez; izinden önceki olaylar gitmez', () async {
    final o = Ortam(hesapli());
    o.L.add('sayfa', {'p': 'index'});
    expect(o.A.kayitIzni(), isNull);
    expect(await o.A.pushLogs(true), false);
    expect(o.A.logDurum(), isNull);
    o.A.kayitIzniAyarla(true);   // bu da bir olay ("ayar")
    o.L.add('cevap', {'ok': 1});
    expect(await o.A.pushLogs(true), 2);
    final p = o.sv.loglar[0] as Map;
    expect((p['olaylar'] as List).map((e) => e[1]).toList(), ['ayar', 'cevap']);
    expect(p['cihaz'], 'Android 14; Test');
    expect(p['surum'], '2.5');
    expect(o.A.logDurum()!.bekleyen, 0);
    o.A.kayitIzniAyarla(false);
    o.L.add('cevap', {'ok': 0});
    expect(await o.A.pushLogs(true), false);
  });

  test('hesap silinince sunucu ve telefondaki hesap kayıtları silinir, ilerleme kalır', () async {
    final o = Ortam(hesapli({'ox3000_pano_v1': '{}', 'ox3000_srs_v1': '{}'}));
    await o.A.deleteAccount();
    expect(o.sv.son![0], 'delete_account');
    expect(o.A.account(), isNull);
    for (final k in ['ox3000_oturum_v1', 'ox3000_pano_v1']) { expect(o.ls[k], isNull, reason: k); }
    expect(o.ls['ox3000_srs_v1'], '{}');
  });

  test('hatırlatma planı (seri, tekrar, saatler, 3 gün) beklenenle aynı', () {
    final o = Ortam({
      'ox3000_srs_v1': jsonEncode({'1|apple': {'b': 2, 'n': 1, 'l': 1, 'f': 20380, 'due': 20380, 'a': 20379}, '1|area': {'b': 1, 'n': 0, 'l': 1, 'f': 20380, 'due': 20382, 'a': 20380}}),
      'ox3000_daily_v1': jsonEncode({'20378': {'n': 5, 'ok': 4, 'nw': 1}, '20379': {'n': 3, 'ok': 3, 'nw': 0}}),
      'ox3000_settings_v1': jsonEncode({'bildirim': {'seriSaat': '19:30', 'tekrarSaat': '08:15'}}),
    });
    final now = DateTime(2026, 10, 20, 7, 0).millisecondsSinceEpoch;
    const T = '📚 Bugün 2 kelimenin tekrar zamanı geldi.', S = '📖 Bugün henüz çalışmadın. Birkaç kelimeyle başla!';
    final plan = o.A.hatirlatmaPlani(now);
    expect(plan.map((x) => [x['id'], (x['at'] as int) - now, x['metin']]).toList(), [
      ['tekrar-2026-10-20', 4500000, T], ['seri-2026-10-20', 45000000, S], ['tekrar-2026-10-21', 90900000, T],
      ['seri-2026-10-21', 131400000, S], ['tekrar-2026-10-22', 177300000, T], ['seri-2026-10-22', 217800000, S]]);
    expect(plan.every((x) => x['hedef'] == 'kartlar.html?exam=1'), true);
    expect(H.saatOk('21:59'), true);
    expect(H.saatOk('22:00'), false);
  });

  test('bildirimler: anahtar alınır, yerel koda verilir; geçersizse yenisi; ikisi kapalıysa durur; görülen iletilir', () async {
    final B = SahteB(gecersiz: ['k1']);
    final o = Ortam(hesapli(), null, B);
    expect(await o.A.bildirimKur(false), true);
    expect(B.c.map((x) => x.sublist(0, 2)).toList(), [['configure', 'k1'], ['configure', 'k2']]);
    expect(js(o.ls['ox3000_bildirim_v1'])['anahtar'], 'k2');
    await o.A.dashboard();
    await Future<void>.delayed(Duration.zero);
    expect(B.c.last, ['seen', '2026-10-20T11:00:00.5+00:00']);
    await o.A.bildirimAyarla({'arkadas': false});
    await o.A.bildirimAyarla({'durt': false});
    expect(B.c.last, ['disable']);
    expect(o.A.bildirimAyar(), {'seri': true, 'seriSaat': '20:00', 'tekrar': true, 'tekrarSaat': '09:00', 'arkadas': false, 'durt': false});
    await o.A.bildirimAyarla({'seriSaat': '23:00'});   // sessiz saatte: yok sayılır
    expect(o.A.bildirimAyar()['seriSaat'], '20:00');
  });

  test('bildirimler yoksa (Windows, test) hiçbir şey denenmez; kurulum penceresi bir kez', () async {
    final o = Ortam(hesapli());
    expect(await o.A.bildirimKur(false), false);
    expect(o.A.hatirlatmaPlanla(true), false);
    expect(await o.A.kurulumDurum(), isNull);
    expect(o.sv.cagri.contains('bildirim_anahtari'), false);
    final B = SahteB(izin: 'prompt'), b = Ortam({}, null, B);
    final d = (await b.A.kurulumDurum())!;
    expect(d.adim.map((x) => [x.id, x.ok]).toList(), [['izin', false], ['otobas', false]]);
    expect(await b.A.kurulumGosterilsin(), true);
    expect(await b.A.kurulumGosterilsin(), false);
    await b.A.kurulumAdim('izin');
    expect(B.c.any((x) => x[0] == 'izinIste'), true);
  });

  test('hata metinleri', () {
    expect([H.HesapHatasi('x', net: true), H.HesapHatasi('kod_yok'), H.HesapHatasi('anonymous sign-ins are disabled'), H.HesapHatasi('xyz'), null]
        .map(H.errText).toList(),
        ['İnternet bağlantısı yok.', 'Bu kodla bir kullanıcı yok.', 'Sunucuda misafir girişi kapalı.', 'Bir hata oldu (xyz).', 'Bir hata oldu.']);
    expect(H.fmtRec('abcdefghjklm'), 'ABCD-EFGH-JKLM');
  });
}
