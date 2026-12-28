/*
 * Hesap ve arkadaşlar (Supabase), ekrandan bağımsız: sunucu işlevleri (supabase/kurulum.sql), depo anahtarları
 * ox3000_*. Eski hesap.js'in birebir karşılığı; test/hesap_test.dart denetler.
 *
 * Şifre ve e-posta yok: ilk istekte kendiliğinden (anonim) giriş yapılır, kullanıcı takma ad seçer; arkadaş kodu ve
 * kurtarma kodu verilir. Telefon değişince kurtarma koduyla hesap, arkadaşlar ve ilerleme yedeği taşınır.
 * Kullanım kayıtları (log.dart) yalnız kullanıcı izin verirse gider (bir kez sorulur; Ayarlar → Gizlilik).
 * Bildirimler (Android'de yerel kod; B yoksa — Windows, test — hepsi sessizce atlanır): arkadaşlık isteği ve dürtme
 * (arka planda, hesaba özel bildirim anahtarıyla), seri / tekrar hatırlatmaları (yerel, önümüzdeki 3 gün).
 */
import 'dart:async';
import 'dart:convert';

import '../cekirdek/depo.dart';
import '../cekirdek/log.dart';
import '../cekirdek/srs.dart';
import 'birlestir.dart';

const URL0 = 'https://ezztsktfyangyzrdkszb.supabase.co';
const KEY0 = 'sb_publishable_vqOeOUAiwe_4K78s_tS0Iw_lhueOwhY';   // herkese açık anahtar (güvenlik sunucudaki kurallarda)
const SKEY = 'ox3000_oturum_v1', AKEY = 'ox3000_hesap_v1', YKEY = 'ox3000_esitleme_v1', PKEY = 'ox3000_pano_v1';
const GKEY = 'ox3000_log_gonder_v1', IZINK = 'ox3000_kayit_izni_v1';
const SIFK = 'ox3000_sifir_v1';      // ilerlemenin en son sıfırlandığı an (ms); eşitlemede eski taraf atılır
const NKEY = 'ox3000_bildirim_v1';   // bu telefona özel: {anahtar, izin: 1 (bir kez soruldu), hata: ms}
const SETK = 'ox3000_settings_v1', HKEY = 'ox3000_hatirlatma_v1', KKEY = 'ox3000_kurulum_v1';
const Map<String, dynamic> BVAR = {'seri': true, 'seriSaat': '20:00', 'tekrar': true, 'tekrarSaat': '09:00', 'arkadas': true, 'durt': true};
const int GUN = 86400000, UFUK = 3 * GUN;   // en çok 3 gün sonrası planlanır
// Yedeklenen veriler (kayıtlar/log hariç).
const BKEYS = ['ox3000_srs_v1', 'ox3000_daily_v1', 'ox3000_sessions_v1', 'ox3000_settings_v1', 'ox3000_exam_batch_v1', 'ox3000_parca_v1'];
const int LOG_PARCA = 500, LOG_BAYT = 100000;

/// Saat "SS:DD", 08:00–21:59 (22:00–08:00 sessiz saatler).
bool saatOk(Object? v) =>
    v is String && RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v) && v.compareTo('08:00') >= 0 && v.compareTo('22:00') < 0;

const Map<String, String> MSG = {
  'baglanti': 'İnternet bağlantısı yok.', 'giris_yok': 'Giriş yapılamadı, tekrar dene.', 'profil_yok': 'Hesap bulunamadı (başka telefona taşınmış olabilir).',
  'ad_uzunluk': 'Takma ad 3–16 karakter olmalı.', 'kod_yok': 'Bu kodla bir kullanıcı yok.', 'kendin': 'Bu senin kodun 🙂',
  'zaten_arkadas': 'Zaten arkadaşsınız.', 'cok_istek': 'Çok fazla bekleyen isteğin var.', 'gecersiz': 'Geçersiz veri.',
};

class HesapHatasi implements Exception {
  final String message;
  final bool net;
  final int? status;
  final Object? data;
  HesapHatasi(this.message, {this.net = false, this.status, this.data});
  @override
  String toString() => message;
}

String errText(Object? e) {
  if (e is HesapHatasi && e.net) return MSG['baglanti']!;
  final m = e is HesapHatasi ? e.message : (e is String ? e : '');
  if (MSG.containsKey(m)) return MSG[m]!;
  if (RegExp('anonymous', caseSensitive: false).hasMatch(m)) return 'Sunucuda misafir girişi kapalı.';
  return 'Bir hata oldu${m.isNotEmpty ? ' (${m.length > 80 ? m.substring(0, 80) : m})' : ''}.';
}

String fmtRec(Object? r) {
  final x = (r ?? '').toString().toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  return x.length == 12 ? '${x.substring(0, 4)}-${x.substring(4, 8)}-${x.substring(8)}' : x;
}

int _hash(String s) {
  var h = 5381;
  for (var i = 0; i < s.length; i++) { h = ((h << 5) + h + s.codeUnitAt(i)).toSigned(32); }
  return h;
}

int _bytes(String s) => utf8.encode(s).length;

class HttpCevap {
  final int status;
  final String text;
  const HttpCevap(this.status, this.text);
  bool get ok => status >= 200 && status < 300;
}

typedef Getir = Future<HttpCevap> Function(String url, Map<String, String> basliklar, String govde);

