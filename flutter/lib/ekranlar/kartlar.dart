/*
 * Kartlar: Test (çalışma, ilerlemeyi değiştirmez) ve Sınav (tekrar sistemi). Kurallar kartlar/oturum.dart'ta.
 *   - Deste: üstte soru kartı, arkada sıradaki 3 kart (kartlar/deste.dart).
 *   - Açma: karta dokununca (dokunulan tarafın karşı kenarı menteşe) ya da "Aç" ile; kart kıvrılarak döner
 *     (kartlar/cevirme.dart), kelime okunur.
 *   - Sınavda kuyruğun %10'u yazılı (altın kart): uygulama içi klavyeyle (masaüstünde bilgisayarın klavyesiyle de)
 *     yazılır, sistem denetler.
 *   - Bilgisayarda (Ayarlar → "Yazarak onayla", varsayılan açık) Test'te de Sınav'da da bütün kartlar yazılıdır:
 *     Türkçesi görünür, İngilizcesi klavyeyle yazılır; Enter denetler, Enter sıradakine geçer. Ekran klavyesi yok.
 *     Tab Test/Sınav arasında geçer, sonuç ekranında Enter yeniden başlatır, çıkış onayında Enter çıkar, Esc vazgeçer.
 *   - Sınav sürerken çıkışta onay (Test'e geçiş, Bitir, başka sayfa, geri tuşu). Cevaplar anında kaydedilir.
 *   - Çok anlamlı kelime: her anlam ayrı kart (kimlik "anahtar#anlamNo"); kartta yalnız o anlam görünür. Yazılı kartta
 *     aynı Türkçe karşılığın başka kelimesi yazılırsa yanlış sayılmaz, yeniden sorulur.
 * Ekrana her gelişte yeni Test başlar (bildirimden gelindiyse Sınav; gezinme.dart → git(ad, mod)).
 * Sayaç ve kartın Yeni/Tekrar etiketi uçan kart yerini bulunca değişir.
 * Cevaptan sonra özet arkadaşlara gider (HESAP.syncSoon); sınavdan çıkınca özet ve yedek hemen.
 */
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../bilesenler/kaydir.dart';
import '../bilesenler/pencere.dart';
import '../cekirdek/cekirdek.dart';
import '../cekirdek/kelime.dart';
import '../cekirdek/srs.dart';
import '../gezinme.dart';
import '../hesap/uygulama_hesabi.dart';
import '../kartlar/cevirme.dart';
import '../kartlar/cevirme_geometri.dart' show PAY;
import '../kartlar/deste.dart';
import '../kartlar/kart_yuzu.dart';
import '../kartlar/kisayollar.dart';
import '../kopru/sure.dart';
import '../kartlar/klavye.dart';
import '../kartlar/oturum.dart' as O;
import '../ses.dart';
import '../tema.dart';

String _ustBaslik() { final lv = SRS.topLevel(); return '${SRS.inCycle()}${lv != null ? ' · $lv' : ''}'; }

class _Kart { final String k; final int? i; final KayitYeri e; final Kelime d; _Kart(this.k, this.i, this.e, this.d); }

// Kart kimliğinden gösterilecek veri. Anlam kartında tr yalnız o anlam, örnekler yok, ek anlamında ipucu.
final Map<String, _Kart?> _KARTLAR = {};
_Kart? _kart(String? id) {
  if (id == null) return null;
  return _KARTLAR.putIfAbsent(id, () {
    final c = O.kartCoz(id), e = ANAHTARLA[c.k];
    if (e == null) return null;
    final d = c.i != null ? e.d.anlamKarti(SRS.meanings(e.d)[c.i!]) : e.d;
    return _Kart(c.k, c.i, e, d);
  });
}
final Map<String, int> _ANLAM = {};
int _anlamSay(String k) => _ANLAM.putIfAbsent(k, () => ANAHTARLA[k] != null ? SRS.meanings(ANAHTARLA[k]!.d).length : 1);
Map<String, Set<String>>? _ES_ANLAM;   // aynı Türkçe karşılığın kelimeleri (ilk gerektiğinde kurulur)

class _YuvaBilgi { final int id; final String? k; final double egim, kayma; _YuvaBilgi(this.id, this.k, this.egim, this.kayma); }
class _Yakala { final String k; final int nesil; final bool once; final int s; _Yakala(this.k, this.nesil, this.once, [this.s = 1]); }
class _Yazili { List<String> degerler = ['']; YaziliSonucu? sonuc; final String ipucu; _Yazili(this.ipucu); }
class YaziliSonucu { final bool ok; final List<bool> isaret; final List<String> degerler; YaziliSonucu(this.ok, this.isaret, this.degerler); }
class _Hazir { final Yuzler y; final String k; final int nesil; final bool koyu; _Hazir(this.y, this.k, this.nesil, this.koyu); }
class _HazirSoz { final String k; final int nesil; final Future<Yuzler?> soz; _HazirSoz(this.k, this.nesil, this.soz); }

