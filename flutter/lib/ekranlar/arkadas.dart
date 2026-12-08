/*
 * Arkadaşlar: kodun (kopyala / paylaş), arkadaş ekle, gelen istekler, arkadaşların (bugün / toplam, seri, dürt,
 * arkadaşlıktan çıkar), gönderilen istekler. Ekrana dönünce ve açıkken dakikada bir yenilenir; bağlantı yoksa son
 * görülen pano gösterilir. Hesap yoksa önce takma ad. "Dürtüldü ✓" sunucudan gelir (gün değişince yeniden "Dürt");
 * dürttükten sonra yenilemeye kadar yerelde tutulur. Kaydırma: en üstte aşağı çekince Sözlük.
 */
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../bilesenler/duyuru.dart';
import '../bilesenler/kaydir.dart';
import '../bilesenler/pano.dart';
import '../bilesenler/pencere.dart';
import '../cekirdek/cekirdek.dart';
import '../cekirdek/srs.dart' show sayiOf;
import '../hesap/hesap.dart';
import '../hesap/karsilama.dart';
import '../hesap/uygulama_hesabi.dart';
import '../ilerleme/veri.dart' show sayi;
import '../tema.dart';

String once(Object? iso) {
  if (iso == null || iso == '') return '';
  final t = DateTime.tryParse(iso.toString());
  if (t == null) return '';
  final s = (DateTime.now().difference(t).inMilliseconds / 1000).clamp(0, double.infinity);
  if (s < 90) return 'az önce';
  if (s < 3600) return '${(s / 60).round()} dk önce';
  if (s < 86400) return '${(s / 3600).round()} sa önce';
  return '${(s / 86400).round()} gün önce';
}

String _n(Object? x) => sayi(sayiOf(x));
List<Map<String, dynamic>> _liste(Object? x) => x is List ? x.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];

class ArkadasEkrani extends StatefulWidget {
  const ArkadasEkrani({super.key});
  @override
  State<ArkadasEkrani> createState() => _ArkadasEkraniState();
}

class _ArkadasEkraniState extends State<ArkadasEkrani> with WidgetsBindingObserver {
  Map<String, dynamic>? _d = HESAP.cachedDashboard();
  bool _cevrimdisi = false;
  String _hata = '';
  final _kod = TextEditingController();
  String _ekleM = '';
  bool? _ekleOk = false;
  bool _gonderiyor = false;
  final Map<String, bool> _mesgul = {};
  final Map<String, bool> _durtuldu = {};
  bool _yenileniyor = false;
  Timer? _zaman;
  String? _hesapKodu = HESAP.account()?.code;

