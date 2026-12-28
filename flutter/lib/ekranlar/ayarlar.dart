/*
 * Ayarlar: Hesap (takma ad, arkadaş kodu, kurtarma kodu, başka hesaba geç, sil), Gizlilik (kullanım kaydı izni),
 * Çalışma (listedeki kelime sayısı), Listeyi oku (döngü, Türkçesi; süren okumaya da hemen uygulanır), Klavye kısayolları
 * (yalnız bilgisayarda; kartlar ekranı, kartlar/kisayollar.dart). Başlığa 3 sn
 * içinde 7 kez dokununca geliştirici modu (tarih kaydırma, kutlama, kayıtlar, sıfırlama).
 * Bildirimler (yalnız Android): seri / tekrar hatırlatması (saatiyle), arkadaşlık istekleri, dürtmeler, telefon
 * ayarları (izin, otomatik başlatma). Telefonun ayarlarından dönünce durum yenilenir.
 * Kaydırma: sola İstatistikler, en altta yukarı itince Sözlük.
 */
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../bildirim/kurulum.dart';
import '../bilesenler/duyuru.dart';
import '../bilesenler/kaydir.dart';
import '../bilesenler/pano.dart';
import '../bilesenler/pencere.dart';
import '../cekirdek/cekirdek.dart';
import '../gezinme.dart';
import '../hesap/hesap.dart';
import '../hesap/karsilama.dart';
import '../hesap/uygulama_hesabi.dart';
import '../ilerleme/veri.dart' show sayi;
import '../kartlar/kisayollar.dart';
import '../okuma/okuma.dart' as Okuma;
import '../tema.dart';

const _HAZIR = [10, 20, 30, 50, 100];

class _Bil { final String k, t, s; final String? saat; const _Bil(this.k, this.t, this.s, [this.saat]); }

const _BIL = [
  _Bil('seri', 'Seri hatırlatma', 'Çalışmadığın günlerde, serin bozulmasın diye.', 'seriSaat'),
  _Bil('tekrar', 'Tekrar zamanı', 'O gün tekrarı gelen kelime varsa.', 'tekrarSaat'),
  _Bil('arkadas', 'Arkadaşlık istekleri', 'Biri sana istek gönderince, uygulama kapalıyken de.'),
  _Bil('durt', 'Dürtmeler', 'Bir arkadaşın seni dürtünce.'),
];

String _p2(int n) => n.toString().padLeft(2, '0');

// Saatler 08:00–21:45, 15 dk arayla (22:00–08:00 sessiz saatler: o arada bildirim gelmez).
final List<String> _SAATLER = [for (var m = 8 * 60; m < 22 * 60; m += 15) '${_p2(m ~/ 60)}:${_p2(m % 60)}'];

Future<String?> _saatSec(String baslik, String? deger) {
  final c = Completer<String?>();
  void sec(VoidCallback kapat, String? v) { kapat(); if (!c.isCompleted) c.complete(v); }
  pencereAc((context, kapat) {
    final t = temaOf(context);
    final l = deger != null && !_SAATLER.contains(deger) ? ([..._SAATLER, deger]..sort()) : _SAATLER;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Baslik(baslik),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 8),
          child: LayoutBuilder(builder: (context, k) {
            final w = (k.maxWidth - 18) / 4;
            return Wrap(spacing: 6, runSpacing: 6, children: [
              for (final v in l)
                Semantics(
                  button: true, selected: v == deger,
                  child: GestureDetector(
                    onTap: () => sec(kapat, v),
                    child: Container(
                      width: w,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: v == deger ? t.accent : t.kartBg,
                        border: Border.all(color: v == deger ? t.accent : t.kartLine),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(v, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: v == deger ? Colors.white : t.ink)),
                    ),
                  ),
                ),
            ]);
          }),
        ),
      ),
      Dugme(metin: 'Vazgeç', tur: 'bos', onBas: () => sec(kapat, null)),
    ]);
  }, (kapat) => sec(kapat, null));
  return c.future;
}

String _tarih(int ms) { final d = DateTime.fromMillisecondsSinceEpoch(ms); return '${_p2(d.day)}.${_p2(d.month)}.${d.year}'; }
String _ne(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms), s = DateTime.now(), hm = '${_p2(d.hour)}:${_p2(d.minute)}';
  return d.year == s.year && d.month == s.month && d.day == s.day ? hm : '${_p2(d.day)}.${_p2(d.month)} $hm';
}