class KartlarEkrani extends StatefulWidget {
  const KartlarEkrani({super.key});
  @override
  State<KartlarEkrani> createState() => _KartlarEkraniState();
}

class _KartlarEkraniState extends State<KartlarEkrani> {
  String _mod = 'test';
  O.Oturum? _o;
  int _side = 0, _nesil = 0;
  bool _busy = false, _acik = false, _dugmeGizli = false;
  String _ustYuz = 'on';
  final Stopwatch _tPrompt = Stopwatch();
  _Yazili? _yazili;
  ({double oran, String sayac})? _donuk;
  final Map<String, bool> _yeniMi = {};
  _Hazir? _hazir;
  _HazirSoz? _hazirSoz;

  List<_YuvaBilgi> _yuvalar = [for (var i = 0; i < DERINLIK; i++) _YuvaBilgi(i, null, 0, 0)];
  final Map<int, GlobalKey<YuvaDurumu>> _yuvaA = {for (var i = 0; i < DERINLIK; i++) i: GlobalKey<YuvaDurumu>()};
  int? _ucan;
  bool _gizliUst = false;
  _Yakala? _yakala;
  O.OturumSonu? _sonuc;
  String _baslik = '';
  String? _toast;
  bool _toastGor = false;
  Timer? _toastZaman;
  bool _ayrilmaAcik = false;
  VoidCallback? _onayCik;   // açık çıkış onayında Enter'ın yapacağı
  double _panelBoy = 0;

  final _kokA = GlobalKey(), _desteA = GlobalKey(), _onYakA = GlobalKey(), _arkaYakA = GlobalKey();
  final _cevirA = GlobalKey<CevirmeDurumu>();
  final _odak = FocusNode();
  final List<void Function()> _birak = [];

  String? get _cur => _o?.cur;
  bool _yaziliMi() => _o != null && O.yaziliMi(_o!, _o!.cur);
  bool _sinavda() => _mod == 'sinav' && _cur != null && _sonuc == null;
  bool _sinavBasladi() => _sinavda() && (_o!.i > 0 || _side != 0);
  void _ciz() { if (mounted) setState(() {}); }

  @override
  void initState() {
    super.initState();
    _mod = kartlarModu() ?? 'test';
    _baslat(ilk: true);
    OXLOG.add('sayfa', {'p': 'kartlar'});
    // Sınav sürerken başka yere geçiş: onay. Hedef zaten süren sınavsa (sınav bildirimi) hiçbir şey olmaz.
    _birak.add(cikisBekcisi((gec, hedef) {
      if (!_sinavda()) return false;
      if (hedef.ad == 'kartlar' && hedef.mod == 'sinav') return true;
      if (!_sinavBasladi()) return false;
      _cikisOnayi('Sınavdan çıkıyorsun.', 'Çık', gec);
      return true;
    }));
    // Kartlar açıkken gelen istek (ör. Test sürerken sınav bildirimi).
    _birak.add(kartlarDinle(() {
      final m = kartlarModu();
      if (m != null && (m != _mod || !_sinavda())) { _mod = m; _baslat(); }
    }));
    _birak.add(geriDinle(() {
      if (!_sinavBasladi()) return false;
      _cikisOnayi('Sınavdan çıkıyorsun.', 'Çık', geriGit);
      return true;
    }));
  }

  @override
  void dispose() {
    for (final f in _birak) { f(); }
    durdur();
    _toastZaman?.cancel();
    _odak.dispose();
    final o = _o;
    if (o != null && o.mod == 'sinav' && o.i > 0) HESAP.syncSoon(true, true);   // sınavdan çıkınca özet ve yedek
    super.dispose();
  }

  // ---- bilgi balonu ----
  void _balon(String metin) {
    _toastZaman?.cancel();
    setState(() { _toast = metin; _toastGor = true; });
    _toastZaman = Timer(const Duration(milliseconds: 4000), () { if (mounted) setState(() => _toastGor = false); });
  }

  // ---- deste ----
  void _yaziliKur() {
    final k = _cur;
    if (k == null || !_yaziliMi()) { _yazili = null; return; }
    _yazili = _Yazili(_o!.yon[k] == 'tr2en' ? 'İngilizcesi' : 'Türkçesi');
  }

