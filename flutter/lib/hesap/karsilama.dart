/*
 * Karşılama penceresi: takma ad → kodlar → kullanım kaydı izni; ya da kurtarma kodu → (gerekirse yedek mi telefon
 * mu) → hoş geldin; sonra bildirim kurulumu (Android, bir kez).
 * karsilama(zorla, adim, bitti): zorla değilse "Sonra" denmişse bu açılışta bir daha sorulmaz.
 * adim: "ad" (varsayılan), "kurtar" ya da "izin" (yalnız kullanım kaydı izni).
 */
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../bildirim/kurulum.dart';
import '../bilesenler/pano.dart';
import '../bilesenler/pencere.dart';
import '../cekirdek/cekirdek.dart';
import '../tema.dart';
import 'haberler.dart';
import 'hesap.dart';
import 'uygulama_hesabi.dart';

bool _sonraDendi = false;   // uygulama yeniden açılınca yine sorulur

class _Su { String adim; bool kurtarildi = false; _Su(this.adim); }

void karsilama({bool zorla = false, String adim = 'ad', void Function(Hesap? a)? bitti}) {
  if (adim == 'ad' && HESAP.account() != null) { bitti?.call(HESAP.account()); return; }
  if (!zorla && _sonraDendi) return;
  final su = _Su(adim);
  // Geri tuşu / dışına dokunma: takma ad ve kurtarma adımında "Sonra" gibi; kodlar, seçim ve izin cevap bekler.
  pencereAc((context, kapat) => _Akis(ilk: adim, su: su, kapat: kapat, bitti: bitti),
      (kapat) { if (su.adim == 'ad' || su.adim == 'kurtar') { _sonraDendi = true; kapat(); } });
}

class _Adim {
  final String ad;
  final Hesap? a;
  final ClaimSonucu? r;
  final GeriYukleme? yuklendi;
  const _Adim(this.ad, {this.a, this.r, this.yuklendi});
}

class _Akis extends StatefulWidget {
  final String ilk;
  final _Su su;
  final VoidCallback kapat;
  final void Function(Hesap? a)? bitti;
  const _Akis({required this.ilk, required this.su, required this.kapat, this.bitti});
  @override
  State<_Akis> createState() => _AkisState();
}

class _AkisState extends State<_Akis> {
  late _Adim _adim = _Adim(widget.ilk);

  void _git(_Adim a) => setState(() => _adim = a);

  // Hesap açıldı ya da geri geldi: bildirimler için telefon ayarları (eksikse bir kez).
  // Kurtarma koduyla geldiyse açılış işleri yeniden: özet, hatırlatmalar, arkadaş haberleri.
  void _bitir(Hesap? a) {
    widget.kapat();
    hesapDegisti();
    if (widget.su.kurtarildi) { HESAP.acilis(); HESAP.syncSoon(true, false); haberler(); }
    if (widget.ilk != 'izin') bildirimKurulumu();
    widget.bitti?.call(a);
  }

  void _izinSonra(Hesap? a) { if (HESAP.kayitIzni() == null) { _git(_Adim('izin', a: a)); } else { _bitir(a); } }

  @override
  Widget build(BuildContext context) {
    widget.su.adim = _adim.ad;
    final a = _adim;
    switch (a.ad) {
      case 'kodlar':
        return _Kodlar(a: a.a!, devam: () => _git(_Adim('izin', a: a.a)));
      case 'kurtar':
        return _Kurtar(yeni: () => _git(const _Adim('ad')), sonuc: _git);
      case 'secim':
        return _Secim(r: a.r!, sec: (yukle) => _git(_Adim('hosgeldin', r: a.r, yuklendi: yukle ? HESAP.restore(a.r!.backup) : null)));
      case 'hosgeldin':
        widget.su.kurtarildi = true;
        return _Hosgeldin(r: a.r!, yuklendi: a.yuklendi, devam: () => _izinSonra(a.r!.account));
      case 'izin':
        return _Izin(devam: () => _bitir(a.a ?? HESAP.account()));
      default:
        return _TakmaAd(
          kapat: widget.kapat,
          kurtar: () => _git(const _Adim('kurtar')),
          acildi: (h) { hesapDegisti(); _git(_Adim('kodlar', a: h)); },
        );
    }
  }
}

Widget _sutun(List<Widget> c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: c);

class _Baglanti extends StatelessWidget {
  final String metin;
  final VoidCallback onBas;
  const _Baglanti(this.metin, this.onBas);
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onBas,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(metin, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: temaOf(context).accent)),
          ),
        ),
      );
}