class AyarlarEkrani extends StatefulWidget {
  const AyarlarEkrani({super.key});
  @override
  State<AyarlarEkrani> createState() => _AyarlarEkraniState();
}

class _AyarlarEkraniState extends State<AyarlarEkrani> with WidgetsBindingObserver {
  bool _kodGoster = false;
  String _mesgul = '';
  final List<int> _dokunuslar = [];
  bool _bilMesgul = false;   // işlem bitene dek ikinci dokunuş yok
  BildirimDurumu? _bd;
  KurulumDurumu? _kd;

  @override
  void initState() {
    super.initState();
    OXLOG.add('sayfa', {'p': 'ayarlar'});
    WidgetsBinding.instance.addObserver(this);
    HESAP_DEGISTI.addListener(_ciz);
    _bildirimYenile();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HESAP_DEGISTI.removeListener(_ciz);
    super.dispose();
  }

  // Telefonun ayarlarından dönünce izin durumu yenilensin.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) { if (s == AppLifecycleState.resumed) _ciz(); }

  void _ciz() { if (mounted) setState(() {}); _bildirimYenile(); }

  Future<void> _bildirimYenile() async {
    final bd = await HESAP.bildirimDurum();
    final kd = await HESAP.kurulumDurum();
    if (mounted) setState(() { _bd = bd; _kd = kd; });
  }

  Future<void> _bilDegistir(Map<String, dynamic> p, String metin) async {
    if (_bilMesgul) return;
    _bilMesgul = true;
    try { await HESAP.bildirimAyarla(p); duyur(metin, 1800); } finally { _bilMesgul = false; _ciz(); }
  }

  Future<void> _hesapIsi(String ad, Future<Object?> Function() fn, [String Function(Object? r)? tamam]) async {
    setState(() => _mesgul = ad);
    try { final r = await fn(); if (tamam != null) duyur(tamam(r), 3000); }
    catch (e) { duyur(errText(e), 3500); }
    finally { if (mounted) setState(() => _mesgul = ''); hesapDegisti(); }
  }

  void _sayiAyarla(int v) {
    final n = SRS.setListSize(v);
    OXLOG.add('ayar', {'liste': n});
    setState(() {});
    duyur('Ana sayfada $n kelime', 1800);
  }

  void _baslikDokun() {   // geliştirici modu kullanıcılardan gizli
    final z = DateTime.now().millisecondsSinceEpoch;
    _dokunuslar.removeWhere((x) => z - x >= 3000);
    _dokunuslar.add(z);
    if (_dokunuslar.length < 7) return;
    _dokunuslar.clear();
    final ac = !SRS.dev().on;
    SRS.setDev(on: ac);
    OXLOG.add('dev', {'a': ac ? 'ac' : 'kapat'});
    setState(() {});
    HESAP.hatirlatmaPlanla(true);
    duyur(ac ? 'Geliştirici modu açıldı 🛠' : 'Geliştirici modu kapandı', 1800);
  }

  // Kısayol değiştirme: pencere açılır, basılan tuş eyleme atanır (Esc vazgeçer).
  void _tusSor(KisayolEylemi e) {
    pencereAc((context, kapat) => _TusYakala(eylem: e, bitti: (tus) {
          kapat();
          kisayolAta(e.id, tus);
          if (mounted) setState(() {});
          duyur('${e.ad}: ${tusAdi(tus)}', 1800);
        }, vazgec: kapat), (kapat) => kapat());
  }

  void _okumaAyari(String ad, String k, bool varsayilan) {
    final v = SRS.setOpt(k, !(SRS.opt(k, varsayilan) == true));
    final loop = SRS.opt('loop', true) == true, readTr = SRS.opt('readTr', false) == true;
    Okuma.secenekler(loop, readTr);
    OXLOG.add('ayar', {'dongu': loop ? 1 : 0, 'tr': readTr ? 1 : 0});
    setState(() {});
    duyur('$ad ${v ? 'açık' : 'kapalı'}', 1800);
  }