/// Android'deki bildirim kodunun köprüsü (bildirim/kopru.dart). Yoksa (Windows, test) null.
abstract class BildirimKoprusu {
  Future<Map<String, dynamic>> configure(Map<String, dynamic> o);
  Future<void> disable();
  Future<Map<String, dynamic>> planla(List<Map<String, dynamic>> items);
  Future<void> seen(String son);
  /// granted | denied | prompt
  Future<String?> permission();
  Future<String?> requestPermission();
  Future<void> openSettings();
  Future<Map<String, dynamic>> cihaz();
  Future<String> otomatikBaslatma();
}

class Hesap {
  final String nick, code;
  final String? recovery;
  final int at;
  const Hesap(this.nick, this.code, this.recovery, this.at);
  factory Hesap.json(Map m) => Hesap((m['nick'] ?? '').toString(), (m['code'] ?? '').toString(), m['recovery']?.toString(), sayiOf(m['at']));
  Map<String, dynamic> json() => {'nick': nick, 'code': code, 'recovery': recovery, 'at': at};
}

class ClaimSonucu {
  final bool ok;
  final Hesap? account;
  final Map<String, dynamic>? backup;
  const ClaimSonucu(this.ok, [this.account, this.backup]);
}

class GeriYukleme {
  final bool ok;
  final List<String> eksik;
  const GeriYukleme(this.ok, this.eksik);
}

class KurulumAdimi {
  final String id, t, s, btn;
  final bool ok;
  const KurulumAdimi(this.id, this.t, this.s, this.ok, this.btn);
}

class KurulumDurumu {
  final List<KurulumAdimi> adim;
  final String marka;
  const KurulumDurumu(this.adim, this.marka);
  bool get tamam => adim.every((x) => x.ok);
}

class BildirimDurumu {
  final bool var_, hesap;
  final String? izin;
  final Map<String, dynamic> ayar;
  const BildirimDurumu(this.var_, this.hesap, this.izin, this.ayar);
}

class LogDurumu {
  final int bekleyen, at, hata;
  const LogDurumu(this.bekleyen, this.at, this.hata);
}

class HesapIsleri {
  final Depo depo;
  final Getir fetch;
  final Srs SRS;
  final OxLog L;
  final BildirimKoprusu? B;
  final String cihaz;
  final String? surum;
  final int Function() simdi;
  final Object? Function(void Function() f, int ms) zamanla;
  final void Function(Object? z) iptal;
  String URL = URL0, KEY = KEY0;

  HesapIsleri({required this.depo, required this.fetch, required this.SRS, required this.L, this.B, this.cihaz = '', this.surum,
      int Function()? simdi, Object? Function(void Function() f, int ms)? zamanla, void Function(Object? z)? iptal})
      : simdi = simdi ?? (() => DateTime.now().millisecondsSinceEpoch),
        zamanla = zamanla ?? ((f, ms) => Timer(Duration(milliseconds: ms), f)),
        iptal = iptal ?? ((z) { if (z is Timer) z.cancel(); }) {
    try {   // test için sunucu değiştirme
      final t = jsonDecode(depo.getItem('ox3000_api') ?? 'null');
      if (t is Map && t['url'] is String) { URL = t['url']; KEY = (t['key'] as String?) ?? KEY; }
    } catch (_) {}
  }

  dynamic getJ(String k, dynamic d) {
    try { final s = depo.getItem(k); if (s == null) return d; final v = jsonDecode(s); return v ?? d; } catch (_) { return d; }
  }

  Map<String, dynamic> _harita(String k) { final v = getJ(k, null); return v is Map<String, dynamic> ? v : <String, dynamic>{}; }
  void setJ(String k, Object? v) { try { depo.setItem(k, jsonEncode(v)); } catch (_) {} }
  void log(String t, [Object? d]) { try { L.add(t, d); } catch (_) {} }
  int ago(Object? t) => (simdi() - sayiOf(t)).abs();   // saat geri alınsa da takılmasın

  // ---------------- bağlantı ----------------
  Future<dynamic> http(String path, [Object? body, String? token]) async {
    final h = {'apikey': KEY, 'Content-Type': 'application/json'};
    if (token != null) h['Authorization'] = 'Bearer $token';
    HttpCevap res;
    try {
      res = await fetch(URL + path, h, jsonEncode(body ?? {}));
    } catch (_) {
      throw HesapHatasi('baglanti', net: true);
    }
    final txt = res.text;
    dynamic data;
    if (txt.isNotEmpty) { try { data = jsonDecode(txt); } catch (_) { data = txt; } }
    if (!res.ok) {
      String? m;
      if (data is Map) {
        for (final k in ['message', 'msg', 'error_description', 'error']) {
          if (data[k] != null && data[k].toString().isNotEmpty) { m = data[k].toString(); break; }
        }
      }
      throw HesapHatasi(m ?? 'http_${res.status}', status: res.status, data: data);
    }
    return data;
  }

  Map<String, dynamic> _saveSess(dynamic r) {
    if (r is! Map || r['access_token'] == null) throw HesapHatasi('oturum');
    final exp = r['expires_at'] != null ? sayiOf(r['expires_at']) * 1000 : simdi() + sayiOf(r['expires_in'] ?? 3600, 3600) * 1000;
    final s = <String, dynamic>{'at': r['access_token'], 'rt': r['refresh_token'], 'exp': exp, 'uid': r['user'] is Map ? r['user']['id'] : null};
    setJ(SKEY, s);
    return s;
  }

  Future<Map<String, dynamic>>? _inflight;   // aynı anda tek giriş/yenileme
  Future<Map<String, dynamic>> _once(Future<Map<String, dynamic>> Function() fn) {
    _inflight ??= Future(fn).whenComplete(() => _inflight = null);
    return _inflight!;
  }

  Future<Map<String, dynamic>> _signIn() async => _saveSess(await http('/auth/v1/signup', {'data': {}}));