  void _ustHazir() {
    _side = 0; _acik = false; _ustYuz = 'on'; _tPrompt..reset()..start();
    _yaziliKur();
    _hazir = null; _hazirSoz = null;
    if (_cur != null) _yakalaKur(_Yakala(_cur!, _nesil, true));
  }

  void _desteKur() {
    final y = <_YuvaBilgi>[];
    for (var d = 0; d < DERINLIK; d++) {
      final k = O.bak(_o!, d);
      if (k != null) O.yonu(SRS, _o!, k);
      y.add(_YuvaBilgi(d, k, rastgeleEgim(), rastgeleKayma()));
    }
    _yuvalar = y; _ucan = null; _gizliUst = false; _sonuc = null; _yakala = null;
    for (var d = 0; d < DERINLIK; d++) { _yuvaA[y[d].id]!.currentState?.yerles(d, y[d].egim, y[d].kayma, false); }
    _ustHazir();
    _ciz();
  }

  // ---- başlat / bitir ----
  void _testBitti() => setState(() => _sonuc = O.testSonu(_o!));
  void _sinavBitti() {
    final r = O.sinavSonu(SRS, _o!);
    OXLOG.add('sinav_bit', {'n': r.n, 'ok': r.ok, 'tum': r.tumu ? 1 : 0, 'yz': _o!.ot.ty, 'yzOk': _o!.ot.tyOk});
    if (r.n > 0) HESAP.syncSoon(true, true);   // sınav bitince özet hemen, yedek (5 dk'da bir)
    setState(() { _sonuc = r; _baslik = _ustBaslik(); });
  }