  Future<void> _kopyala(String metin, String tamam, [String? olmadi]) async {
    try { await Clipboard.setData(ClipboardData(text: metin)); duyur(tamam, 1800); } catch (_) { duyur(olmadi ?? metin, 1800); }
  }

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), a = HESAP.account();
    final iz = HESAP.kayitIzni(), dev = SRS.dev(), n = SRS.listSize(), ld = HESAP.logDurum();
    final bd = _bd, ba = bd?.ayar ?? const <String, dynamic>{}, kd = _kd;
    final izinYok = kd == null && bd != null && bd.var_ && bd.izin != null && bd.izin != 'granted' && _BIL.any((b) => ba[b.k] == true);
    final kb = (OXLOG.size() / 1024).round().clamp(1, 1 << 30);
    Widget not(String m) => Padding(padding: const EdgeInsets.only(top: 4), child: Text(m, style: TextStyle(fontSize: 12, height: 17 / 12, color: t.muted)));

    return KenarIzleyici(
      child: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _baslikDokun,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 14),
                    child: Semantics(header: true, child: Text('Ayarlar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: t.ink))),
                  ),
                ),
                Pano(baslik: 'Hesap', children: a == null
                    ? [
                        _Satir(ilk: true, baslik: 'Henüz hesabın yok', alt: 'Arkadaş eklemek ve ilerlemeni yedeklemek için bir takma ad seç.',
                            children: [Dugme(kucuk: true, metin: 'Hesap oluştur', onBas: () => karsilama(zorla: true))]),
                        _Satir(baslik: 'Hesabın var mı?', alt: 'Eski telefonundaki hesabı kurtarma koduyla getir.',
                            children: [Dugme(kucuk: true, tur: 'bos', metin: 'Kodu gir', onBas: () => karsilama(zorla: true, adim: 'kurtar'))]),
                      ]
                    : [
                        _Satir(ilk: true, baslik: 'Takma ad', deger: a.nick, children: [
                          Dugme(kucuk: true, tur: 'bos', metin: 'Değiştir', pasif: _mesgul == 'ad', onBas: () async {
                            final v = await girdiIste('Yeni takma ad (3–16 karakter)', a.nick, 16);
                            if (v != null) _hesapIsi('ad', () => HESAP.setNick(v), (r) => 'Takma ad: $r');
                          }),
                        ]),
                        _Satir(baslik: 'Arkadaş kodun', deger: a.code, aralik: 2, children: [
                          Dugme(kucuk: true, tur: 'bos', metin: 'Kopyala', onBas: () => _kopyala(a.code, 'Kod kopyalandı: ${a.code}', a.code)),
                        ]),
                        _Satir(
                          baslik: 'Kurtarma kodu', alt: 'Telefon değişince hesabını bununla geri alırsın. Kimseyle paylaşma.',
                          deger: _kodGoster ? (a.recovery ?? '— (Yenile ile yenisini al)') : '••••-••••-••••', aralik: 1.5, mono: true,
                          children: [
                            Dugme(kucuk: true, tur: 'bos', metin: _kodGoster ? 'Gizle' : 'Göster', onBas: () => setState(() => _kodGoster = !_kodGoster)),
                            Dugme(kucuk: true, tur: 'bos', metin: 'Yenile', pasif: _mesgul == 'kod', onBas: () async {
                              if (!await onayla('Yeni kurtarma kodu üretilsin mi?', 'Eski kod artık çalışmaz.', evet: 'Üret')) return;
                              setState(() => _kodGoster = true);
                              _hesapIsi('kod', () => HESAP.newRecovery(), (r) => 'Yeni kurtarma kodun: $r — kaydetmeyi unutma');
                            }),
                          ],
                        ),
                        _Satir(baslik: 'Başka hesaba geç', alt: 'Kurtarma koduyla eski hesabını bu telefona getir.', children: [
                          Dugme(kucuk: true, tur: 'bos', metin: 'Kodu gir', onBas: () async {
                            if (await onayla('Başka hesaba geçilsin mi?', 'Bu telefondaki hesap (arkadaşlarıyla) silinip kurtarma kodundaki hesaba geçilecek.', evet: 'Devam')) {
                              karsilama(zorla: true, adim: 'kurtar');
                            }
                          }),
                        ]),
                        _Satir(
                          baslik: 'Hesabı sil', tehlike: true,
                          alt: 'Takma ad, arkadaşlıklar, yedek ve kullanım kayıtları sunucudan silinir. Telefondaki ilerleme kalır.',
                          children: [
                            Dugme(kucuk: true, tur: 'kirmizi', metin: 'Sil', pasif: _mesgul == 'sil', onBas: () async {
                              if (!await onayla('Hesabın silinsin mi?', 'Arkadaşlıkların ve yedeğin silinir; bu geri alınamaz.', evet: 'Sil', tehlikeli: true)) return;
                              if (!await onayla('Emin misin?', '', evet: 'Evet, sil', tehlikeli: true)) return;
                              _hesapIsi('sil', () => HESAP.deleteAccount(), (_) => 'Hesap silindi');
                            }),
                          ],
                        ),
                      ]),
                Pano(baslik: 'Gizlilik', children: [
                  _Satir(
                    ilk: true, baslik: 'Kullanım kayıtlarını gönder',
                    alt: 'Uygulamayı geliştirmek için: açtığın ekranlar, verdiğin cevaplar, hatalar, telefon modeli. Takma adınla saklanır, 60 gün sonra silinir.',
                    alt2: a == null ? 'Hesabın yok: gönderilmiyor.' : iz == 'evet' ? 'Açık: gönderiliyor.' : iz == 'hayir' ? 'Kapalı: gönderilmiyor.' : 'Henüz seçilmedi: gönderilmiyor.',
                    children: [
                      _Anahtar(acik: iz == 'evet', etiket: 'Kullanım kayıtlarını gönder', onBas: () {
                        final ac = HESAP.kayitIzni() != 'evet';
                        HESAP.kayitIzniAyarla(ac);
                        setState(() {});
                        duyur(ac ? 'Kullanım kayıtları gönderilecek. Teşekkürler!' : 'Kullanım kayıtları artık gönderilmiyor', 1800);
                      }),
                    ],
                  ),
                  not('Sunucuda tutulanlar (yalnız hesabın varsa): takma adın ve arkadaş kodun; arkadaşlarının gördüğü günlük özet '
                      '(bugün kaç cevap, seri); ilerleme yedeğin; izin verdiysen kullanım kayıtları. Hesabı silersen sunucudakilerin '
                      'hepsi silinir. Hesabın yoksa hiçbir şey gönderilmez.'),
                ]),
                Pano(baslik: 'Çalışma', children: [
                  Text('Ana sayfadaki kelime sayısı', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.ink)),
                  not('Bir seferde ezberleyeceğin yeni kelime sayısı. Sınavdaki yeni kelimeler de bu kadar olur.'),
                  const SizedBox(height: 12),
                  Row(children: [
                    _ArtiEksi(metin: '−', etiket: 'Azalt', onBas: () => _sayiAyarla(n - 5)),
                    Expanded(child: Text('$n', textAlign: TextAlign.center, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: t.ink))),
                    _ArtiEksi(metin: '+', etiket: 'Artır', onBas: () => _sayiAyarla(n + 5)),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    for (final (i, v) in _HAZIR.indexed) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: Semantics(
                          button: true, selected: v == n,
                          child: GestureDetector(
                            onTap: () => _sayiAyarla(v),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: v == n ? t.accent : t.kartBg,
                                border: Border.all(color: v == n ? t.accent : t.kartLine),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text('$v', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: v == n ? Colors.white : t.ink)),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ]),
                ]),
                Pano(baslik: 'İlerleme', children: [
                  _Satir(ilk: true, baslik: "İlk 300 kelimeyi A1'in sonuna al",
                      alt: "Yeni kelimeler 301. kelimeden başlar; ilk üç yüzlük A1'in en sonunda gelir. Hesabına bağlı öteki cihazlarda da geçerli olur.",
                      children: [
                        _Anahtar(acik: SRS.sonaAlinan().isNotEmpty, etiket: "İlk 300 kelimeyi A1'in sonuna al", onBas: () {
                          SRS.sonaAl(SRS.sonaAlinan().isEmpty ? const [1, 2, 3] : const []);
                          HESAP.esitle(true).catchError((_) => false);
                          setState(() {});
                          duyur(SRS.sonaAlinan().isEmpty ? 'Kelimeler baştaki sırasında' : 'İlk 300 kelime sona alındı', 1800);
                        }),
                      ]),
                  _Satir(tehlike: true, baslik: 'İlerlemeyi sıfırla',
                      alt: 'Bütün kelimeler yeniden "yeni" olur. Hesabın, arkadaşların ve ayarların kalır. Hesabına bağlı öteki cihazlarda da sıfırlanır.',
                      children: [
                        Dugme(kucuk: true, tur: 'kirmizi', metin: 'Sıfırla', onBas: () async {
                          if (!await onayla('Tüm ilerleme silinsin mi?', 'Kutular, sınav kayıtları ve istatistikler silinir. Geri alınamaz.', evet: 'Sıfırla', tehlikeli: true)) return;
                          HESAP.ilerlemeyiSifirla().catchError((_) {});
                          if (mounted) setState(() {});
                          duyur('İlerleme sıfırlandı', 1800);
                        }),
                      ]),
                ]),
                Pano(baslik: 'Listeyi oku', children: [
                  _Satir(ilk: true, baslik: 'Başa dön', alt: 'Liste bitince baştan başlasın.', children: [
                    _Anahtar(acik: SRS.opt('loop', true) == true, etiket: 'Başa dön', onBas: () => _okumaAyari('Başa dön', 'loop', true)),
                  ]),
                  _Satir(
                    baslik: 'Türkçesini de oku',
                    alt: 'Her kelimeden sonra Türkçe anlamı okunur (cihazda Türkçe ses paketi gerekir).',
                    children: [
                      _Anahtar(acik: SRS.opt('readTr', false) == true, etiket: 'Türkçesini de oku', onBas: () => _okumaAyari('Türkçe okuma', 'readTr', false)),
                    ],
                  ),
                ]),
                if (kisayolVarMi)
                  Pano(baslik: 'Klavye kısayolları', children: [
                    _Satir(ilk: true, baslik: 'Yazarak onayla',
                        alt: 'Test ve Sınav\'da her kelimenin İngilizcesini yazarsın. Enter kontrol eder, yeniden Enter sıradakine geçer. Yalnız bu bilgisayarda.',
                        children: [
                          _Anahtar(acik: yazarakMi(), etiket: 'Yazarak onayla', onBas: () {
                            yazarakAyarla(!yazarakMi());
                            setState(() {});
                            duyur('Yazarak onayla ${yazarakMi() ? 'açık' : 'kapalı'}', 1800);
                          }),
                        ]),
                    not(yazarakMi()
                        ? 'Tab: Test ile Sınav arasında geçer. Kart açıkken aşağıdaki tuş kelimeyi yeniden okur.'
                        : 'Kartlar ekranında. Değiştirmek için tuşa tıkla, sonra yeni tuşa bas. Enter da kartı açar. '
                            'Kartı çevir, Bildim ya da Bilemedim ile aynı tuş olabilir: kapalı kartı açar, açık kartı cevaplar.'),
                    const SizedBox(height: 8),
                    for (final (i, e) in KISAYOL_EYLEMLERI.where((e) => !yazarakMi() || e.id == 'oku').indexed)
                      _Satir(ilk: i == 0, baslik: e.ad, children: [
                        Dugme(kucuk: true, tur: 'bos', metin: tusAdi(kisayollar()[e.id]!), onBas: () => _tusSor(e)),
                      ]),
                    const SizedBox(height: 4),
                    Center(child: Dugme(kucuk: true, tur: 'bos', metin: 'Varsayılana dön', onBas: () {
                      kisayollariSifirla();
                      setState(() {});
                      duyur('Kısayollar varsayılana döndü', 1800);
                    })),
                  ]),
                if (bd != null && bd.var_)
                  Pano(baslik: 'Bildirimler', children: [
                    for (final (i, b) in _BIL.indexed)
                      _Satir(
                        ilk: i == 0, baslik: b.t, alt: b.s,
                        ek: b.saat == null
                            ? null
                            : Align(
                                alignment: Alignment.centerLeft,
                                child: Semantics(
                                  button: true, label: '${b.t} saati',
                                  child: GestureDetector(
                                    onTap: ba[b.k] != true ? null : () async {
                                      final v = await _saatSec('${b.t} saati', ba[b.saat]?.toString());
                                      if (v != null) _bilDegistir({b.saat!: v}, '${b.t}: $v');
                                    },
                                    child: Opacity(
                                      opacity: ba[b.k] == true ? 1 : 0.5,
                                      child: Container(
                                        margin: const EdgeInsets.only(top: 8),
                                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                                        decoration: BoxDecoration(color: t.kartBg, border: Border.all(color: t.kartLine), borderRadius: BorderRadius.circular(10)),
                                        child: Text('${ba[b.saat] ?? ''} ▾', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: t.ink)),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                        children: [
                          _Anahtar(acik: ba[b.k] == true, etiket: b.t,
                              onBas: () => _bilDegistir({b.k: ba[b.k] != true}, '${b.t}: ${ba[b.k] != true ? 'açık' : 'kapalı'}')),
                        ],
                      ),
                    if (kd != null)
                      _Satir(
                        baslik: 'Telefon ayarları',
                        alt: kd.tamam ? '✓ Tamam, bildirimler zamanında gelir.' : 'Eksik: ${kd.adim.where((x) => !x.ok).map((x) => kucukHarf(x.t)).join(', ')}.',
                        children: [Dugme(kucuk: true, metin: kd.tamam ? 'Aç' : 'Kur', onBas: () => bildirimKurulumu(zorla: true, bitti: _ciz))],
                      ),
                    if (izinYok)
                      _Satir(
                        baslik: 'Bildirim izni kapalı', alt: 'Telefon bu uygulamanın bildirim göstermesine izin vermiyor.',
                        children: [Dugme(kucuk: true, metin: bd.izin == 'prompt' ? 'İzin ver' : 'Ayarları aç', onBas: () async { await HESAP.bildirimIzinIste(); _ciz(); })],
                      ),
                    not((!bd.hesap && (ba['arkadas'] == true || ba['durt'] == true) ? 'Arkadaşlık istekleri ve dürtmeler için önce hesap oluştur. ' : '') +
                        'Gece 22:00–08:00 arası bildirim gelmez (arkadaş bildirimleri sabah gelir). Uygulamayı 3 gün açmazsan hatırlatmalar durur.'),
                  ]),
                if (dev.on)
                  Pano(baslik: 'Geliştirici modu', baslikRengi: t.dev, kenarRengi: t.dev, children: [
                    _Satir(ilk: true, baslik: 'Uygulama tarihi', alt: '${_tarih(SRS.now())}${dev.off != 0 ? ' (+${dev.off} gün)' : ' (gerçek)'}', children: [
                      Dugme(kucuk: true, metin: '+1 gün', onBas: () {
                        SRS.setDev(off: SRS.dev().off + 1);
                        OXLOG.add('dev', {'a': 'gun+1', 'off': SRS.dev().off});
                        setState(() {}); HESAP.hatirlatmaPlanla(true); duyur('1 gün ileri sarıldı', 1800);
                      }),
                      Dugme(kucuk: true, tur: 'bos', metin: 'Bugün', onBas: () {
                        SRS.setDev(off: 0);
                        OXLOG.add('dev', {'a': 'bugun'});
                        setState(() {}); HESAP.hatirlatmaPlanla(true); duyur('Gerçek tarihe dönüldü', 1800);
                      }),
                    ]),
                    _Satir(baslik: 'Kutlama', alt: '3000 kelime bitince çıkan gösteri.', children: [
                      Dugme(kucuk: true, metin: 'Göster', onBas: () => git('index', null, {'kutla': '1'})),
                    ]),
                    _Satir(
                      baslik: 'Kayıtlar', alt: 'Cihazdaki kayıtlar (izin verildiyse sunucuya da gider).',
                      alt2: '${sayi(OXLOG.count())} olay · $kb KB · ${ld == null ? 'yalnız cihazda' : ld.at > 0 ? 'sunucuya gönderildi ${_ne(ld.at)}' : 'sunucuya gönderilecek'}',
                      children: [
                        Dugme(kucuk: true, tur: 'bos', metin: 'Kopyala',
                            onBas: () => _kopyala(jsonEncode(OXLOG.snapshot(surum: SURUM, cihaz: CIHAZ)), 'Kayıtlar panoya kopyalandı', 'Kopyalanamadı')),
                      ],
                    ),
                    _Satir(baslik: 'İlerlemeyi sıfırla', alt: 'Tüm kelimeler yeniden "yeni" olur.', children: [
                      Dugme(kucuk: true, tur: 'kirmizi', metin: 'Sıfırla', onBas: () async {
                        if (!await onayla('Tüm ilerleme silinsin mi?', 'Kutular, sınav kayıtları, istatistikler.', evet: 'Sıfırla', tehlikeli: true)) return;
                        OXLOG.add('dev', {'a': 'sifirla'});
                        SRS.setDev(off: 0);
                        HESAP.ilerlemeyiSifirla().catchError((_) {});
                        setState(() {}); HESAP.hatirlatmaPlanla(true); duyur('İlerleme sıfırlandı', 1800);
                      }),
                    ]),
                  ]),
              ]),
            ),
          ),
        ),
      ),
      builder: (context, kenar, icerik) => Kaydir(ad: 'ayarlar', kenar: kenar, child: Container(color: t.kartBg, child: SafeArea(child: icerik))),
    );
  }
}