  // Oturum geçersizse (ör. çok uzun süre sonra) yeni giriş + kayıtlı kurtarma koduyla hesabı geri al.
  Future<Map<String, dynamic>> _renew() async {
    final s = getJ(SKEY, null);
    if (s is Map && s['rt'] != null) {
      try {
        return _saveSess(await http('/auth/v1/token?grant_type=refresh_token', {'refresh_token': s['rt']}));
      } on HesapHatasi catch (e) {
        final st = e.status ?? 0;
        if (e.net || st == 429 || !(st >= 400 && st < 500)) rethrow;   // sunucu hatasında yeni giriş yapma
      }
    }
    final ns = await _signIn(), a = account();
    if (a != null && a.recovery != null) {
      try {
        final cr = await _bagla(a.recovery!, ns['at'] as String?);
        log('hesap', {'a': 'oturum_yenilendi'});
        if (cr is Map && cr['ok'] == true) zamanla(() => bildirimHesapDegisti(true), 0);   // eski bildirim anahtarı geçersiz oldu
      } catch (_) {}
    }
    return ns;
  }

  Future<String?> _token(bool force) async {
    final s = getJ(SKEY, null);
    if (s is! Map) return (await _once(account() != null ? _renew : _signIn))['at'] as String?;
    if (force || sayiOf(s['exp']) - simdi() < 60000) return (await _once(_renew))['at'] as String?;
    return s['at'] as String?;
  }

  /// Bu cihazı kurtarma koduyla hesaba bağlar (hesap öteki cihazlarda da çalışmaya devam eder). Sunucuda
  /// cihaz_bagla yoksa (eski kurulum) hesabı bu cihaza taşır.
  Future<dynamic> _bagla(String kod, String? token) async {
    try {
      return await http('/rest/v1/rpc/cihaz_bagla', {'p_recovery': kod}, token);
    } on HesapHatasi catch (e) {
      if (e.status != 404) rethrow;
      return await http('/rest/v1/rpc/claim_account', {'p_recovery': kod}, token);
    }
  }