  void _baslat({bool ilk = false}) {
    durdur(); _busy = false; _baslik = _ustBaslik();
    _nesil++; _donuk = null; _yeniMi.clear(); _dugmeGizli = false;
    _cevirA.currentState?.iptal();   // süren çevirme yeni karta işlemesin
    if (_mod == 'test') {
      _o = O.testKur(SRS, _anlamSay, hepsiYazili: yazarakMi());
      if (_o!.toplam == 0) { _sonuc = O.testSonu(_o!); _ciz(); return; }
      OXLOG.add('test_bas', {'n': _o!.toplam});
    } else {
      _o = O.sinavKur(SRS, _anlamSay, hepsiYazili: yazarakMi());
      OXLOG.add('sinav_bas', {'rev': _o!.tekrar, 'nw': _o!.liste.length - _o!.tekrar, 'yz': _o!.yazili.length});
      if (_o!.cur == null) { if (ilk) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _sinavBitti(); }); } else { _sinavBitti(); } return; }
      if (_o!.tekrar == 0) {
        if (ilk) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _balon('Bugün vadesi gelen tekrar yok — yeni kelimelerle başlıyoruz.'); }); }
        else { _balon('Bugün vadesi gelen tekrar yok — yeni kelimelerle başlıyoruz.'); }
      }
    }
    _desteKur();
  }

  // ---- açma (çevirme) ----
  bool get _koyu => MediaQuery.platformBrightnessOf(context) == Brightness.dark;

  void _ac(double rx) {
    if (_side == 1 || _busy || _cur == null) return;
    _side = 1;
    final k = _cur!, s = rx >= 0.5 ? -1 : 1, h = _hazir;
    final y = _Yakala(k, _nesil, false, s);
    final bek = _hazirSoz;
    if (h != null && h.k == k && h.nesil == _nesil && h.koyu == _koyu) {
      _cevir(y, h.y);
    } else if (bek != null && bek.k == k && bek.nesil == _nesil) {
      bek.soz.then((x) {
        if (!mounted || _nesil != y.nesil || _cur != k) return;
        if (x != null) { _cevir(y, x); } else { _yakalaKur(y); }
      });
    } else {
      _yakalaKur(y);
    }
  }

  void _acildi(int nesil) {
    if (!mounted) return;
    _hazir = null;
    setState(() {
      _yakala = null; _gizliUst = false;
      if (nesil != _nesil) return;   // bu arada yeni Test/Sınav başladı
      _ustYuz = 'arka'; _acik = true;
    });
  }

  Rect? _desteYeri() {
    final kok = _kokA.currentContext?.findRenderObject() as RenderBox?;
    final d = _desteA.currentContext?.findRenderObject() as RenderBox?;
    if (kok == null || d == null || !kok.hasSize || !d.hasSize) return null;
    return d.localToGlobal(Offset.zero, ancestor: kok) & d.size;
  }

  void _cevir(_Yakala y, Yuzler? hazir, [bool Function()? iptalMi]) {
    if (iptalMi != null && iptalMi()) return;
    final kart = _desteYeri(), c = _cevirA.currentState;
    if (c == null || kart == null) { _acildi(y.nesil); return; }
    c.oynat(
      onA: _onYakA, arkaA: _arkaYakA, hazir: hazir, s: y.s, kart: kart,
      yakalandi: () { if (mounted && _yakala != null && !_yakala!.once) setState(() => _yakala = null); },
      ilkKare: () { if (mounted) setState(() => _gizliUst = true); },
      bitti: (_) => _acildi(y.nesil),
    );
  }

  // Yakalanacak yüzler çizildikten sonra: kart üste gelince önceden yakalanır, açılışta yakalanmamışsa o an.
  void _yakalaKur(_Yakala y) {
    setState(() => _yakala = y);
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _yakala != y) return;
      if (!y.once) { _cevir(y, null, () => _yakala != y); return; }
      final c = _cevirA.currentState;
      final soz = c != null ? c.hazirla(_onYakA, _arkaYakA) : Future<Yuzler?>.value(null);
      _hazirSoz = _HazirSoz(y.k, y.nesil, soz);
      final h = await soz;
      if (_hazirSoz?.soz == soz) _hazirSoz = null;
      if (!mounted) return;
      if (h != null && y.k == _cur && y.nesil == _nesil && _side == 0) _hazir = _Hazir(h, y.k, y.nesil, _koyu);
      if (_yakala == y) setState(() => _yakala = null);
    });
  }

  // ---- cevap ----
  void _ilerle(String yon) {
    _busy = true;
    final ayrilan = _yuvalar[0];
    setState(() => _ucan = ayrilan.id);
    _yuvaA[ayrilan.id]!.currentState?.firlat(yon);
    for (var d = 1; d < DERINLIK; d++) { final y = _yuvalar[d]; _yuvaA[y.id]!.currentState?.yerles(d - 1, y.egim, y.kayma, true); }
    final yeniK = O.bak(_o!, DERINLIK - 1);
    if (yeniK != null) O.yonu(SRS, _o!, yeniK);
    final nesil = _nesil;
    Timer(const Duration(milliseconds: 470), () {
      if (!mounted || nesil != _nesil) return;
      final yeni = _YuvaBilgi(ayrilan.id, yeniK, rastgeleEgim(), rastgeleKayma());
      final r = _yuvaA[ayrilan.id]!.currentState;
      r?.sifirla();
      r?.yerles(DERINLIK - 1, yeni.egim, yeni.kayma, true);
      _yuvalar = [..._yuvalar.sublist(1), yeni];
      _ucan = null;
      _busy = false; _donuk = null; _dugmeGizli = false;
      if (_cur != null) { _ustHazir(); _ciz(); }
      else if (_mod == 'test') { _testBitti(); }
      else { _sinavBitti(); }
    });
  }

  // Kayıtta kelime anahtarı; anlam kartında anlam numarası ayrıca (a).
  Map<String, Object?> _kayitK(String id) { final c = O.kartCoz(id); return c.i == null ? {'k': c.k} : {'k': c.k, 'a': c.i}; }
  void _dondur() => _donuk = (oran: O.oran(_o!), sayac: O.sayac(_o!));

  final _r = math.Random();
  void _testCevap(bool bildi) {
    if (_busy) return;
    final yz = _yaziliMi();
    _dondur();
    OXLOG.add('test', {..._kayitK(_cur!), 'ok': bildi ? 1 : 0, if (yz) 'yz': 1});
    O.testCevap(_o!, bildi);
    _yazili = null; _dugmeGizli = yz;
    _ilerle(bildi ? (_r.nextBool() ? 'left' : 'right') : 'sink');   // Bilemedim → destenin altına
  }

  void _sinavCevap(bool dogru) {
    if (_busy || _cur == null) return;
    final k = _cur!, yz = _yaziliMi(), yon = _o!.yon[k], yazilan = _yazili?.sonuc?.degerler;
    _dondur();
    final r = O.sinavCevap(SRS, _o!, dogru).sonuc;
    OXLOG.add('cevap', {
      ..._kayitK(k), 'y': yon == 'tr2en' ? 'te' : 'et', 'ok': dogru ? 1 : 0, if (r != null) 'b': [r.from, r.to],
      'ms': _tPrompt.elapsedMilliseconds, 'yz': yz ? 1 : 0, if (yz) 'g': yazilan,
    });
    _yazili = null; _dugmeGizli = yz;   // yazılı kartın ardından uçuşta Bilemedim/Bildim görünmesin
    HESAP.syncSoon(false);   // arkadaşların görsün (dakikada en çok bir)
    _baslik = _ustBaslik();
    if (_o!.i == _o!.tekrar && _o!.tekrar > 0 && _o!.cur != null) _balon('Tekrarlar bitti — yeni kelimelere geçiliyor.');
    _ilerle(dogru ? 'right' : 'left');   // Bildim → sağa, Bilemedim → sola
  }

  void _cevap(bool b) => _mod == 'test' ? _testCevap(b) : _sinavCevap(b);
  /// Yazılı kartın sonucu göründükten sonra sıradakine geç.
  void _yaziliDevam() { final s = _yazili?.sonuc; if (s != null && _acik && _side == 1) _cevap(s.ok); }

  // ---- yazılı kart ----
  bool _yaziliCanli() => !_busy && _cur != null && _yaziliMi() && _side == 0 && _yazili != null && _yazili!.sonuc == null;
  void _harf(String ch) { if (!_yaziliCanli()) return; _yazili!.degerler[0] = harfEkle(_yazili!.degerler[0], ch); _ciz(); }
  void _sil() {
    if (!_yaziliCanli()) return;
    final v = _yazili!.degerler[0];
    if (v.isEmpty) return;
    _yazili!.degerler[0] = String.fromCharCodes(v.runes.toList()..removeLast());
    _ciz();
  }

  void _kontrol() {
    if (!_yaziliCanli()) return;
    final k = _cur!, d = _kart(k)!.d, degerler = List<String>.of(_yazili!.degerler), yon = _o!.yon[k]!;
    final r = Srs.checkTyped(d, yon, degerler);
    if (!r.ok && yon == 'tr2en') {   // aynı Türkçe karşılığın başka kelimesi: yanlış değil, yeniden sor
      _ES_ANLAM ??= O.esAnlamDizini(SRS, GRUPLAR);
      String? baska;
      for (final a in SRS.meanings(d)) { baska = O.baskaKarsilik(_ES_ANLAM!, a, d.w, degerler[0]); if (baska != null) break; }
      if (baska != null) {
        OXLOG.add('baska_karsilik', {'k': k, 'w': baska});
        _balon('“$baska” de bu anlama gelir, ama burada başka bir kelime soruluyor.');
        _yazili!.degerler = [''];
        _ciz();
        return;
      }
    }
    _yazili!.sonuc = YaziliSonucu(r.ok, r.marks, degerler);
    _ciz();
    Timer(const Duration(milliseconds: 120), () {
      if (!mounted || _cur != k || _side != 0) return;
      _ac(0.5);
      kelimeyiOku(d.w);
    });
  }

  // Bilgisayarın klavyesi: yazılı kartta harfler, ⌫, Enter; diğer kartta kısayollar (kartlar/kisayollar.dart):
  // aç (Enter da açar), Bilemedim, Bildim, kelimeyi yeniden dinle.
  KeyEventResult _tus(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e is KeyDownEvent) calismaDokun();
    final hw = HardwareKeyboard.instance;
    if (hw.isControlPressed || hw.isMetaPressed || hw.isAltPressed) return KeyEventResult.ignored;
    final girdi = e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (pencereAcikMi()) {
      if (e is KeyDownEvent && girdi && _ayrilmaAcik && _onayCik != null) { _onayCik!(); return KeyEventResult.handled; }
      return KeyEventResult.ignored;
    }
    if (e.logicalKey == LogicalKeyboardKey.tab && !hw.isShiftPressed) {
      if (e is KeyDownEvent) _modSec(_mod == 'test' ? 'sinav' : 'test');
      return KeyEventResult.handled;
    }
    if (_sonuc != null) {
      if (e is KeyDownEvent && girdi) { _baslat(); return KeyEventResult.handled; }
      return KeyEventResult.ignored;
    }
    final yz = _cur != null && _yaziliMi();
    if (yz && _yazili?.sonuc == null) {
      if (girdi) { if (e is KeyDownEvent) _kontrol(); return KeyEventResult.handled; }
      // Yazarken sağ/sol ok yanlışlıkla sayfa değiştirmesin (kutu boşken değiştirir).
      if ((e.logicalKey == LogicalKeyboardKey.arrowLeft || e.logicalKey == LogicalKeyboardKey.arrowRight) &&
          (_yazili?.degerler[0].isNotEmpty ?? false)) { return KeyEventResult.handled; }
      if (e.logicalKey == LogicalKeyboardKey.backspace) { _sil(); return KeyEventResult.handled; }
      final ch = e.character;
      if (ch != null && ch.length == 1 && RegExp(r'[\p{L} ]', unicode: true).hasMatch(ch)) {
        _harf(ch == 'I' ? 'ı' : ch == 'İ' ? 'i' : ch.toLowerCase());
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final ey = kisayolEylemleri(e.logicalKey);
    final cevap = ey.contains('bildim') ? true : ey.contains('bilemedim') ? false : null;
    // "Kartı çevir" cevap tuşuyla aynı olabilir: kapalı kartı açar, açık kartta cevap verir.
    if (yz && _yazili?.sonuc != null && (girdi || ey.contains('ac') || cevap != null)) { _yaziliDevam(); return KeyEventResult.handled; }
    if (girdi || ey.contains('ac')) {
      if (!_acik) { _acDugmesi(); return KeyEventResult.handled; }
      if (cevap == null) return KeyEventResult.handled;
    }
    if (cevap != null) {
      // Yazılı kartta sonucu sistem verir; cevap düğmeleri gizliyken (uçuşta) tuş da işlemez.
      if (_cur != null && _acik && _side == 1 && !yz && !_dugmeGizli) _cevap(cevap);
      return KeyEventResult.handled;
    }
    if (ey.contains('oku')) {
      final k = _cur == null ? null : _kart(_cur);
      if (k != null && !(yz && _side == 0 && _o!.yon[_cur] == 'tr2en')) kelimeyiOku(k.d.w);   // Türkçeden yazılacak kartta ipucu olmasın
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _acDugmesi() {
    final ust = _cur;
    if (_busy || ust == null || _side == 1) return;
    _ac(0.5);
    kelimeyiOku(_kart(ust)!.d.w);
  }

  // ---- karta dokunma ----
  void _kartaBas(double rx) {
    if (_busy || _cur == null) return;
    final d = _kart(_cur)!.d;
    if (_side == 0 && _yaziliMi()) { if (_o!.yon[_cur] != 'tr2en') kelimeyiOku(d.w); return; }   // yazılı kart dokunuşla açılmaz
    if (_side == 0) _ac(rx);
    kelimeyiOku(d.w);
  }

  // ---- çıkış onayı ----
  void _cikisOnayi(String metin, String eylem, void Function() gec) {
    if (_ayrilmaAcik) return;
    _ayrilmaAcik = true;
    pencereAc((context, kapat) {
      final t = temaOf(context);
      void kapa() { _ayrilmaAcik = false; _onayCik = null; kapat(); }
      void cik() { kapa(); OXLOG.add('sinav_cik', {'n': _o?.i ?? 0}); gec(); }
      _onayCik = cik;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('Emin misin?', textAlign: TextAlign.center, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: t.ink)),
        const SizedBox(height: 8),
        Text('$metin Cevapların kaydedildi; sonra kaldığın yerden devam edersin.', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 20 / 14, color: t.ex)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Dugme(metin: 'Sınava devam et', yaziBoyu: 15, onBas: kapa)),
          const SizedBox(width: 10),
          Expanded(child: Dugme(metin: eylem, yaziBoyu: 15, tur: 'bos', yaziRengi: t.redKoyu, onBas: cik)),
        ]),
      ]);
    }, (kapat) { _ayrilmaAcik = false; _onayCik = null; kapat(); });
  }

  void _modSec(String m) {
    if (m == 'sinav' && _mod == 'sinav' && _sinavda()) return;   // zaten sınavda: baştan başlatma
    void gec() { _mod = m; _baslat(); }
    if (m == 'test' && _sinavBasladi()) { _cikisOnayi('Teste geçiyorsun.', 'Teste geç', gec); } else { gec(); }
  }

  void _bitir() {
    if (_busy) return;
    if (_sinavBasladi()) { _cikisOnayi('Sınavı bitiriyorsun.', 'Bitir', () { if (_mod == 'sinav') _sinavBitti(); }); } else { _sinavBitti(); }
  }

  // ---- çizim ----
  bool _yeni(String k) => _yeniMi.putIfAbsent(k, () => SRS.isNew(k));

  Widget _yuz(String id, String yuz, {bool golge = true}) {
    final c = _kart(id)!;
    return KartYuzu(
      d: c.d, yuz: yuz, yon: _o!.yon[id] ?? 'en2tr', seviye: c.e.g.level, golge: golge,
      etiket: _mod == 'sinav' ? (_yeni(c.k) ? 'Yeni' : 'Tekrar') : null, yazili: !_o!.hepsiYazili && O.yaziliMi(_o!, id),   // altın görünüm karışık sınavda ayırt etmek için
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), o = _o, ust = _cur, yz = ust != null && _yaziliMi() && _sonuc == null, Y = _yazili;
    final sinavMi = _mod == 'sinav';
    final oran = o == null ? 0.0 : _donuk?.oran ?? O.oran(o);
    final sayacMetni = o == null || _sonuc != null ? '' : _donuk?.sayac ?? O.sayac(o);
    final alt = MediaQuery.paddingOf(context).bottom;

    Widget modDugme(String m, String ad) {
      final on = _mod == m;
      return Expanded(
        child: Semantics(
          selected: on, button: true,
          child: GestureDetector(
            onTap: () => _modSec(m),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? t.card : null,
                borderRadius: BorderRadius.circular(8),
                boxShadow: on ? const [BoxShadow(color: Color.fromRGBO(0, 0, 0, .12), blurRadius: 3, offset: Offset(0, 1))] : null,
              ),
              child: Text(ad, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: on ? t.ink : t.muted)),
            ),
          ),
        ),
      );
    }

    // Deste: z sırası (uçan en üstte, sonra derinliğe göre).
    final sirali = [for (var d = 0; d < _yuvalar.length; d++) (d, _yuvalar[d])]
      ..sort((a, b) {
        int z(int d, _YuvaBilgi y) => _ucan == y.id ? 60 : DERINLIK - d;
        return z(a.$1, a.$2).compareTo(z(b.$1, b.$2));
      });
    final yk = _yakala;
    final deste = Stack(key: _desteA, clipBehavior: Clip.none, children: [
      if (yk != null && _kart(yk.k) != null) ...[
        for (final (a, yuz) in [(_onYakA, 'on'), (_arkaYakA, 'arka')])
          Positioned(
            left: -PAY, top: -PAY, right: -PAY, bottom: -PAY,
            child: RepaintBoundary(key: a, child: Padding(padding: const EdgeInsets.all(PAY), child: _yuz(yk.k, yuz, golge: false))),
          ),
      ],
      for (final (d, y) in sirali)
        Positioned.fill(
          child: Yuva(
            key: _yuvaA[y.id], derinlik: d, egim: y.egim, kayma: y.kayma, ucuyor: _ucan == y.id,
            gizli: d == 0 && _gizliUst, onBas: _kartaBas,
            child: y.k != null && _kart(y.k) != null ? _yuz(y.k!, d == 0 ? _ustYuz : 'on') : const SizedBox.expand(),
          ),
        ),
    ]);

    Widget renkliDugme(String metin, Color renk, VoidCallback onBas, {bool pasif = false}) =>
        Dugme(metin: metin, tur: 'dolu', onBas: pasif ? null : onBas, pasif: pasif, yaziBoyu: 15.5, yaziRengi: Colors.white,
            dolgu: const EdgeInsets.symmetric(vertical: 16), renk: renk);

    final dugmeler = IgnorePointer(
      ignoring: yz || _dugmeGizli,
      child: Opacity(
        opacity: yz || _dugmeGizli ? 0 : 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: !_acik
                ? Row(children: [Expanded(child: renkliDugme('Aç', t.accent, _acDugmesi))])
                : Row(children: [
                    Expanded(child: renkliDugme(sinavMi ? 'Bilemedim' : 'Tekrar', t.red, () => _cevap(false))),
                    const SizedBox(width: 10),
                    Expanded(child: renkliDugme(sinavMi ? 'Bildim' : 'Biliyorum', t.green, () => _cevap(true))),
                  ]),
          ),
        ),
      ),
    );

    final uygulama = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              margin: const EdgeInsets.only(top: 2, bottom: 8),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(11)),
              child: Row(children: [modDugme('test', 'Test'), const SizedBox(width: 6), modDugme('sinav', 'Sınav')]),
            ),
            Semantics(header: true, child: Text(_baslik, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.ink))),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: sinavMi ? 26 : 0),   // Bitir düğmesi sığsın (Test'te yok)
                child: Row(children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        height: 7, color: t.kartLine, alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(widthFactor: oran.clamp(0.0, 1.0), heightFactor: 1, child: Container(color: t.green)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(sayacMetni, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: t.ink)),
                  if (sinavMi && _sonuc == null && ust != null) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _bitir,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                        decoration: BoxDecoration(color: t.solid, borderRadius: BorderRadius.circular(8)),
                        child: Text('Bitir', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: t.onSolid)),
                      ),
                    ),
                  ],
                ]),
              ),
            ),
            Expanded(
              child: _sonuc != null
                  ? _Sonuc(sonuc: _sonuc!, onTekrar: _baslat, onListe: () => git('index'))
                  : Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(child: deste),
                        const SizedBox(height: 6),
                        dugmeler,
                      ]),
                    ),
            ),
          ]),
        ),
      ),
    );

    final panel = yz && Y != null
        ? Positioned(
            left: 0, right: 0, bottom: 0,
            child: _BoyBildir(
              bildir: (h) { if (h != _panelBoy) setState(() => _panelBoy = h); },
              child: Container(
                padding: EdgeInsets.fromLTRB(5, 10, 5, 8 + alt),
                decoration: BoxDecoration(
                  color: t.klavye,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  boxShadow: const [BoxShadow(color: Color.fromRGBO(20, 30, 50, .18), blurRadius: 18, offset: Offset(0, -6))],
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Kutu(deger: Y.degerler[0], ipucu: Y.ipucu, isaret: Y.sonuc?.isaret[0]),
                      if (Y.sonuc == null && o!.hepsiYazili)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: renkliDugme(Y.degerler[0].trim().isNotEmpty ? 'Kontrol et' : 'Bilmiyorum', t.accent, _kontrol),
                        )
                      else if (Y.sonuc == null)
                        Klavye(onHarf: _harf, onSil: _sil, onKontrol: _kontrol, kontrolMetni: Y.degerler[0].trim().isNotEmpty ? 'Kontrol et' : 'Bilmiyorum')
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: renkliDugme('${Y.sonuc!.ok ? 'Doğru ✓' : 'Yanlış ✗'}${_acik ? ' · Devam' : ''}', Y.sonuc!.ok ? t.green : t.red,
                              _yaziliDevam, pasif: !_acik),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
          )
        : null;

    return Kaydir(
      ad: 'kartlar',
      kapali: yz && !o!.hepsiYazili,
      child: Focus(
        focusNode: _odak,
        autofocus: true,
        onKeyEvent: _tus,
        child: Container(
          color: t.kartBg,
          child: SafeArea(
            bottom: !yz,
            child: Stack(key: _kokA, children: [
              Positioned.fill(child: uygulama),
              Positioned.fill(child: Cevirme(key: _cevirA)),
              ?panel,
              if (_toast != null)
                Positioned(
                  left: 0, right: 0, bottom: yz ? _panelBoy + 12 : 22,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _toastGor ? 1 : 0,
                      duration: const Duration(milliseconds: 300),
                      child: Center(
                        child: FractionallySizedBox(
                          widthFactor: 0.9,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1B2430), borderRadius: BorderRadius.circular(20),
                                boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 0, 0, .3), blurRadius: 12, offset: Offset(0, 4))],
                              ),
                              child: Text(_toast!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 12)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Çocuğun yüksekliğini her çizimden sonra bildirir.
class _BoyBildir extends StatefulWidget {
  final void Function(double) bildir;
  final Widget child;
  const _BoyBildir({required this.bildir, required this.child});
  @override
  State<_BoyBildir> createState() => _BoyBildirState();
}

class _BoyBildirState extends State<_BoyBildir> {
  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final r = context.findRenderObject();
      if (mounted && r is RenderBox && r.hasSize) widget.bildir(r.size.height);
    });
    return widget.child;
  }
}

class _Sonuc extends StatelessWidget {
  final O.OturumSonu sonuc;
  final VoidCallback onTekrar, onListe;
  const _Sonuc({required this.sonuc, required this.onTekrar, required this.onListe});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    Widget dugme(String m, VoidCallback f, bool dolu) => GestureDetector(
          onTap: f,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
            decoration: BoxDecoration(
              color: dolu ? t.solid : t.card,
              border: Border.all(color: dolu ? t.solid : t.kartLine),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(m, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: dolu ? t.onSolid : t.ink)),
          ),
        );
    return LayoutBuilder(builder: (context, k) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: k.maxHeight),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(sonuc.buyuk, style: TextStyle(fontSize: 60, fontWeight: FontWeight.w900, letterSpacing: -1.8, color: t.ink)),
                const SizedBox(height: 2),
                Text(sonuc.kucuk, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.muted)),
                const SizedBox(height: 10),
                Text(sonuc.mesaj, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: t.muted)),
                const SizedBox(height: 18),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final k in sonuc.yanlis)
                      if (ANAHTARLA[k] != null)
                        Container(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 11),
                          decoration: BoxDecoration(color: t.card, border: Border.all(color: t.kartLine), borderRadius: BorderRadius.circular(10)),
                          child: Text.rich(TextSpan(style: TextStyle(fontSize: 13.5, color: t.ink), children: [
                            TextSpan(text: ANAHTARLA[k]!.d.w, style: const TextStyle(fontWeight: FontWeight.w700)),
                            const TextSpan(text: ' — '),
                            TextSpan(text: ANAHTARLA[k]!.d.tr, style: TextStyle(color: t.tr)),
                          ])),
                        ),
                  ]),
                ),
                const SizedBox(height: 16),
                Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  dugme(sonuc.dugme, onTekrar, true),
                  dugme('Listeye dön', onListe, false),
                ]),
              ]),
            ),
          ),
        ));
  }
}