class _TakmaAd extends StatefulWidget {
  final VoidCallback kapat, kurtar;
  final void Function(Hesap) acildi;
  const _TakmaAd({required this.kapat, required this.kurtar, required this.acildi});
  @override
  State<_TakmaAd> createState() => _TakmaAdState();
}

class _TakmaAdState extends State<_TakmaAd> {
  final _ad = TextEditingController();
  String _hata = '';
  bool _bekle = false, _tekrar = false;

  void _gonder() {
    final n = _ad.text.trim();
    if (n.length < 3 || n.length > 16) { setState(() => _hata = 'Takma ad 3–16 karakter olmalı.'); return; }
    setState(() { _bekle = true; _hata = ''; });
    HESAP.create(n).then(widget.acildi, onError: (e) {
      if (!mounted) return;
      setState(() { _bekle = false; _tekrar = true; _hata = errText(e); });
      final m = e.toString();
      OXLOG.add('hesap_hata', {'f': 'olustur', 'm': m.length > 120 ? m.substring(0, 120) : m});
    });
  }

  @override
  Widget build(BuildContext context) => _sutun([
        const Baslik('Hoş geldin! 👋'),
        const Metin('Arkadaşlarının göreceği bir takma ad seç.'),
        Girdi(denetci: _ad, enCok: 16, ipucu: 'Takma ad (3–16 karakter)', otomatikOdak: true, onGonder: (_) => _gonder()),
        Hata(_hata),
        Dugme(metin: _bekle ? 'Hesap açılıyor…' : _tekrar ? 'Tekrar dene' : 'Başla', pasif: _bekle, onBas: _gonder),
        Dugme(metin: 'Sonra', tur: 'bos', onBas: () { _sonraDendi = true; widget.kapat(); }),
        _Baglanti('Hesabım var → kurtarma kodu gir', widget.kurtar),
      ]);
}

class _Kod extends StatelessWidget {
  final String etiket, deger;
  final bool kurtarma;
  const _Kod(this.etiket, this.deger, {this.kurtarma = false});
  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(buyukHarf(etiket), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: t.muted)),
      Container(
        margin: const EdgeInsets.only(top: 4, bottom: 12),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: kurtarma ? (t.koyu ? t.kutu : const Color(0xFFFFF6DD)) : t.kartBg,
          borderRadius: BorderRadius.circular(12),
          border: kurtarma ? Border.all(color: t.kutuCizgi, width: 2) : null,
        ),
        child: SelectableText(deger, textAlign: TextAlign.center,
            style: TextStyle(fontSize: kurtarma ? 21 : 30, fontWeight: FontWeight.w900, letterSpacing: kurtarma ? 2 : 4, color: t.ink)),
      ),
    ]);
  }
}

class _Kodlar extends StatelessWidget {
  final Hesap a;
  final VoidCallback devam;
  const _Kodlar({required this.a, required this.devam});
  @override
  Widget build(BuildContext context) => _sutun([
        const Baslik('Hesabın hazır 🎉'),
        _Kod('Arkadaş kodun', a.code),
        _Kod('Kurtarma kodun', a.recovery ?? '—', kurtarma: true),
        const Metin.zengin(TextSpan(children: [
          TextSpan(text: 'Telefonunu değiştirirsen hesabını, arkadaşlarını ve ilerlemeni bu kodla geri alırsın. '),
          TextSpan(text: 'Ekran görüntüsü al', style: TextStyle(fontWeight: FontWeight.w800)),
          TextSpan(text: " ya da bir yere yaz. Ayarlar'da da görebilirsin."),
        ])),
        Dugme(metin: 'Kaydettim', onBas: devam),
      ]);
}

class _Kurtar extends StatefulWidget {
  final VoidCallback yeni;
  final void Function(_Adim) sonuc;
  const _Kurtar({required this.yeni, required this.sonuc});
  @override
  State<_Kurtar> createState() => _KurtarState();
}

class _KurtarState extends State<_Kurtar> {
  final _kod = TextEditingController();
  String _hata = '';
  bool _bekle = false, _tekrar = false;

