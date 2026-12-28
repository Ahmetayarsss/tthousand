/*
 * srs.dart — Kelime bazlı aralıklı tekrar (kutu sistemi). Eski uygulamadaki srs.js'in birebir karşılığı; kayıtların
 * biçimi ve anahtarları (ox3000_*) aynıdır (eski sürümden gelen ilerleme olduğu gibi okunur). test/srs_test.dart denetler.
 *
 * Her kelimenin seviyesi:
 *   0 = yeni (hiç sınavda cevaplanmadı, kayıt yok)
 *   1, 2, 3 = öğreniliyor (kutular)
 *   4, 5, 6, 7 = olgun (3. kutuyu geçti; her doğru cevapta aralığı uzar)
 * Aralıklar (gün): 1 → 1, 2 → 3, 3 → 7; olgun 4 → 7, 5 → 14, 6 → 30, 7 → 60.
 *
 * Sınavda cevap:
 *   yeni kelime: doğru → 2, yanlış → 1 (artık döngüde, yeni sayılmaz)
 *   döngüdeki:   doğru → bir üst (en çok 7, orada kalır), yanlış → bir alt (en az 1;
 *                olgun hangi seviyede olursa olsun → 2, Kutu 3 gibi)
 *   Yanlışta o anki yön (en2tr/tr2en) kilitlenir; doğruda kilit kalkar.
 *
 * Çok anlamlı kelime (tr'de ";" ile ayrılan anlamlar): kelime yine tek kutu, anlamlar ayrı ayrı sorulur
 * (answerMeaning). Turda sorulan anlamların hepsi cevaplanmadan kutu değişmez: hepsi doğru → üst kutu; biri bile
 * yanlış → alt kutu, doğru bilinenler "normalde çıkacağı kutu"ya park edilir (kayıtta pk: {anlamNo: kutu}) ve
 * kelime o kutuya gelene kadar sorulmaz. Turun cevapları karar verilene dek PARKEY'de durur (yarım kalan sınav).
 *
 * Sınav kuyruğu: önce vadesi gelen tekrarlar (yüksek kutu önce, aynı kutudakiler karışık), sonra "tur" (batch)
 * yeni kelimeleri karışık. Tur, başladığı anda ana sayfadaki listenin (ayarlardaki kelime sayısı kadar)
 * kopyasıdır; sınav bırakılıp yeniden açılınca kalan tur kelimeleriyle devam eder, hepsi cevaplanınca bir
 * sonraki sınavda yeni tur (listenin o anki hali) başlar.
 *
 * Günler yerel saatle gece 00:00'da değişir. Anahtar: "grupNo|kelime" (aynı kelime birden fazla grupta geçebilir).
 */
import 'dart:convert';
import 'dart:math';

import 'depo.dart';
import 'kelime.dart';
import 'log.dart';

const int gunMs = 86400000;

class KatalogOge {
  final String k, lv;
  final int g;
  const KatalogOge(this.k, this.lv, this.g);
}

class CevapSonucu {
  final int from, to, due;
  List<int> yanlis = const [];
  CevapSonucu(this.from, this.to, this.due);
}

class Sayilar {
  int mature = 0, learning = 0, fresh = 0, total = 0;
}

class Gelistirici {
  final bool on;
  final int off;
  const Gelistirici(this.on, this.off);
}

class SinavKuyrugu {
  final List<String> reviews, news;
  SinavKuyrugu(this.reviews, this.news);
}

class YaziliSonuc {
  final bool ok;
  final List<bool> marks;
  YaziliSonuc(this.ok, this.marks);
}