  @override
  void initState() {
    super.initState();
    OXLOG.add('sayfa', {'p': 'arkadaslar'});
    if (HESAP.account() == null) karsilama(zorla: true, bitti: (_) => _yenile());
    _yenile();
    _zaman = Timer.periodic(const Duration(seconds: 60), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) _yenile();
    });
    WidgetsBinding.instance.addObserver(this);
    HESAP_DEGISTI.addListener(_hesapDegisti);
  }

  @override
  void dispose() {
    _zaman?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    HESAP_DEGISTI.removeListener(_hesapDegisti);
    _kod.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) { if (s == AppLifecycleState.resumed) _yenile(); }

  // Hesap değişti (açıldı, silindi, kurtarma koduyla geldi): eski hesabın panosu görünmesin.
  void _hesapDegisti() {
    if (!mounted) return;
    final kod = HESAP.account()?.code;
    if (kod == _hesapKodu) { setState(() {}); return; }
    _hesapKodu = kod;
    final c = HESAP.cachedDashboard();
    setState(() {
      _d = c != null && c['me'] is Map && (c['me'] as Map)['code'] == kod ? c : null;
      _durtuldu.clear(); _hata = '';
    });
  }

  Future<void> _yenile() async {
    if (HESAP.account() == null || _yenileniyor) return;
    _yenileniyor = true;
    try {
      try { await HESAP.pushStats(false); } catch (_) {}
      final d = await HESAP.dashboard();
      if (mounted) setState(() { _d = d; _cevrimdisi = false; _hata = ''; _durtuldu.clear(); });
    } catch (e) {
      final c = HESAP.cachedDashboard();
      if (mounted) setState(() { _d = c; _cevrimdisi = true; if (c == null) _hata = errText(e); });
    } finally {
      _yenileniyor = false;
    }
  }

  Future<void> _yap(String anahtar, Future<dynamic> Function() fn, String? tamam) async {
    setState(() => _mesgul[anahtar] = true);
    try { await fn(); if (tamam != null) duyur(tamam); await _yenile(); }
    catch (e) { duyur(errText(e)); }
    finally { if (mounted) setState(() => _mesgul[anahtar] = false); }
  }

  Future<void> _gonder() async {
    final c = _kod.text.trim();
    if (c.replaceAll(RegExp('[^A-Za-z0-9]'), '').length < 4) { setState(() { _ekleM = 'Kodu eksiksiz yaz.'; _ekleOk = false; }); return; }
    setState(() { _gonderiyor = true; _ekleM = 'Gönderiliyor…'; _ekleOk = null; });
    try {
      final r = await HESAP.sendRequest(c);
      if (r is Map && r['ok'] == true) {
        setState(() {
          _ekleM = r['msg'] == 'arkadas_oldunuz' ? 'Artık ${r['nick']} ile arkadaşsınız 🎉' : 'İstek gönderildi: ${r['nick']}';
          _ekleOk = true;
        });
        _kod.clear();
        await _yenile();
      } else {
        setState(() { _ekleM = errText(HesapHatasi(r is Map ? '${r['msg'] ?? ''}' : '')); _ekleOk = false; });
      }
    } catch (e) {
      setState(() { _ekleM = errText(e); _ekleOk = false; });
    } finally {
      if (mounted) setState(() => _gonderiyor = false);
    }
  }

  Future<void> _durt(Map<String, dynamic> f) async {
    final id = '${f['id']}';
    setState(() => _mesgul['d$id'] = true);
    try {
      final r = await HESAP.durt(id), m = r is Map ? r['msg'] : null;
      if (m == 'gonderildi' || m == 'bugun_durttun') {
        setState(() => _durtuldu[id] = true);
        duyur(m == 'gonderildi' ? '👉 ${f['nick']} dürtüldü' : 'Bugün ${f['nick']} zaten dürtüldü');
        OXLOG.add('durt', {'s': m});
      } else {
        duyur(m == 'arkadas_degil' ? 'Artık arkadaş değilsiniz.' : errText(HesapHatasi('${m ?? ''}')));
        _yenile();
      }
    } catch (e) {
      duyur(errText(e));
    } finally {
      if (mounted) setState(() => _mesgul['d$id'] = false);
    }
  }

  Future<void> _kopyala(String c) async {
    try { await Clipboard.setData(ClipboardData(text: c)); duyur('Kod kopyalandı: $c'); } catch (_) { duyur(c); }
  }

  Future<void> _paylas(String c) async {
    final metin = "Thousand'da arkadaşım ol! Kodum: $c";
    try {
      await SharePlus.instance.share(ShareParams(text: metin));
    } catch (_) {
      try { await Clipboard.setData(ClipboardData(text: metin)); duyur('Davet metni kopyalandı, istediğin yere yapıştır.', 4000); }
      catch (_) { duyur(metin, 4000); }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), a = HESAP.account();
    const kalin = TextStyle(fontWeight: FontWeight.w800);
    Widget sayfa(List<Widget> c) => KenarIzleyici(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 12),
                      child: Semantics(header: true, child: Text('Arkadaşlar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: t.ink))),
                    ),
                    ...c,
                  ]),
                ),
              ),
            ),
          ),
          builder: (context, kenar, icerik) => Kaydir(ad: 'arkadas', kenar: kenar, child: Container(color: t.kartBg, child: SafeArea(child: icerik))),
        );
    Widget bos(String m) => Padding(padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(m, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 20 / 13, color: t.muted)));
    BoxDecoration? ayrac(int i) => i > 0 ? BoxDecoration(border: Border(top: BorderSide(color: t.kartLine))) : null;

    if (a == null) {
      return sayfa([
        Pano(children: [
          bos('Arkadaşlarını eklemek için önce bir takma ad seç.'),
          const SizedBox(height: 4),
          Center(child: Dugme(kucuk: true, metin: 'Hesap oluştur', onBas: () => karsilama(zorla: true, bitti: (_) => _yenile()))),
        ]),
      ]);
    }

    final d = _d;
    final me = d?['me'] is Map ? Map<String, dynamic>.from(d!['me']) : <String, dynamic>{};
    final bugun = HESAP.todayStr();
    final gelen = _liste(d?['incoming']), arkadas = _liste(d?['friends']), giden = _liste(d?['outgoing']);
    final dm = <String, Map<String, dynamic>>{};   // son 24 saatte beni dürtenler (arkadaş başına en yenisi)
    for (final x in _liste(d?['durtmeler'])) { dm.putIfAbsent('${x['from']}', () => x); }
    final kod = (me['code'] ?? a.code).toString();

    return sayfa([
      Pano(children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text((me['nick'] ?? a.nick).toString(), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: t.ink)),
              Text('Arkadaş kodun', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.muted)),
              SelectableText(kod, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 3, color: t.ink)),
            ]),
          ),
          Dugme(kucuk: true, tur: 'bos', metin: 'Kopyala', onBas: () => _kopyala(kod)),
          const SizedBox(width: 6),
          Dugme(kucuk: true, metin: 'Paylaş', onBas: () => _paylas(kod)),
        ]),
      ]),
      Pano(baslik: 'Arkadaş ekle', children: [
        // Düğme kutuyla aynı boyda: kaydırılan sayfada yükseklik sınırsız, IntrinsicHeight satırı en uzun öğeye göre sınırlar.
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: TextField(
              controller: _kod,
              maxLength: 8,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              onSubmitted: (_) => _gonder(),
              onChanged: (v) {
                final b = v.toUpperCase();
                if (b != v) _kod.value = _kod.value.copyWith(text: b);
                setState(() {});
              },
              style: _kod.text.isEmpty
                  ? TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)
                  : TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 2, color: t.ink),
              decoration: InputDecoration(
                counterText: '', isDense: true,
                hintText: 'Arkadaşının kodu', hintStyle: TextStyle(color: t.muted, fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 0),
                filled: true, fillColor: t.field,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.kartLine, width: 2)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.accent, width: 2)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Center(child: Dugme(kucuk: true, metin: 'İstek gönder', pasif: _gonderiyor, onBas: _gonder)),
        ])),
        if (_ekleM.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_ekleM, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                color: _ekleOk == true ? t.green : _ekleOk == false ? t.red : t.ink)),
          ),
      ]),
      if (gelen.isNotEmpty)
        Pano(
          baslik: 'Gelen istekler',
          ek: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(color: t.red, borderRadius: BorderRadius.circular(10)),
            child: Text('${gelen.length}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
          ),
          children: [
            for (final (i, r) in gelen.indexed)
              Container(
                padding: EdgeInsets.only(top: i > 0 ? 10 : 0, bottom: 10),
                decoration: ayrac(i),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${r['nick']}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.ink)),
                      const SizedBox(height: 2),
                      Text('${r['code']} · ${once(r['at'])}', style: TextStyle(fontSize: 12, color: t.muted)),
                    ]),
                  ),
                  Dugme(kucuk: true, tur: 'yesil', metin: 'Kabul', pasif: _mesgul['k${r['id']}'] == true,
                      onBas: () => _yap('k${r['id']}', () => HESAP.respond('${r['id']}', true), 'Artık arkadaşsınız 🎉')),
                  const SizedBox(width: 6),
                  Dugme(kucuk: true, tur: 'bos', metin: 'Reddet', pasif: _mesgul['r${r['id']}'] == true,
                      onBas: () => _yap('r${r['id']}', () => HESAP.respond('${r['id']}', false), 'İstek reddedildi')),
                ]),
              ),
          ],
        ),
      Pano(
        baslik: 'Arkadaşlarım',
        ek: arkadas.isNotEmpty ? Text('(${arkadas.length})', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: t.muted)) : null,
        children: [
          if (d == null)
            bos(_hata.isNotEmpty ? _hata : 'Yükleniyor…')
          else if (arkadas.isEmpty)
            bos('Henüz arkadaşın yok.\nKodunu paylaş ya da arkadaşının kodunu yukarıya yaz.')
          else
            for (final (i, f) in arkadas.indexed)
              () {
                final st = f['stats'] is Map ? Map<String, dynamic>.from(f['stats']) : <String, dynamic>{};
                final id = '${f['id']}', td = st['gun'] == bugun, dz = dm[id], dt = f['durtuldu'] == true || _durtuldu[id] == true;
                final satir = TextStyle(fontSize: 13, color: t.ink), etiket = TextStyle(fontWeight: FontWeight.w700, color: t.muted);
                return Container(
                  padding: EdgeInsets.only(top: i > 0 ? 12 : 0, bottom: 12),
                  decoration: ayrac(i),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${f['nick']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.ink))),
                      const SizedBox(width: 8),
                      Text(once(f['last_seen']), style: TextStyle(fontSize: 11.5, color: t.muted)),
                      const SizedBox(width: 8),
                      Dugme(kucuk: true, tur: dt ? 'bos' : 'dolu', metin: dt ? 'Dürtüldü ✓' : '👉 Dürt', pasif: dt || _mesgul['d$id'] == true,
                          onBas: () => _durt(f), yaziRengi: dt ? t.green : null, yaziBoyu: 12,
                          dolgu: const EdgeInsets.symmetric(vertical: 6, horizontal: 10)),
                      Semantics(
                        button: true, label: 'Seçenekler',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () async {
                            if (await onayla('${f['nick']} arkadaşlıktan çıkarılsın mı?', '', evet: 'Çıkar', tehlikeli: true)) {
                              _yap('x$id', () => HESAP.removeFriend(id), 'Arkadaşlıktan çıkarıldı');
                            }
                          },
                          child: Padding(padding: const EdgeInsets.fromLTRB(10, 6, 4, 6), child: Text('⋯', style: TextStyle(fontSize: 18, color: t.muted))),
                        ),
                      ),
                    ]),
                    if (dz != null)
                      Padding(padding: const EdgeInsets.only(top: 5),
                          child: Text('👉 Seni dürttü · ${once(dz['at'])}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.amber))),
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text.rich(TextSpan(style: satir, children: [
                        TextSpan(text: 'Bugün  ', style: etiket),
                        if (td && sayiOf(st['cevap']) > 0) ...[
                          TextSpan(text: _n(st['cevap']), style: kalin), const TextSpan(text: ' cevap · '),
                          TextSpan(text: _n(st['dogru']), style: kalin), const TextSpan(text: ' doğru · '),
                          TextSpan(text: _n(st['yeni']), style: kalin), const TextSpan(text: ' yeni'),
                        ] else
                          TextSpan(text: 'henüz çalışmadı', style: TextStyle(color: t.muted)),
                      ])),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text.rich(TextSpan(style: satir, children: [
                        TextSpan(text: 'Toplam  ', style: etiket),
                        TextSpan(text: _n(st['dongu']), style: kalin), const TextSpan(text: ' çalışılan · '),
                        TextSpan(text: _n(st['olgun']), style: kalin), const TextSpan(text: ' olgun'),
                        if (sayiOf(st['seri']) > 0) ...[const TextSpan(text: ' · 🔥 '), TextSpan(text: _n(st['seri']), style: kalin), const TextSpan(text: ' gün')],
                      ])),
                    ),
                  ]),
                );
              }(),
        ],
      ),
      if (giden.isNotEmpty)
        Pano(baslik: 'Gönderilen istekler', children: [
          for (final (i, r) in giden.indexed)
            Container(
              padding: EdgeInsets.only(top: i > 0 ? 10 : 0, bottom: 10),
              decoration: ayrac(i),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r['nick']}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.ink)),
                    const SizedBox(height: 2),
                    Text('${r['code']} · ${once(r['at'])} · cevap bekleniyor', style: TextStyle(fontSize: 12, color: t.muted)),
                  ]),
                ),
                Dugme(kucuk: true, tur: 'bos', metin: 'Geri çek', pasif: _mesgul['g${r['id']}'] == true,
                    onBas: () => _yap('g${r['id']}', () => HESAP.cancel('${r['id']}'), 'İstek geri çekildi')),
              ]),
            ),
        ]),
      if (_cevrimdisi && _hata.isEmpty)
        Padding(padding: const EdgeInsets.only(top: 4),
            child: Text('Bağlantı yok', textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: t.muted))),
    ]);
  }
}