  static const _BAGSIZ = {'create_profile', 'claim_account', 'cihaz_bagla'};
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? args]) async {
    var t = await _token(false);
    try {
      return await http('/rest/v1/rpc/$fn', args ?? {}, t);
    } on HesapHatasi catch (e) {
      if (e.status == 401) {
        t = await _token(true);
        return await http('/rest/v1/rpc/$fn', args ?? {}, t);
      }
      // Hesap bu girişte değil (başka cihaza taşınmış ya da bağ kopmuş): kayıtlı kurtarma koduyla yeniden bağlan.
      final a = account();
      if (e.message == 'profil_yok' && !_BAGSIZ.contains(fn) && a?.recovery != null) {
        final cr = await _bagla(a!.recovery!, t);
        if (cr is Map && cr['ok'] == true) {
          log('hesap', {'a': 'yeniden_baglandi'});
          zamanla(() => bildirimHesapDegisti(true), 0);
          return await http('/rest/v1/rpc/$fn', args ?? {}, t);
        }
      }
      rethrow;
    }
  }

  // ---------------- hesap ----------------
  Hesap? account() {
    final a = getJ(AKEY, null);
    return (a is Map && a['code'] != null && a['code'].toString().isNotEmpty) ? Hesap.json(a) : null;
  }

  Future<Hesap> create(String nick) async {
    final r = await rpc('create_profile', {'p_nick': nick.trim()});
    final old = _harita(AKEY);
    final a = Hesap(r['nick'].toString(), r['code'].toString(), (r['recovery'] ?? old['recovery'])?.toString(), simdi());
    setJ(AKEY, a.json());
    log('hesap', {'a': 'olustur'});
    syncSoon(true);
    bildirimHesapDegisti(true);   // yeni hesap: yeni bildirim anahtarı
    return a;
  }

  /// Kurtarma koduyla hesabı bu cihaza da bağla; yedek varsa döner (restore ile yazılır).
  Future<ClaimSonucu> claim(String code) async {
    final r = await _bagla(code, await _token(false));
    if (r is! Map || r['ok'] != true) return const ClaimSonucu(false);
    final a = Hesap(r['nick'].toString(), r['code'].toString(), fmtRec(code), simdi());
    setJ(AKEY, a.json());
    setJ(YKEY, {});
    bildirimHesapDegisti(true);   // taşınan hesabın eski bildirim anahtarı sunucuda silindi: bu telefona yenisi
    Map<String, dynamic>? b;
    try { final x = await rpc('get_backup', {}); if (x is Map<String, dynamic>) b = x; } catch (_) {}
    log('hesap', {'a': 'kurtar', 'yedek': b != null ? 1 : 0});
    return ClaimSonucu(true, a, b);
  }

  /// Yedeği telefona yazar. Dönen: ok ve yazılamayan anahtarlar.
  GeriYukleme restore(Map<String, dynamic>? b) {
    if (b == null || b['keys'] is! Map) return const GeriYukleme(false, []);
    final keys = b['keys'] as Map, eksik = <String>[];
    for (final k in BKEYS) {
      try {
        if (keys[k] == null) { depo.removeItem(k); continue; }
        if (!SRS.yaz(k, jsonEncode(keys[k]))) eksik.add(k);
      } catch (_) {
        eksik.add(k);
      }
    }
    SRS.reload();
    if (eksik.isEmpty) setJ(SIFK, sayiOf(b['sifir']));
    if (eksik.isNotEmpty) log('hesap_hata', {'f': 'geri_yukle', 'eksik': eksik.length});
    return GeriYukleme(eksik.isEmpty, eksik);
  }

  Future<String> setNick(String n) async {
    final r = await rpc('set_nick', {'p_nick': n.trim()});
    final a = _harita(AKEY);
    if (a.isNotEmpty) { a['nick'] = r['nick']; setJ(AKEY, a); }
    return r['nick'].toString();
  }

  Future<String> newRecovery() async {
    final r = await rpc('new_recovery', {});
    final a = _harita(AKEY);
    if (a.isNotEmpty) { a['recovery'] = r['recovery']; setJ(AKEY, a); }
    return r['recovery'].toString();
  }

  Future<void> deleteAccount() async {
    await rpc('delete_account', {});
    for (final k in [SKEY, AKEY, YKEY, PKEY]) { try { depo.removeItem(k); } catch (_) {} }
    log('hesap', {'a': 'sil'});
    if (B != null) { try { await B!.disable(); } catch (_) {} }
    _nset((x) { x.remove('anahtar'); x.remove('hata'); });
  }

  // Telefonda da ilerleme varken yedeği yüklemeden önce: ikisini sayılarla göster.
  String _ilerlemeOzeti(Object? kayitlar) {
    var n = 0, son = 0;
    if (kayitlar is Map) {
      kayitlar.forEach((k, v) { n++; final a = v is Map ? sayiOf(v['a']) : 0; if (a > son) son = a; });
    }
    final gun = son != 0 ? SRS.today() - son : null;
    return '$n kelime${gun == null ? '' : gun <= 0 ? ', en son bugün çalışıldı' : ', en son $gun gün önce çalışıldı'}';
  }

  Map<String, String> karsilastirma(Map<String, dynamic> b) {
    String p(int n) => n.toString().padLeft(2, '0');
    final t = sayiOf(b['t']);
    final d = t != 0 ? DateTime.fromMillisecondsSinceEpoch(t) : null;
    final keys = b['keys'] is Map ? b['keys'] as Map : const {};
    return {
      'tarih': d != null ? '${p(d.day)}.${p(d.month)}.${d.year}' : '?',
      'yedek': _ilerlemeOzeti(keys['ox3000_srs_v1']),
      'telefon': _ilerlemeOzeti(SRS.records()),
    };
  }

  // ---------------- ilerleme özeti + yedek ----------------
  String dayStr(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${p(d.month)}-${p(d.day)}';
  }

  String todayStr() => dayStr(SRS.now());

  Map<String, dynamic> stats() {
    final R = SRS.records(), DL = SRS.daily(), T = SRS.today();
    final e = DL['$T'] is Map ? DL['$T'] as Map : const {};
    var dongu = 0, olgun = 0;
    R.forEach((k, r) { dongu++; if (r is Map && sayiOf(r['b']) >= 4) olgun++; });
    bool calisti(int d) => DL['$d'] is Map && sayiOf((DL['$d'] as Map)['n']) > 0;
    var seri = 0, d = calisti(T) ? T : T - 1;
    while (calisti(d)) { seri++; d--; }
    return {'gun': todayStr(), 'cevap': sayiOf(e['n']), 'dogru': sayiOf(e['ok']), 'yeni': sayiOf(e['nw']), 'dongu': dongu, 'olgun': olgun, 'seri': seri};
  }

  Map<String, dynamic> snapshot() {
    final keys = <String, dynamic>{};
    for (final k in BKEYS) { final v = getJ(k, null); if (v != null) keys[k] = v; }
    return {'v': 1, 't': simdi(), 'sifir': sifirDamgasi(), 'keys': keys};
  }

  int sifirDamgasi() => sayiOf(getJ(SIFK, 0));

  // ---------------- eşitleme (aynı hesap birden çok cihazda) ----------------
  /// İlerleme eşitlemeyle dışarıdan değişti (ekran yenilensin, köprü yazılsın).
  void Function()? veriDegisti;
  /// Penceresiz (arka plan) çalışma: ilerleme değişmedikçe arkadaşlara "son görülme" gönderilmez.
  bool sessiz = false;
  Future<bool>? _esitIs;
  int _esitAt = 0;

  /// Sunucudaki yedeği al, bu cihazın ilerlemesiyle birleştir (birlestir.dart), sonucu iki tarafa da yaz.
  /// force değilse 20 sn'de en çok bir kez. Dönen: bu cihazın ilerlemesi değişti mi.
  Future<bool> esitle([bool force = false]) {
    if (account() == null) return Future.value(false);
    if (!force && _esitIs == null && ago(_esitAt) < 20000) return Future.value(false);
    return _esitIs ??= _esitle().whenComplete(() { _esitIs = null; _esitAt = simdi(); });
  }

  Future<bool> _esitle() async {
    dynamic b = await rpc('get_backup', {});
    if (b is! Map) {   // yedek yok ya da bu giriş hesaba bağlı değil: özet göndermek bağı sınar (rpc yeniden bağlar)
      await rpc('push_stats', {'p': stats()});
      b = await rpc('get_backup', {});
    }
    final uzak = b is Map && b['keys'] is Map ? Map<String, dynamic>.from(b['keys'] as Map) : null;
    final uzakSifir = b is Map ? sayiOf(b['sifir']) : 0;
    final yerel = snapshot()['keys'] as Map<String, dynamic>;
    final son = birlestir(yerel, sifirDamgasi(), uzak, uzakSifir);
    var degisti = false;
    for (final k in BKEYS) {
      final yeni = son.keys[k], eski = yerel[k];
      if (kanonik(yeni) == kanonik(eski)) continue;
      degisti = true;
      if (yeni == null) { try { depo.removeItem(k); } catch (_) {} } else { SRS.yaz(k, jsonEncode(yeni)); }
    }
    if (son.sifir != sifirDamgasi()) { setJ(SIFK, son.sifir); degisti = true; }
    if (degisti) {
      SRS.reload();
      log('hesap', {'a': 'esitlendi'});
      hatirlatSoon();
      try { veriDegisti?.call(); } catch (_) {}
    }
    final h = '${_hash(jsonEncode(son.keys))}';
    if (uzak == null || uzakSifir != son.sifir || kanonik(uzak) != kanonik(son.keys)) {
      await rpc('push_backup', {'p': {'v': 1, 't': simdi(), 'sifir': son.sifir, 'keys': son.keys}});
    }
    final y = _harita(YKEY);
    y['b'] = h;
    y['bAt'] = simdi();
    setJ(YKEY, y);
    if (degisti || !sessiz) pushStats(degisti).catchError((_) => false);
    return degisti;
  }

  /// İlerlemeyi sıfırla (kutular, günlük sayılar, sınav oturumları); hesap, arkadaşlar ve ayarlar kalır. Sıfırlama
  /// damgası sayesinde aynı hesaptaki öteki cihazlar da ilk eşitlemede sıfırlanır.
  Future<void> ilerlemeyiSifirla() async {
    SRS.reset();
    try { depo.removeItem(OTK); } catch (_) {}
    setJ(SIFK, simdi());
    log('hesap', {'a': 'sifirla'});
    hatirlatSoon();
    if (account() == null) return;
    await esitle(true);
    await pushStats(true);
  }

  /// Bir günün çalışma süresini sil (yalnız kart cevabı olmayan gün; ör. deneme sırasında oluşmuş kayıt). Önce
  /// eşitlenir (olmazsa hata, hiçbir şey silinmez), sonra gün silinip damga yenilenir: öteki cihazlar bu hâli olduğu
  /// gibi alır, silinen gün geri gelmez. Dönen: silindi mi.
  Future<bool> gunSil(int gun) async {
    if (account() != null) await esitle(true);
    final dl = _harita(GUNK), e = dl['$gun'];
    if (e is! Map || sayiOf(e['n']) > 0 || sayiOf(e['k']) > 0) return false;
    dl.remove('$gun');
    setJ(GUNK, dl);
    setJ(SIFK, simdi());
    log('hesap', {'a': 'gun_sil', 'g': gun});
    if (account() != null) await esitle(true);
    return true;
  }

  /// Özet: değiştiyse dakikada en çok bir kez; değişmese de 10 dk'da bir ("son görülme" için).
  Future<bool> pushStats(bool force) async {
    if (account() == null) return false;
    final st = stats(), s = jsonEncode(st);
    var y = _harita(YKEY);
    final age = simdi() - sayiOf(y['sAt']);
    if (!force && (age < 60000 || (y['s'] == s && age < 600000))) return false;
    await rpc('push_stats', {'p': st});
    y = _harita(YKEY);
    y['s'] = s;
    y['sAt'] = simdi();
    setJ(YKEY, y);
    return true;
  }

  /// Yedek: değiştiyse ve son yedekten 5 dk geçtiyse.
  Future<bool> pushBackup(bool force) async {
    if (account() == null) return false;
    final data = snapshot(), h = '${_hash(jsonEncode(data['keys']))}';
    var y = _harita(YKEY);
    if (y['b'] == h) return false;
    if (!force && simdi() - sayiOf(y['bAt']) < 300000) return false;
    await rpc('push_backup', {'p': data});
    y = _harita(YKEY);
    y['b'] = h;
    y['bAt'] = simdi();
    setJ(YKEY, y);
    return true;
  }

  // ---------------- kullanım kayıtları → sunucu ----------------
  String? kayitIzni() { final v = getJ(IZINK, null); return v == 'evet' || v == 'hayir' ? v as String : null; }

  void kayitIzniAyarla(bool evet) {
    if (evet && kayitIzni() != 'evet') {   // "evet" anından önceki olaylar gönderilmez
      final g = _harita(GKEY);
      g['s'] = sayiOf(g['s']) > L.sira() ? sayiOf(g['s']) : L.sira();
      setJ(GKEY, g);
    }
    setJ(IZINK, evet ? 'evet' : 'hayir');
    log('ayar', {'kayit_izni': evet ? 1 : 0});
  }

  Future<Object>? _logIs;
  /// Dönen: false (gitmedi) ya da gönderilen olay sayısı.
  Future<Object> pushLogs([bool force = false]) {
    _logIs ??= _sendLogs(force).catchError((_) => false as Object).whenComplete(() => _logIs = null);
    return _logIs!;
  }

  Future<Object> _sendLogs(bool force) async {
    if (account() == null || kayitIzni() != 'evet') return false;
    var g = _harita(GKEY);
    if (!force && ((g['hata'] != null && ago(g['hata']) < 1800000) || ago(g['at']) < 120000)) return false;
    final top = L.sira(), ev = L.events(), sent = sayiOf(g['s']) < top ? sayiOf(g['s']) : top;
    final u = (top - sent) < ev.length ? top - sent : ev.length;
    if (u <= 0) return 0;
    final list = ev.sublist(ev.length - u), first = top - u + 1;
    var i = 0, n = 0;
    while (i < list.length) {
      final part = <dynamic>[];
      var size = 0;
      while (i < list.length && part.length < LOG_PARCA) {
        var e = list[i];
        var b = _bytes(jsonEncode(e));
        if (b > 8000) { e = [e[0], e[1], {'kesik': b}]; b = 40; }
        if (part.isNotEmpty && size + b > LOG_BAYT) break;
        part.add(e);
        size += b + 1;
        i++;
      }
      final s0 = first + i - part.length;
      try {
        await rpc('push_logs', {'p': {'kimlik': L.uid(), 'sira': s0, 'toplam': top, 'surum': surum, 'cihaz': cihaz.length > 300 ? cihaz.substring(0, 300) : cihaz, 'olaylar': part}});
      } catch (er) {
        g = _harita(GKEY);
        g['hata'] = simdi();
        final m = er.toString();
        g['m'] = m.length > 100 ? m.substring(0, 100) : m;
        setJ(GKEY, g);
        return false;
      }
      n += part.length;
      g = _harita(GKEY);
      g['s'] = s0 + part.length - 1;
      g['at'] = simdi();
      g.remove('hata');
      g.remove('m');
      setJ(GKEY, g);
    }
    return n;
  }

  LogDurumu? logDurum() {
    if (account() == null || kayitIzni() != 'evet') return null;
    final g = _harita(GKEY), top = L.sira();
    final gs = sayiOf(g['s']) < top ? sayiOf(g['s']) : top;
    final b = (top - gs) < L.count() ? top - gs : L.count();
    return LogDurumu(b < 0 ? 0 : b, sayiOf(g['at']), sayiOf(g['hata']));
  }

  // Cevaptan sonra (force: sınav bitti → özet hemen; withBackup: yedek de, 5 dk'da bir).
  Object? _syncTimer;
  void syncSoon(bool force, [bool withBackup = false]) {
    hatirlatSoon();   // bugünün seri hatırlatması kalksın, tekrar sayıları güncellensin
    if (account() == null) return;
    if (_syncTimer != null) iptal(_syncTimer);
    _syncTimer = zamanla(() {
      pushStats(force).catchError((e) { if (!(e is HesapHatasi && e.net)) log('hesap_hata', {'f': 'ozet', 'm': _kisa(e)}); return false; });
      if (withBackup) esitle(false).catchError((e) { if (!(e is HesapHatasi && e.net)) log('hesap_hata', {'f': 'yedek', 'm': _kisa(e)}); return false; });
    }, force ? 300 : 1500);
  }

  String _kisa(Object e) { final m = e.toString(); return m.length > 120 ? m.substring(0, 120) : m; }

  /// Uygulama açılınca: hatırlatmalar; hesap varsa özet (gerekirse), son gönderimden 10 dk geçtiyse kayıtlar ve
  /// arkadaş bildirim ayarları.
  void acilis() {
    hatirlatmaPlanla(false);
    if (account() == null) return;
    esitle(true).catchError((e) { if (!(e is HesapHatasi && e.net)) log('hesap_hata', {'f': 'esitle', 'm': _kisa(e)}); return false; })
        .whenComplete(() => syncSoon(false, false));
    if (ago(_harita(GKEY)['at']) > 600000) pushLogs(false);
    bildirimKur(false);
  }

  /// Uygulama arka plana geçince: hatırlatmalar; özet, (değiştiyse) yedek ve yeni kayıtlar.
  void arkaPlan() {
    hatirlatmaPlanla(false);
    if (account() == null) return;
    pushStats(false).catchError((_) => false);
    esitle(true).catchError((_) => false);   // kısa çalışma da gitsin (20 sn sınırı burada uygulanmaz)
    pushLogs(false);
  }

  // ---------------- bildirimler ----------------
  Map<String, dynamic> _nget() => _harita(NKEY);
  Map<String, dynamic> _nset(void Function(Map<String, dynamic>) f) { final n = _nget(); f(n); setJ(NKEY, n); return n; }

  /// Bildirim ayarları (varsayılanlarla).
  Map<String, dynamic> bildirimAyar() {
    final n = _nget();
    if (n['kapali'] != null) {
      if (n['kapali'] is Map && n['kapali']['arkadas'] == true) _bilAyarYaz({'arkadas': false});
      _nset((x) => x.remove('kapali'));
    }
    final st = _harita(SETK), b = st['bildirim'] is Map ? st['bildirim'] as Map : const {}, a = <String, dynamic>{};
    BVAR.forEach((k, v) { a[k] = b.containsKey(k) ? b[k] : v; });
    for (final k in ['seri', 'tekrar', 'arkadas', 'durt']) { a[k] = a[k] != false; }
    if (!saatOk(a['seriSaat'])) a['seriSaat'] = BVAR['seriSaat'];
    if (!saatOk(a['tekrarSaat'])) a['tekrarSaat'] = BVAR['tekrarSaat'];
    return a;
  }

  void _bilAyarYaz(Map<String, dynamic> p) {
    final st = _harita(SETK);
    final b = st['bildirim'] is Map<String, dynamic> ? st['bildirim'] as Map<String, dynamic> : <String, dynamic>{};
    b.addAll(p);
    st['bildirim'] = b;
    setJ(SETK, st);
  }

  /// Uygulamada görülen en yeni istek/dürtme zamanı (sunucunun metni aynen).
  String? _sonIstek(Object? d) {
    String? m;
    if (d is! Map) return null;
    final l = [...(d['incoming'] is List ? d['incoming'] as List : const []), ...(d['durtmeler'] is List ? d['durtmeler'] as List : const [])];
    for (final r in l) {
      if (r is Map && r['at'] is String) {
        final t = DateTime.tryParse(r['at']);
        if (t != null && (m == null || t.isAfter(DateTime.parse(m)))) m = r['at'] as String;
      }
    }
    return m;
  }

  Future<bool>? _nIs;
  /// Kur: anahtar yoksa (ya da yeni=true) sunucudan al, yerel koda ver. Aynı anda tek: sonraki çağrı sıraya girer.
  Future<bool> bildirimKur(bool yeni) {
    Future<bool> run() => _bkur(yeni);
    final me = (_nIs != null ? _nIs!.then((_) => run(), onError: (_) => run()) : run()).catchError((_) => false);
    _nIs = me;
    me.then((_) { if (_nIs == me) _nIs = null; });
    return me;
  }

  Future<bool> _bkur(bool yeni) async {
    if (B == null || account() == null) return false;
    final a = bildirimAyar();
    if (a['arkadas'] != true && a['durt'] != true) { try { await B!.disable(); } catch (_) {} return false; }   // ikisi de kapalı
    var n = _nget();
    if (yeni || n['anahtar'] == null) {
      if (!yeni && n['hata'] != null && ago(n['hata']) < 1800000) return false;
      dynamic r;
      try {
        r = await rpc('bildirim_anahtari', {});
      } catch (_) {
        _nset((x) => x['hata'] = simdi());
        return false;
      }
      if (r is! Map || r['anahtar'] == null) return false;
      n = _nset((x) { x['anahtar'] = r['anahtar']; x.remove('hata'); });
    }
    final res = await B!.configure({'url': URL, 'key': KEY, 'secret': n['anahtar'], 'son': _sonIstek(cachedDashboard()), 'arkadas': a['arkadas'], 'durt': a['durt']});
    if (res['gecersiz'] == true) {   // sunucu bu anahtarı artık tanımıyor (hesap taşındı): yenisini al (bir kez)
      _nset((x) => x.remove('anahtar'));
      return yeni ? false : _bkur(true);
    }
    return true;
  }

  /// Hesap açıldı / taşındı / oturum kurtarma koduyla yenilendi: (gerekirse yeni anahtarla) yeniden kur.
  void bildirimHesapDegisti(bool yeniAnahtar) {
    if (yeniAnahtar) _nset((x) => x.remove('anahtar'));
    bildirimKur(yeniAnahtar);
  }

  void _bildirimGordu(Object? d) {
    final sn = _sonIstek(d);
    if (B != null && sn != null) { B!.seen(sn).catchError((_) {}); }
  }

  // ---- seri / tekrar hatırlatmaları (yerel) ----
  static String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static int _saatte(DateTime d, String hhmm) =>
      DateTime(d.year, d.month, d.day, int.parse(hhmm.substring(0, 2)), int.parse(hhmm.substring(3, 5))).millisecondsSinceEpoch;

  int _seriBitis(Map DL, int d) {
    var n = 0;
    while (DL['$d'] is Map && sayiOf((DL['$d'] as Map)['n']) > 0) { n++; d--; }
    return n;
  }

  /// Önümüzdeki hatırlatmalar — "bundan sonra hiç çalışılmazsa" varsayımıyla: seri (o gün çalışılmadıysa) ve tekrar
  /// (o gün vadesi gelmiş kelime varsa), ayarlı saatlerde. Yalnız şu andan sonraki ve en çok 3 gün içindekiler.
  List<Map<String, dynamic>> hatirlatmaPlani(int now) {
    final a = bildirimAyar(), T = SRS.today(), R = SRS.records(), DL = SRS.daily(), b = DateTime.fromMillisecondsSinceEpoch(now);
    final out = <Map<String, dynamic>>[];
    void ekle(String tip, String gun, int at, String metin, String baslik) {
      if (at > now && at - now <= UFUK) out.add({'id': '$tip-$gun', 'tip': tip, 'gun': gun, 'at': at, 'baslik': baslik, 'metin': metin, 'hedef': 'kartlar.html?exam=1'});
    }
    for (var i = 0; i <= 3; i++) {
      final d = DateTime(b.year, b.month, b.day + i), g = T + i, gs = _ymd(d);
      if (a['seri'] == true && !(DL['$g'] is Map && sayiOf((DL['$g'] as Map)['n']) > 0)) {
        final sr = _seriBitis(DL, g - 1);
        ekle('seri', gs, _saatte(d, a['seriSaat']), sr >= 1 ? '🔥 $sr günlük serin bozulmasın! Bugün henüz çalışmadın.' : '📖 Bugün henüz çalışmadın. Birkaç kelimeyle başla!', 'Seri hatırlatma');
      }
      if (a['tekrar'] == true) {
        var n = 0;
        R.forEach((k, r) { if (r is Map && sayiOf(r['due']) <= g) n++; });
        if (n > 0) ekle('tekrar', gs, _saatte(d, a['tekrarSaat']), '📚 Bugün $n kelimenin tekrar zamanı geldi.', 'Tekrar zamanı');
      }
    }
    out.sort((x, y) => (x['at'] as int).compareTo(y['at'] as int));
    return out;
  }

  /// Planı yerel koda ver (öncekinin yerine). Değişmediyse 6 saatte bir tazelenir. force: ayar değişti.
  Object? _hatTimer;
  bool hatirlatmaPlanla(bool force) {
    if (_hatTimer != null) { iptal(_hatTimer); _hatTimer = null; }
    if (B == null) return false;
    final items = hatirlatmaPlani(simdi()), h = jsonEncode(items), x = _harita(HKEY);
    if (!force && x['h'] == h && ago(x['at']) < 21600000) return false;
    B!.planla(items).then((_) => setJ(HKEY, {'h': h, 'at': simdi()})).catchError((_) {});
    return true;
  }

  void hatirlatSoon() {
    if (_hatTimer != null) iptal(_hatTimer);
    _hatTimer = zamanla(() => hatirlatmaPlanla(false), 1500);
  }

  // ---- izin + Ayarlar ----
  /// Bildirim izni: hesap açılınca bir kez, karar verilmemişse sorulur (Android 13+).
  Future<void> izinIlk() async {
    if (B == null || _nget()['izin'] != null) return;
    _nset((x) => x['izin'] = 1);
    try {
      if (await B!.permission() == 'prompt') {
        final q = await B!.requestPermission();
        log('bildirim', {'a': 'izin', 'd': q});
      }
    } catch (_) {}
  }

  /// Ayarlar → "İzin ver": sorulabiliyorsa sor, değilse telefonun bildirim ayarlarını aç.
  Future<String?> bildirimIzinIste() async {
    if (B == null) return null;
    _nset((x) => x['izin'] = 1);
    try {
      var d = await B!.permission();
      if (d == 'prompt') {
        // İzin kalıcı reddedildiyse telefon pencere göstermeden hemen "hayır" der: o zaman ayarları aç.
        final t0 = DateTime.now().millisecondsSinceEpoch;
        d = await B!.requestPermission();
        log('bildirim', {'a': 'izin', 'd': d});
        if (d != 'granted' && DateTime.now().millisecondsSinceEpoch - t0 < 400) await B!.openSettings();
      } else if (d != 'granted') {
        await B!.openSettings();
      }
      return d;
    } catch (_) {
      return null;
    }
  }

  /// Bildirimlerin gelmesi için gereken izinler: bildirim izni, otomatik başlatma (yalnız uygulamaları kendiliğinden
  /// kapatan markalarda).
  Future<KurulumDurumu?> kurulumDurum() async {
    if (B == null) return null;
    Map<String, dynamic> c = {};
    String? izin;
    final k = _harita(KKEY);
    try { c = await B!.cihaz(); } catch (_) {}
    try { izin = await B!.permission(); } catch (_) {}
    final adim = [KurulumAdimi('izin', 'Bildirim izni', 'Bildirim gösterebilmesi için.', izin == 'granted', 'İzin ver')];
    if (c['otobas'] == true) adim.add(KurulumAdimi('otobas', 'Otomatik başlatma', "Açılan listede Thousand'ı aç.", k['otobas'] != null, 'Aç'));
    return KurulumDurumu(adim, (c['marka'] ?? '').toString());
  }

  Future<String> kurulumAdim(String id) async {
    if (B == null) return '';
    try {
      log('kurulum', {'a': id});
      if (id == 'izin') { await bildirimIzinIste(); return ''; }
      if (id == 'otobas') {
        final r = await B!.otomatikBaslatma();
        final k = _harita(KKEY);
        k['otobas'] = 1;
        setJ(KKEY, k);
        return r;
      }
    } catch (_) {}
    return '';
  }

  /// Kurulum penceresi kendiliğinden bir kez: gösterilecekse işaretler ve true döner.
  Future<bool> kurulumGosterilsin() async {
    final d = await kurulumDurum(), k = _harita(KKEY);
    if (d == null || k['goster'] != null || d.tamam) return false;
    k['goster'] = 1;
    setJ(KKEY, k);
    return true;
  }

  Future<BildirimDurumu> bildirimDurum() async {
    String? izin;
    if (B != null) { try { izin = await B!.permission(); } catch (_) {} }
    return BildirimDurumu(B != null, account() != null, izin, bildirimAyar());
  }

  /// Ayarlar: bildirim ayarlarından birini değiştir, ör. {seri: false}, {tekrarSaat: "10:30"}, {durt: true}.
  Future<bool> bildirimAyarla(Map<String, dynamic> p) async {
    if (p['seriSaat'] != null && !saatOk(p['seriSaat'])) p.remove('seriSaat');
    if (p['tekrarSaat'] != null && !saatOk(p['tekrarSaat'])) p.remove('tekrarSaat');
    _bilAyarYaz(p);
    log('ayar', {'bildirim': p});
    if (B == null) return false;
    if (p.containsKey('seri') || p.containsKey('tekrar') || p.containsKey('seriSaat') || p.containsKey('tekrarSaat')) hatirlatmaPlanla(true);
    if (p.containsKey('arkadas') || p.containsKey('durt')) await bildirimKur(false);   // ikisi de kapalıysa kontrol durur
    if (p.values.any((v) => v == true)) {
      try { if (await B!.permission() == 'prompt') await bildirimIzinIste(); } catch (_) {}
    }
    return true;
  }

  // ---------------- arkadaşlar ----------------
  Future<Map<String, dynamic>?> dashboard() async {
    final d = await rpc('dashboard', {});
    if (d is Map<String, dynamic>) {
      d['at'] = simdi();
      setJ(PKEY, d);
      _bildirimGordu(d);
      return d;
    }
    return null;
  }

  Map<String, dynamic>? cachedDashboard() { final v = getJ(PKEY, null); return v is Map<String, dynamic> ? v : null; }
  Future<dynamic> sendRequest(String code) => rpc('send_request', {'p_code': code});
  Future<dynamic> respond(String id, bool ok) => rpc('respond_request', {'p_from': id, 'p_accept': ok});
  Future<dynamic> cancel(String id) => rpc('cancel_request', {'p_to': id});
  Future<dynamic> removeFriend(String id) => rpc('remove_friend', {'p_friend': id});
  /// Dürt: {ok, msg: gonderildi | bugun_durttun | arkadas_degil, nick?} (günde bir kez, sunucu sınırlar).
  Future<dynamic> durt(String id) => rpc('durt', {'p_friend': id});
}