  void _gonder() {
    final c = _kod.text.replaceAll(RegExp('[^A-Za-z0-9]'), '');
    if (c.length != 12) { setState(() => _hata = 'Kurtarma kodu 12 harf/rakam olmalı.'); return; }
    setState(() { _bekle = true; _hata = ''; });
    HESAP.claim(c).then((r) {
      if (!mounted) return;
      setState(() => _bekle = false);
      if (!r.ok) { setState(() { _tekrar = false; _hata = 'Bu kurtarma koduyla bir hesap bulunamadı.'; }); return; }
      hesapDegisti();
      final yerelVar = SRS.records().isNotEmpty;
      if (r.backup != null && yerelVar) {
        widget.sonuc(_Adim('secim', r: r));
      } else {
        widget.sonuc(_Adim('hosgeldin', r: r, yuklendi: r.backup != null ? HESAP.restore(r.backup) : null));
      }
    }, onError: (e) { if (mounted) setState(() { _bekle = false; _tekrar = true; _hata = errText(e); }); });
  }

  @override
  Widget build(BuildContext context) => _sutun([
        const Baslik('Hesabını geri al'),
        const Metin('Kurtarma kodunu yaz (ör. ABCD-EFGH-JKLM).'),
        Girdi(denetci: _kod, enCok: 16, ipucu: 'XXXX-XXXX-XXXX', buyukHarf: true, otomatikOdak: true, onGonder: (_) => _gonder(),
            onDegis: (v) {
              final b = v.toUpperCase();
              if (b != v) _kod.value = _kod.value.copyWith(text: b);
            }),
        Hata(_hata),
        Dugme(metin: _bekle ? 'Aranıyor…' : _tekrar ? 'Tekrar dene' : 'Hesabımı getir', pasif: _bekle, onBas: _gonder),
        _Baglanti('← Yeni hesap aç', widget.yeni),
      ]);
}

class _Secim extends StatelessWidget {
  final ClaimSonucu r;
  final void Function(bool yukle) sec;
  const _Secim({required this.r, required this.sec});
  @override
  Widget build(BuildContext context) {
    final k = HESAP.karsilastirma(r.backup!);
    return _sutun([
      const Baslik('Hangisi kalsın?'),
      Metin('Bu telefonda da ilerleme var.\n\n• Yedek (${k['tarih']}): ${k['yedek']}\n• Bu telefon: ${k['telefon']}'),
      Dugme(metin: 'Yedeği yükle (bu telefondaki silinir)', onBas: () => sec(true)),
      Dugme(metin: 'Bu telefondakini koru', tur: 'bos', onBas: () => sec(false)),
    ]);
  }
}

class _Hosgeldin extends StatelessWidget {
  final ClaimSonucu r;
  final GeriYukleme? yuklendi;
  final VoidCallback devam;
  const _Hosgeldin({required this.r, this.yuklendi, required this.devam});
  @override
  Widget build(BuildContext context) => _sutun([
        Baslik('Tekrar hoş geldin, ${r.account!.nick}!'),
        Metin(yuklendi != null && !yuklendi!.ok
            ? "Hesabın geri geldi ama ilerlemenin bir kısmı bu telefona yazılamadı (hafıza dolu olabilir). Biraz yer açıp Ayarlar'dan kurtarma koduyla tekrar dene; yedeğin sunucuda duruyor."
            : yuklendi != null ? 'Hesabın, arkadaşların ve ilerlemen geri geldi.' : 'Hesabın ve arkadaşların geri geldi.'),
        Dugme(metin: 'Devam', onBas: devam),
      ]);
}

class _Izin extends StatelessWidget {
  final VoidCallback devam;
  const _Izin({required this.devam});
  @override
  Widget build(BuildContext context) {
    void sec(bool evet) { HESAP.kayitIzniAyarla(evet); devam(); }
    const k = TextStyle(fontWeight: FontWeight.w800);
    return _sutun([
      const Baslik('Uygulamayı geliştirmeye yardım eder misin?'),
      const Metin.zengin(TextSpan(children: [
        TextSpan(text: 'Kullanım kayıtlarını geliştiriciye gönderelim mi: hangi ekranı açtığın, verdiğin cevaplar, karşılaştığın hatalar ve cihaz modeli. Takma adınla birlikte saklanır, '),
        TextSpan(text: '60 gün sonra silinir', style: k),
        TextSpan(text: '. Kurtarma kodun gönderilmez. İstediğin zaman '),
        TextSpan(text: 'Ayarlar → Gizlilik', style: k),
        TextSpan(text: "'ten değiştirebilirsin."),
      ])),
      Dugme(metin: 'Evet, gönder', onBas: () => sec(true)),
      Dugme(metin: 'Hayır, gönderme', tur: 'bos', onBas: () => sec(false)),
    ]);
  }
}