class _Satir extends StatelessWidget {
  final bool ilk, mono, tehlike;
  final String baslik;
  final String? alt, alt2, deger;
  final double aralik;
  final Widget? ek;
  final List<Widget> children;
  const _Satir({this.ilk = false, required this.baslik, this.alt, this.alt2, this.deger, this.aralik = 0, this.mono = false,
      this.tehlike = false, this.ek, this.children = const []});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    final altStil = TextStyle(fontSize: 12, height: 15 / 12, color: t.muted);
    return Container(
      padding: EdgeInsets.only(top: ilk ? 0 : 10, bottom: 10),
      decoration: ilk ? null : BoxDecoration(border: Border(top: BorderSide(color: t.kartLine))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(baslik, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tehlike ? t.red : t.ink)),
            if (alt != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(alt!, style: altStil)),
            if (alt2 != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(alt2!, style: altStil)),
            if (deger != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: SelectableText(deger!, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: aralik, color: t.ink,
                    fontFamily: mono ? 'monospace' : null, fontFamilyFallback: mono ? const ['Consolas', 'Courier New'] : null)),
              ),
            ?ek,
          ]),
        ),
        if (children.isNotEmpty) ...[
          const SizedBox(width: 10),
          for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(width: 6), c],
        ],
      ]),
    );
  }
}

