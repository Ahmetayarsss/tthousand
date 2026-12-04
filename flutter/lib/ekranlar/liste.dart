/*
 * Liste (açılış): sıradaki yeni kelimeler — ayarlardaki sayı kadar, sınavın soracağı sırayla (SRS.newList). Sınavda
 * cevaplanan kelime listeden düşer, alttan sıradaki gelir. Kelimeye dokununca okunur. Ekrana her dönüşte liste
 * yeniden hesaplanır. Bütün kelimeler çalışılıyorsa liste yerine havai fişek (geliştirici modunda Ayarlar'dan da).
 * Açılışta (bir kez): hesap yoksa takma ad (ya da kurtarma kodu) sorulur; varsa ve kullanım kaydı izni hiç
 * sorulmadıysa izin, bildirim ayarları eksikse kurulum (bir kez); yeni arkadaşlık istekleri ve dürtmeler haber verilir.
 * "Listeyi oku": listedeki kelimeler sırayla (okuma/ — Android'de ekran kapalıyken de, bildirim ve kilit ekranı
 * düğmeleriyle; ekrandan çıkınca sürer). Okunan kart işaretlenir ve ortaya kaydırılır. Kelime arası bekleme
 * sürgüyle (sürerken de uygulanır); döngü ve Türkçe okuma Ayarlar'da. Dokunulan kart da ortaya kaydırılır.
 * İlk açılışta bir kez sayfa haritası (tanitim). Kaydırma: sola Kartlar, sağa Sözlük. Ekrandan çıkınca arama silinir.
 */
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bildirim/kurulum.dart';
import '../bilesenler/duyuru.dart';
import '../bilesenler/havai_fisek.dart';
import '../bilesenler/kaydir.dart';
import '../bilesenler/kelime_karti.dart';
import '../bilesenler/pencere.dart';
import '../bilesenler/tanitim.dart';
import '../cekirdek/cekirdek.dart';
import '../gezinme.dart';
import '../hesap/haberler.dart';
import '../hesap/karsilama.dart';
import '../hesap/uygulama_hesabi.dart';
import '../okuma/okuma.dart' as Okuma;
import '../ses.dart';
import '../tema.dart';

bool _acildi = false;
void _acilis() {
  if (_acildi) return;
  _acildi = true;
  Timer(const Duration(milliseconds: 800), () {
    if (HESAP.account() == null) { karsilama(); return; }
    if (HESAP.kayitIzni() == null) karsilama(adim: 'izin');
    bildirimKurulumu();   // telefon ayarları (bildirim izni, otomatik başlatma): eksikse bir kez
    haberler();
  });
  tanitim();   // pencereler (takma ad, kurulum) kapanınca, bir kez
}

String _ustBaslik() { final lv = SRS.topLevel(); return '${SRS.inCycle()}${lv != null ? ' · $lv' : ''}'; }

class ListeEkrani extends StatefulWidget {
  const ListeEkrani({super.key});
  @override
  State<ListeEkrani> createState() => _ListeEkraniState();
}

class _ListeEkraniState extends State<ListeEkrani> with WidgetsBindingObserver {
  List<String> _anahtarlar = [];
  String _baslik = '';
  final _ara = TextEditingController();
  String? _okunan, _dokunulan;
  bool _okuyor = false;
  late double _bekle;
  Timer? _bekleZaman;
  final Map<String, GlobalKey> _kartA = {};
  final List<void Function()> _birak = [];
  late final bool _kutla = GEZGIN.parametre['kutla'] == '1';