int sayiOf(dynamic v, [int d = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? d;
  if (v is bool) return v ? 1 : 0;
  return d;
}

class Srs {
  static const List<int> IV = [0, 1, 3, 7, 7, 14, 30, 60];   // seviye → aralık (gün)
  static const int BMAX = 7;
  static const List<String> LV = ['A1', 'A2', 'B1', 'B2', 'C1'];
  static const KEY = 'ox3000_srs_v1', SETK = 'ox3000_settings_v1', DEVK = 'ox3000_dev_v1';
  static const BKEY = 'ox3000_exam_batch_v1', DAYK = 'ox3000_daily_v1', PARKEY = 'ox3000_parca_v1';
  static const int LMIN = 5, LMAX = 300, LDEF = 20;

  final Depo depo;
  final Random rnd;
  final int Function() saat;
  OxLog? log;
  /// İlerleme diske/depoya yazılamadı: kullanıcıya bir kez görünür uyarı (uygulama bağlar).
  void Function()? kayitUyarisi;

  List<KatalogOge> _cat = [];
  Map<String, int> _idx = {};
  Map<String, dynamic>? _st;
  Object? sonKayitHatasi;
  bool _uyarildi = false;

  Srs(this.depo, {Random? rnd, int Function()? saat})
      : rnd = rnd ?? Random(),
        saat = saat ?? (() => DateTime.now().millisecondsSinceEpoch);

  dynamic getJ(String k, dynamic d) {
    try {
      final s = depo.getItem(k);
      if (s == null) return d;
      final v = jsonDecode(s);
      return v ?? d;
    } catch (e) {
      return d;
    }
  }

  bool setJ(String k, dynamic v) => yaz(k, jsonEncode(v));

  Map<String, dynamic> _harita(String k) {
    final v = getJ(k, <String, dynamic>{});
    return v is Map<String, dynamic> ? v : <String, dynamic>{};
  }

  /// Kalıcı yazma. Olmazsa önce kullanım kaydını kısaltıp (log.yerAc) yer açar ve tekrar dener; yine olmazsa
  /// kullanıcıya görünür uyarı verir ve kayda yazar. Dönen: yazıldı mı.
  bool yaz(String k, String metin) {
    try {
      depo.setItem(k, metin);
      return true;
    } catch (e) {
      sonKayitHatasi = e;
    }
    try {
      if (log != null && log!.yerAc()) {
        depo.setItem(k, metin);
        sonKayitHatasi = null;
        return true;
      }
    } catch (e) {
      sonKayitHatasi = e;
    }
    kayitHatasi(k, sonKayitHatasi);
    return false;
  }

  void kayitHatasi(String k, Object? e) {
    try {
      log?.add('hata', {'f': 'kayit', 'k': k, 'm': e.toString().substring(0, min(80, e.toString().length))});
    } catch (_) {}
    if (_uyarildi) return;
    _uyarildi = true;
    final f = kayitUyarisi;
    if (f != null) f();
  }

  List<T> shuffle<T>(List<T> a) {
    for (var i = a.length - 1; i > 0; i--) {
      final j = rnd.nextInt(i + 1);
      final x = a[i];
      a[i] = a[j];
      a[j] = x;
    }
    return a;
  }

  // ---- geliştirici modu: on = açık, off = gün kaydırma ----
  Gelistirici _devStored() {
    final d = _harita(DEVK);
    return Gelistirici(d['on'] == true, sayiOf(d['off']));
  }

  Gelistirici dev() {
    final d = _devStored();
    return d.on ? d : const Gelistirici(false, 0);
  }

  void setDev({bool? on, int? off}) {
    final s = _devStored(), d = <String, dynamic>{'on': s.on, 'off': s.off};   // eski alanlar (ör. noCheat) düşer
    if (on != null) d['on'] = on;
    if (off != null) d['off'] = off;
    setJ(DEVK, d);
  }

  int now() => saat() + dev().off * gunMs;

  // ---- genel ayarlar (ox3000_settings_v1) ----
  dynamic opt(String k, dynamic d) {
    final s = _harita(SETK);
    return s.containsKey(k) ? s[k] : d;
  }

  T setOpt<T>(String k, T v) {
    final s = _harita(SETK);
    s[k] = v;
    setJ(SETK, s);
    return v;
  }

  int listSize() {
    final n = sayiOf(_harita(SETK)['listN']);
    return n >= LMIN && n <= LMAX ? n : LDEF;
  }

  int setListSize(int n) {
    n = max(LMIN, min(LMAX, n));
    final s = _harita(SETK);
    s['listN'] = n;
    setJ(SETK, s);
    try { depo.removeItem(BKEY); } catch (_) {}   // yarım tur yeni sayıyla yeniden kurulsun
    return n;
  }

  Map<String, dynamic> _load() {
    if (_st != null) return _st!;
    dynamic v;
    try { v = jsonDecode(depo.getItem(KEY) ?? '{}'); } catch (_) { v = {}; }
    _st = v is Map<String, dynamic> ? v : <String, dynamic>{};
    return _st!;
  }

  bool _save() => yaz(KEY, jsonEncode(_st));

  int today([int? zaman]) {
    final ms = zaman ?? now();
    final ofs = DateTime.fromMillisecondsSinceEpoch(ms).timeZoneOffset.inMilliseconds;
    return ((ms + ofs) / gunMs).floor();
  }

  static String key(int no, String w) => '$no|$w';

  void setCatalog(List<KatalogOge> list) {
    _cat = list;
    _idx = {for (var i = 0; i < list.length; i++) list[i].k: i};
  }

  /// Gruplardan katalog. Aynı grupta aynı kelime ikinci kez geçerse anahtara "|2" eklenir; anahtar kelimeye (k) iliştirilir.
  static List<KatalogOge> catalogFromGroups(List<Grup> groups) {
    final out = <KatalogOge>[];
    for (var g = 0; g < groups.length; g++) {
      final G = groups[g], seen = <String, int>{};
      for (final it in G.items) {
        var k = key(G.no, it.w);
        if (seen.containsKey(k)) {
          seen[k] = seen[k]! + 1;
          k = '$k|${seen[k]}';
        } else {
          seen[k] = 1;
        }
        it.k = k;
        out.add(KatalogOge(k, G.level, g));
      }
    }
    return out;
  }

  Map<String, dynamic>? rec(String k) {
    final r = _load()[k];
    return r is Map<String, dynamic> ? r : null;
  }

  int level(String k) { final r = rec(k); return r == null ? 0 : sayiOf(r['b']); }
  bool isNew(String k) => rec(k) == null;
  bool isDue(String k, [int? zaman]) { final r = rec(k); return r != null && sayiOf(r['due']) <= today(zaman); }
  String? dirOf(String k) { final r = rec(k); final d = r?['d']; return d is String && d.isNotEmpty ? d : null; }

  /// Sınav cevabı. dir: o an sorulan yön (yanlışsa kilitlenir).
  CevapSonucu answer(String k, bool ok, String? dir, [int? zaman, bool kartSayildi = false]) {
    final s = _load(), t = today(zaman);
    var r = s[k] is Map<String, dynamic> ? s[k] as Map<String, dynamic> : null;
    final from = r != null ? sayiOf(r['b']) : 0;
    int to;
    if (r == null) {
      to = ok ? 2 : 1;
      r = {'b': to, 'n': 0, 'l': 0, 'f': t};
    } else {
      to = ok ? min(BMAX, sayiOf(r['b']) + 1) : max(1, min(sayiOf(r['b']), 3) - 1);
      r['b'] = to;
    }
    if (ok) {
      r['n'] = sayiOf(r['n']) + 1;
      r.remove('d');
    } else {
      r['l'] = sayiOf(r['l']) + 1;
      if (dir != null && dir.isNotEmpty) r['d'] = dir;
    }
    r['due'] = t + IV[to];
    r['a'] = t;
    s[k] = r;
    _save();
    final dl = _harita(DAYK);
    final e = dl['$t'] is Map<String, dynamic> ? dl['$t'] as Map<String, dynamic> : <String, dynamic>{'n': 0, 'ok': 0, 'nw': 0};
    dl['$t'] = e;
    e['n'] = sayiOf(e['n']) + 1;
    if (ok) e['ok'] = sayiOf(e['ok']) + 1;
    if (from == 0) e['nw'] = sayiOf(e['nw']) + 1;
    if (!kartSayildi) e['k'] = sayiOf(e['k']) + 1;
    setJ(DAYK, dl);
    return CevapSonucu(from, to, sayiOf(r['due']));
  }

  // ---- çok anlamlı kelimeler ----
  List<String> meanings(Kelime item) =>
      item.tr.split(';').map((m) => m.trim()).where((m) => alts(m).isNotEmpty).toList();

  List<int> _turAnlamlari(Map<String, dynamic>? r, int n) {
    final pk = (r?['pk'] is Map) ? r!['pk'] as Map : const {};
    final b = r != null ? sayiOf(r['b']) : 0;
    final out = <int>[];
    for (var i = 0; i < n; i++) {
      if (!(pk.containsKey('$i') && sayiOf(pk['$i']) > b)) out.add(i);
    }
    if (out.isEmpty) { for (var i = 0; i < n; i++) { out.add(i); } }   // veri değiştiyse: hepsi
    return out;
  }

  List<int> pendingMeanings(String k, int n) {
    final pa = _harita(PARKEY);
    final p = pa[k] is Map ? pa[k] as Map : const {};
    return _turAnlamlari(rec(k), n).where((i) => !p.containsKey('$i')).toList();
  }

  /// Bir anlamın cevabı (n: kelimenin anlam sayısı). Tur bitmediyse null; bittiyse karar (answer'ın sonucu ve
  /// yanlış bilinen anlamlar).
  CevapSonucu? answerMeaning(String k, int i, bool ok, int n, [int? zaman]) {
    final pa = _harita(PARKEY);
    final p = pa[k] is Map<String, dynamic> ? pa[k] as Map<String, dynamic> : <String, dynamic>{};
    pa[k] = p;
    final r0 = rec(k), tur = _turAnlamlari(r0, n);
    p['$i'] = ok ? 1 : 0;
    final dl = _harita(DAYK), t = today(zaman);
    final e = dl['$t'] is Map<String, dynamic> ? dl['$t'] as Map<String, dynamic> : <String, dynamic>{'n': 0, 'ok': 0, 'nw': 0};
    dl['$t'] = e;
    e['k'] = sayiOf(e['k']) + 1;
    setJ(DAYK, dl);
    if (tur.any((j) => !p.containsKey('$j'))) { setJ(PARKEY, pa); return null; }
    final hepsi = tur.every((j) => sayiOf(p['$j']) == 1);
    final from = r0 != null ? sayiOf(r0['b']) : 0;
    final hedef = from != 0 ? min(BMAX, from + 1) : 2;   // hepsi doğru olsaydı çıkacağı kutu
    final res = answer(k, hepsi, 'tr2en', zaman, true);
    final r = _load()[k] as Map<String, dynamic>;
    final pk = r['pk'] is Map<String, dynamic> ? r['pk'] as Map<String, dynamic> : <String, dynamic>{};
    if (hepsi) {
      pk.removeWhere((j, v) => sayiOf(v) <= sayiOf(r['b']));
    } else {
      for (final j in tur) { if (sayiOf(p['$j']) == 1) pk['$j'] = hedef; }
    }
    if (pk.isNotEmpty) { r['pk'] = pk; } else { r.remove('pk'); }
    _save();
    pa.remove(k);
    setJ(PARKEY, pa);
    res.yanlis = tur.where((j) => sayiOf(p['$j']) != 1).toList();
    return res;
  }

  /// Vadesi gelen döngü kelimeleri: yüksek seviye önce, eşitse en çok geciken, o da eşitse katalog sırası.
  List<String> dueList([int? zaman]) {
    final s = _load(), t = today(zaman), out = <String>[];
    s.forEach((k, r) { if (_idx.containsKey(k) && r is Map && sayiOf(r['due']) <= t) out.add(k); });
    out.sort((a, b) {
      final ra = s[a] as Map, rb = s[b] as Map;
      final x = sayiOf(rb['b']) - sayiOf(ra['b']);
      if (x != 0) return x;
      final y = sayiOf(ra['due']) - sayiOf(rb['due']);
      if (y != 0) return y;
      return _idx[a]! - _idx[b]!;
    });
    return out;
  }

  // ---- sona alınan gruplar (ayarlarda sona: {g: [grup no], t: değişme anı}; hesabın öteki cihazlarına da geçer) ----
  /// Yeni kelimeleri, kendi seviyesinin öteki yeni kelimelerinden sonra gelen gruplar.
  Set<int> sonaAlinan() {
    final x = _harita(SETK)['sona'];
    return x is Map && x['g'] is List ? {for (final g in x['g'] as List) sayiOf(g)} : <int>{};
  }

  void sonaAl(Iterable<int> gruplar) {
    final s = _harita(SETK);
    s['sona'] = {'g': gruplar.toList(), 't': saat()};
    setJ(SETK, s);
    try { depo.removeItem(BKEY); } catch (_) {}   // süren yeni kelime turu yeni sırayla kurulsun
  }

  /// Sıradaki yeni kelimeler (katalog sırasıyla; sona alınan gruplar seviyelerinin sonunda). n verilmezse hepsi.
  List<String> newList([int? n]) {
    final s = _load(), out = <String>[], son = sonaAlinan(), bekleyen = <String>[];
    for (var i = 0; i < _cat.length && (n == null || out.length < n); i++) {
      final x = _cat[i];
      if (bekleyen.isNotEmpty && x.lv != _cat[i - 1].lv) { out.addAll(bekleyen); bekleyen.clear(); }
      if (s.containsKey(x.k)) continue;
      (son.isNotEmpty && son.contains(int.tryParse(x.k.split('|').first)) ? bekleyen : out).add(x.k);
    }
    out.addAll(bekleyen);
    return n != null && out.length > n ? out.sublist(0, n) : out;
  }

  /// Sınav kuyruğu: tekrarlar (kutu yüksekten düşüğe, aynı kutu içinde karışık) + turun cevaplanmamış yeni kelimeleri.
  SinavKuyrugu examQueue([int? zaman]) {
    final s = _load(), t = today(zaman), by = <int, List<String>>{};
    s.forEach((k, r) {
      if (_idx.containsKey(k) && r is Map && sayiOf(r['due']) <= t) (by[sayiOf(r['b'])] ??= []).add(k);
    });
    var reviews = <String>[];
    for (var b = BMAX; b >= 1; b--) { if (by[b] != null) reviews = reviews + shuffle(by[b]!); }
    final ham = getJ(BKEY, []);
    var bt = (ham is List ? ham : []).whereType<String>().where((k) => _idx.containsKey(k) && !s.containsKey(k)).toList();
    if (bt.isEmpty) {
      bt = newList(listSize());
      setJ(BKEY, bt);
    }
    return SinavKuyrugu(reviews, shuffle(List.of(bt)));
  }

  int inCycle() => _load().keys.where((k) => _idx.containsKey(k)).length;

  /// Ana sayfadaki yeni kelime listesinde bulunan en yüksek seviye etiketi.
  String? topLevel([int? n]) {
    final l = newList(n ?? listSize());
    var best = -1;
    for (final k in l) { final j = LV.indexOf(_cat[_idx[k]!].lv); if (j > best) best = j; }
    return best < 0 ? null : LV[best];
  }

  Sayilar groupCounts(int g) {
    final s = _load(), c = Sayilar();
    for (final x in _cat) {
      if (x.g != g) continue;
      final r = s[x.k];
      c.total++;
      if (r == null) { c.fresh++; } else if (sayiOf((r as Map)['b']) >= 4) { c.mature++; } else { c.learning++; }
    }
    return c;
  }

  Sayilar totals() {
    final s = _load(), c = Sayilar()..total = _cat.length;
    for (final x in _cat) {
      final r = s[x.k];
      if (r == null) { c.fresh++; } else if (sayiOf((r as Map)['b']) >= 4) { c.mature++; } else { c.learning++; }
    }
    return c;
  }

  /// En yakın gelecek vade (gün olarak), yoksa null.
  int? nextDue([int? zaman]) {
    final s = _load(), t = today(zaman);
    int? best;
    s.forEach((k, r) {
      if (!_idx.containsKey(k) || r is! Map) return;
      final d = sayiOf(r['due']);
      if (d > t && (best == null || d < best!)) best = d;
    });
    return best == null ? null : best! - t;
  }

  // ---- Yazılı cevap kontrolü ----
  // Büyük/küçük harf, noktalama, boşluk ve Türkçe harf farkı önemsenmez; parantez içi yazılmasa da olur.
  static const Map<String, String> _isaretsiz = {
    'ş': 's', 'ç': 'c', 'ğ': 'g', 'ö': 'o', 'ü': 'u', 'â': 'a', 'î': 'i', 'û': 'u', 'á': 'a', 'à': 'a', 'ä': 'a',
    'ã': 'a', 'å': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'í': 'i', 'ì': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o',
    'ô': 'o', 'õ': 'o', 'ú': 'u', 'ù': 'u', 'ñ': 'n', 'ý': 'y', 'ÿ': 'y', 'ś': 's', 'ź': 'z', 'ż': 'z', 'ń': 'n',
    'ł': 'l', 'č': 'c', 'š': 's', 'ž': 'z', 'ř': 'r', 'ě': 'e', 'ů': 'u', 'ą': 'a', 'ę': 'e', 'ć': 'c', 'ő': 'o', 'ű': 'u',
  };
  static final RegExp _parantez = RegExp(r'\([^)]*\)');
  static final RegExp _harfDisi = RegExp(r'[^a-z0-9]');

  static String norm(String? s) {
    var x = (s ?? '').replaceAll(RegExp('[İI]'), 'i').toLowerCase().replaceAll('ı', 'i');
    x = x.replaceAll('̇', '');   // birleşen nokta (i̇)
    final b = StringBuffer();
    for (final r in x.runes) {
      final c = String.fromCharCode(r);
      if (r >= 0x300 && r <= 0x36f) continue;
      b.write(_isaretsiz[c] ?? c);
    }
    return b.toString().replaceAll(_parantez, ' ').replaceAll(_harfDisi, '');
  }

  static List<String> alts(String str) =>
      str.replaceAll(_parantez, ' ').split(RegExp('[,/]')).map(norm).where((x) => x.isNotEmpty).toList();

  /// Beklenen cevap kutuları: tr2en tek kutu (kartın kelimesi); en2tr her anlam ayrı kutu.
  static List<List<String>> answerSlots(Kelime item, String dir) {
    if (dir == 'tr2en') return [alts(item.w)];
    final out = <List<String>>[];
    for (final m in item.tr.split(';')) { final a = alts(m); if (a.isNotEmpty) out.add(a); }
    return out.isNotEmpty ? out : [[norm(item.tr)]];
  }

  static bool _fits(String? input, List<String> a) {
    final parts = (input ?? '').split(RegExp('[,/;]')).map(norm).where((x) => x.isNotEmpty).toList();
    if (parts.isEmpty) return false;
    for (final p in parts) { if (!a.contains(p)) return false; }
    return true;
  }

  static YaziliSonuc checkTyped(Kelime item, String dir, List<String> inputs) {
    final slots = answerSlots(item, dir), n = slots.length;
    final idx = List<int>.generate(n, (i) => i);
    List<bool>? bestM;
    var bestC = -1;
    void perm(int k) {
      if (k == n) {
        final m = List<bool>.generate(n, (j) => _fits(j < inputs.length ? inputs[j] : null, slots[idx[j]]));
        final c = m.where((x) => x).length;
        if (c > bestC) { bestC = c; bestM = m; }
        return;
      }
      for (var j = k; j < n; j++) {
        var t = idx[k]; idx[k] = idx[j]; idx[j] = t;
        perm(k + 1);
        t = idx[k]; idx[k] = idx[j]; idx[j] = t;
      }
    }
    perm(0);
    return YaziliSonuc(bestC == n, bestM ?? const []);
  }

  // ---- çalışma süresi (günlük kayıtta: sm = kartlarda, dm = liste/dinlemede geçen ms; b0 = günün ilk çalışma anı) ----
  static const int SURE_BOSLUK = 60000;   // iki dokunuş arası bundan uzunsa ara verilmiş sayılır, eklenmez
  int _sonDokunus = 0;

  /// Kullanıcı çalışırken her dokunuşta/tuşta çağrılır: önceki dokunuştan beri geçen süre (ara verilmediyse) bugüne eklenir.
  void sureDokun(String alan) {
    final t = saat(), fark = t - _sonDokunus;
    _sonDokunus = t;
    final dl = _harita(DAYK), g = '${today()}';
    final e = dl[g] is Map<String, dynamic> ? dl[g] as Map<String, dynamic> : <String, dynamic>{'n': 0, 'ok': 0, 'nw': 0};
    dl[g] = e;
    // İlk çalışma anı. Önceden yalnız kısa bir göz atma olduysa (1 dk'dan az, kart yok) asıl çalışmadan başlar.
    final gozAtma = sayiOf(e['n']) == 0 && sayiOf(e['k']) == 0 && sayiOf(e['sm']) + sayiOf(e['dm']) < 60000;
    if (sayiOf(e['b0']) == 0 || (gozAtma && (fark <= 0 || fark > SURE_BOSLUK))) e['b0'] = t;
    if (fark > 0 && fark <= SURE_BOSLUK) e[alan] = sayiOf(e[alan]) + fark;
    setJ(DAYK, dl);
  }

  // İstatistik için ham veriler.
  Map<String, dynamic> records() => _load();
  Map<String, dynamic> daily() => _harita(DAYK);
  String? catalogKey(int i) => i >= 0 && i < _cat.length ? _cat[i].k : null;
  int get katalogBoyu => _cat.length;

  void reset() {
    _st = {};
    for (final k in [KEY, BKEY, DAYK, PARKEY]) { try { depo.removeItem(k); } catch (_) {} }
  }

  /// Kayıtlar dışarıdan değişti (yedek yüklendi): yeniden okunsun.
  void reload() { _st = null; }
}