class _Anahtar extends StatelessWidget {
  final bool acik;
  final String etiket;
  final VoidCallback onBas;
  const _Anahtar({required this.acik, required this.etiket, required this.onBas});
  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    return Semantics(
      toggled: acik, label: etiket,
      child: GestureDetector(
        onTap: onBas,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 50, height: 30,
          decoration: BoxDecoration(color: acik ? t.green : t.neu, borderRadius: BorderRadius.circular(15)),
          child: Stack(children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 150),
              top: 3, left: acik ? 23 : 3,
              child: Container(
                width: 24, height: 24,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Color.fromRGBO(0, 0, 0, .25), blurRadius: 3, offset: Offset(0, 1))]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ArtiEksi extends StatelessWidget {
  final String metin, etiket;
  final VoidCallback onBas;
  const _ArtiEksi({required this.metin, required this.etiket, required this.onBas});
  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    return Semantics(
      button: true, label: etiket,
      child: GestureDetector(
        onTap: onBas,
        child: Container(
          width: 44, height: 44, alignment: Alignment.center,
          decoration: BoxDecoration(color: t.solid, borderRadius: BorderRadius.circular(12)),
          child: Text(metin, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: t.onSolid)),
        ),
      ),
    );
  }
}

/// Kısayol penceresi: basılan ilk uygun tuşu bildirir; atanamayan tuşta nedenini gösterir.
class _TusYakala extends StatefulWidget {
  final KisayolEylemi eylem;
  final void Function(LogicalKeyboardKey tus) bitti;
  final VoidCallback vazgec;
  const _TusYakala({required this.eylem, required this.bitti, required this.vazgec});
  @override
  State<_TusYakala> createState() => _TusYakalaState();
}

class _TusYakalaState extends State<_TusYakala> {
  String _uyari = '';

  KeyEventResult _tus(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) return KeyEventResult.ignored;   // kökteki geri tuşu pencereyi kapatır
    final neden = atanamazNedeni(e.logicalKey);
    if (neden != null) { setState(() => _uyari = neden); return KeyEventResult.handled; }
    widget.bitti(e.logicalKey);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        autofocus: true,
        onKeyEvent: _tus,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Baslik(widget.eylem.ad),
            Metin('Yeni tuşa bas. Şu an: ${tusAdi(kisayollar()[widget.eylem.id]!)}'),
            if (_uyari.isNotEmpty) Hata(_uyari),
            Dugme(metin: 'Vazgeç', tur: 'bos', onBas: widget.vazgec),
          ],
        ),
      );
}