  @override
  void initState() {
    super.initState();
    final g = double.tryParse('${SRS.opt('gap', 0.5)}') ?? 0.5;
    _bekle = g >= 0 && g <= 3 ? g : 0.5;
    if (!_kutla) _acilis();
    _listele();
    OXLOG.add('sayfa', {'p': 'index'});
    HESAP_DEGISTI.addListener(_listele);   // kurtarma koduyla yedek yüklenince
    _birak.add(() => HESAP_DEGISTI.removeListener(_listele));
    _birak.add(Okuma.dinle((d) => _isaretle(d, true)));
    _birak.add(Okuma.hata((m) {
      OXLOG.add('okuma_hata', {'m': m});
      if (m.contains('Bildirim KAPALI')) {
        pencereAc((context, kapat) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              const Baslik('Bildirimler kapalı'), Metin(m),
              Dugme(metin: 'Bildirimleri aç', onBas: () { kapat(); Okuma.bildirimAyarlariniAc(); }),
              Dugme(metin: 'Kapat', tur: 'bos', onBas: kapat),
            ]), (kapat) => kapat());
      } else {
        duyur('🔎 $m', 4000);
      }
    }));
    WidgetsBinding.instance.addObserver(this);
    Timer(const Duration(milliseconds: 300), _durumuGoster);   // telefonda süren okuma (başka ekrandan dönünce)
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _durumuGoster();   // bildirimden ya da arka plandan dönünce
  }

  Future<void> _durumuGoster() async {
    final d = await Okuma.durum();
    if (mounted) _isaretle(d, true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final f in _birak) { f(); }
    _bekleZaman?.cancel();
    durdur();
    if (!Okuma.YEREL) Okuma.okumayiDurdur();   // ekran açıkken okunuyorsa (servis yok) ekrandan çıkınca durur
    _ara.dispose();
    super.dispose();
  }

  void _listele() {
    if (!mounted) return;
    setState(() { _anahtarlar = SRS.newList(SRS.listSize()); _baslik = _ustBaslik(); });
  }

  List<String> get _gorunen {
    final q = _ara.text.trim().toLowerCase();
    if (q.isEmpty) return _anahtarlar;
    return _anahtarlar.where((k) { final d = ANAHTARLA[k]!.d; return '${d.w} ${d.tr}'.toLowerCase().contains(q); }).toList();
  }

  void _ortala(String k) {
    final c = _kartA[k]?.currentContext;
    if (c != null) Scrollable.ensureVisible(c, alignment: 0.5, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
  }

  // Okunan kelime: kartı işaretle, ortaya kaydır.
  void _isaretle(Okuma.OkumaDurumu d, bool kaydir) {
    if (!mounted) return;
    setState(() => _okuyor = d.etkin);
    if (!d.etkin) { setState(() => _okunan = null); return; }
    final g = _gorunen;
    final i = g.indexWhere((k) => ANAHTARLA[k]!.d.w == d.kelime);
    if (i < 0) return;
    setState(() => _okunan = g[i]);
    if (kaydir) WidgetsBinding.instance.addPostFrameCallback((_) => _ortala(g[i]));
  }

  void _listeyiOku() {
    if (_okuyor) { Okuma.okumayiDurdur(); setState(() { _okuyor = false; _okunan = null; }); return; }
    final g = _gorunen;
    if (g.isEmpty) return;
    durdur();
    final loop = SRS.opt('loop', true) == true, readTr = SRS.opt('readTr', false) == true;
    OXLOG.add('okuma', {'mod': Okuma.YEREL ? 'native' : 'js', 'n': g.length, 'dongu': loop ? 1 : 0, 'tr': readTr ? 1 : 0});
    setState(() => _okuyor = true);   // başlatılamazsa hata haberi geri alır
    Okuma.oku(anahtarlar: g, gap: (_bekle * 1000).round(), loop: loop, readTr: readTr);
  }

  void _bekleDegisti(double v) {
    kaydirmayiEngelle();   // sürgüyü kaydırmak sayfa değiştirmesin
    setState(() => _bekle = v);
    SRS.setOpt('gap', v);
    _bekleZaman?.cancel();
    _bekleZaman = Timer(const Duration(milliseconds: 400), () {
      Okuma.bekleme((v * 1000).round());
      OXLOG.add('ayar', {'bekleme': (v * 1000).round()});
    });
  }

  void _oku(String k) {
    FocusScope.of(context).unfocus();
    Okuma.okumayiDurdur();
    setState(() { _okuyor = false; _okunan = null; _dokunulan = k; });   // tek kelime: okuma durur
    _ortala(k);
    kelimeyiOku(ANAHTARLA[k]!.d.w, bitti: () { if (mounted && _dokunulan == k) setState(() => _dokunulan = null); }, hiz: 0.8);
  }

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    final kutlama = (_anahtarlar.isEmpty && _baslik.isNotEmpty) || _kutla;
    final g = _gorunen;
    final ust = Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line, width: 0.5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Semantics(header: true, child: Text(_baslik, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.ink))),
        ),
        if (!kutlama) ...[
          const SizedBox(height: 9),
          Row(children: [
            Text('Kelime arası', style: TextStyle(fontSize: 12, color: t.muted)),
            SizedBox(
              width: 100, height: 30,
              child: Listener(
                onPointerDown: (_) => kaydirmayiEngelle(),
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3, overlayShape: SliderComponentShape.noOverlay,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                    activeTrackColor: t.accent, inactiveTrackColor: t.line, thumbColor: t.accent,
                  ),
                  child: Slider(min: 0, max: 3, divisions: 12, value: _bekle, onChanged: _bekleDegisti,
                      semanticFormatterCallback: (v) => 'Kelimeler arası bekleme ${v.toString().replaceAll('.', ',')} saniye'),
                ),
              ),
            ),
            SizedBox(
              width: 44,
              child: Text('${_bekle == _bekle.roundToDouble() ? _bekle.toInt() : _bekle}'.replaceAll('.', ',') + ' sn',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.ink)),
            ),
            const Spacer(),
            GestureDetector(
              onTap: _listeyiOku,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 13),
                decoration: BoxDecoration(color: _okuyor ? t.speakKoyu : t.solid, borderRadius: BorderRadius.circular(10)),
                child: Text(_okuyor ? '■ Durdur' : '▶ Listeyi oku', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.onSolid)),
              ),
            ),
          ]),
          const SizedBox(height: 9),
          TextField(
            controller: _ara,
            onChanged: (_) => setState(() {}),
            autocorrect: false,
            style: TextStyle(fontSize: 14, color: t.ink),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Listede ara… (İngilizce/Türkçe)',
              hintStyle: TextStyle(color: t.muted),
              filled: true, fillColor: t.field,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: t.line)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: t.line)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: t.accent)),
              suffixIcon: _ara.text.isEmpty ? null : IconButton(icon: Icon(Icons.close, size: 18, color: t.muted), onPressed: () => setState(_ara.clear)),
            ),
          ),
        ],
      ]),
    );
    return Kaydir(
      ad: 'index',
      child: Container(
        color: t.bg,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ust,
                Expanded(
                  child: kutlama
                      ? const SingleChildScrollView(padding: EdgeInsets.fromLTRB(14, 6, 14, 24), child: HavaiFisek())
                      : SingleChildScrollView(
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                          child: g.isEmpty
                              ? Padding(padding: const EdgeInsets.only(top: 40),
                                  child: Text('Aramaya uyan kelime yok.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: t.muted)))
                              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  for (final k in g)
                                    KelimeKarti(
                                      key: _kartA.putIfAbsent(k, GlobalKey.new),
                                      d: ANAHTARLA[k]!.d, seviye: ANAHTARLA[k]!.g.level,
                                      okunuyor: _okunan == k || _dokunulan == k, onBas: () => _oku(k),
                                    ),
                                ]),
                        ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
