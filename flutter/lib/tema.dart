// Renkler (açık + koyu tema). Eski tema.js ile aynı değerler.
import 'package:flutter/widgets.dart';

Color _c(String h) {
  var s = h.replaceFirst('#', '');
  if (s.length == 3) s = s.split('').map((x) => x + x).join();
  return Color(int.parse('FF$s', radix: 16));
}

class Tema {
  final bool koyu;
  final Color speak, speakKoyu, isim, fiil, sifat, zarf, diger;
  final Color bg, card, ink, muted, line, tr, ok, en, ex, field, solid, onSolid;
  final Color kartBg, kartLine, yuzCizgi, ayrac, soft, accent, green, red, redKoyu, scrim, goodBg, badBg;
  final List<Color> altin;
  final Color yaziIpucu, kutu, kutuCizgi, kutuEtkin, kutuIpucu, imlec, klavye, tus, tusBasili, tusIslev, tusIslevBasili;
  final Color amber, neu, greenBg, secgray, secgrayInk, golge, dev, ink2, izgara, eksen, s1, s2;
  final List<Color> o;

  const Tema({
    required this.koyu, required this.speak, required this.speakKoyu, required this.isim, required this.fiil,
    required this.sifat, required this.zarf, required this.diger, required this.bg, required this.card, required this.ink,
    required this.muted, required this.line, required this.tr, required this.ok, required this.en, required this.ex,
    required this.field, required this.solid, required this.onSolid, required this.kartBg, required this.kartLine,
    required this.yuzCizgi, required this.ayrac, required this.soft, required this.accent, required this.green,
    required this.red, required this.redKoyu, required this.scrim, required this.goodBg, required this.badBg,
    required this.altin, required this.yaziIpucu, required this.kutu, required this.kutuCizgi, required this.kutuEtkin,
    required this.kutuIpucu, required this.imlec, required this.klavye, required this.tus, required this.tusBasili,
    required this.tusIslev, required this.tusIslevBasili, required this.amber, required this.neu, required this.greenBg,
    required this.secgray, required this.secgrayInk, required this.golge, required this.dev, required this.ink2,
    required this.izgara, required this.eksen, required this.s1, required this.s2, required this.o,
  });

  Color seviyeRengi(String lv) => {'A1': _c('#2E7D32'), 'A2': _c('#C79100'), 'B1': _c('#C2185B'), 'B2': _c('#1565C0')}[lv] ?? accent;

  /// Bölüm rengi (kartın sol şeridi).
  Color bolumRengi(String sec) => {'İsimler': isim, 'Fiiller': fiil, 'Sıfatlar': sifat, 'Zarflar': zarf}[sec] ?? diger;
}

final Tema acikTema = Tema(
  koyu: false,
  speak: _c('#E5892B'), speakKoyu: _c('#C9741A'),
  isim: _c('#1E88E5'), fiil: _c('#2E9E5B'), sifat: _c('#8E44AD'), zarf: _c('#E67E22'), diger: _c('#5D6D7E'),
  bg: _c('#F5F6F8'), card: _c('#fff'), ink: _c('#1B2430'), muted: _c('#7A8699'), line: _c('#E7EAF0'),
  tr: _c('#B03A2E'), ok: _c('#0E8074'), en: _c('#33414F'), ex: _c('#5B6B7B'), field: _c('#fff'),
  solid: _c('#1B2430'), onSolid: _c('#fff'),
  kartBg: _c('#F4F6F9'), kartLine: _c('#E6EAF1'), yuzCizgi: _c('#c7d2e3'), ayrac: _c('#D5DCE7'), soft: _c('#E9EDF3'),
  accent: _c('#3B6EA5'), green: _c('#2E9E5B'), red: _c('#D9544D'), redKoyu: _c('#B83E38'), scrim: const Color.fromRGBO(20, 27, 38, .5),
  goodBg: _c('#E9F7EF'), badBg: _c('#FDECEA'),
  altin: [_c('#FCF1C8'), _c('#F3D77E'), _c('#E9C35A'), _c('#F8E6A8')], yaziIpucu: _c('#8A6A12'),
  kutu: _c('#FFFBEA'), kutuCizgi: _c('#E2C463'), kutuEtkin: _c('#C9A227'), kutuIpucu: _c('#B6A266'), imlec: _c('#8A6A12'),
  klavye: _c('#D9E0EA'), tus: _c('#fff'), tusBasili: _c('#B9C4D4'), tusIslev: _c('#AEB9C9'), tusIslevBasili: _c('#8E9BB0'),
  amber: _c('#E5892B'), neu: _c('#C7D0DB'), greenBg: _c('#E7F5EC'), secgray: _c('#EDF0F4'), secgrayInk: _c('#9AA6B4'),
  golge: const Color.fromRGBO(20, 30, 50, .06), dev: _c('#8E44AD'),
  ink2: _c('#52514e'), izgara: _c('#e9ecf1'), eksen: _c('#c3c9d3'), s1: _c('#2a78d6'), s2: _c('#eb6834'),
  o: [_c('#86b6ef'), _c('#3987e5'), _c('#1c5cab'), _c('#0d366b')],
);

final Tema koyuTema = Tema(
  koyu: true,
  speak: _c('#E5892B'), speakKoyu: _c('#C9741A'),
  isim: _c('#1E88E5'), fiil: _c('#2E9E5B'), sifat: _c('#8E44AD'), zarf: _c('#E67E22'), diger: _c('#5D6D7E'),
  bg: _c('#0F141B'), card: _c('#19202A'), ink: _c('#E4E9F0'), muted: _c('#8D99AA'), line: _c('#2B3542'),
  tr: _c('#EE8579'), ok: _c('#3CC2B0'), en: _c('#C5CDD8'), ex: _c('#9AA6B6'), field: _c('#222B36'),
  solid: _c('#2F3B4C'), onSolid: _c('#F2F5F9'),
  kartBg: _c('#0F141B'), kartLine: _c('#2B3542'), yuzCizgi: _c('#2B3542'), ayrac: _c('#3A4554'), soft: _c('#222B36'),
  accent: _c('#5B8FD0'), green: _c('#35A867'), red: _c('#DE5F57'), redKoyu: _c('#E87A72'), scrim: const Color.fromRGBO(0, 0, 0, .6),
  goodBg: _c('#17352A'), badBg: _c('#3A1E1C'),
  altin: [_c('#3E3313'), _c('#5E4C17'), _c('#544314'), _c('#3E3313')], yaziIpucu: _c('#E2C463'),
  kutu: _c('#2A2410'), kutuCizgi: _c('#6B5A22'), kutuEtkin: _c('#C9A227'), kutuIpucu: _c('#9C8B55'), imlec: _c('#8A6A12'),
  klavye: _c('#151B23'), tus: _c('#2A3442'), tusBasili: _c('#3A4656'), tusIslev: _c('#3A4656'), tusIslevBasili: _c('#4A5768'),
  amber: _c('#E5892B'), neu: _c('#3A4554'), greenBg: _c('#17352A'), secgray: _c('#222B36'), secgrayInk: _c('#7C8899'),
  golge: const Color.fromRGBO(0, 0, 0, .35), dev: _c('#B27AD0'),
  ink2: _c('#C5CDD8'), izgara: _c('#e9ecf1'), eksen: _c('#c3c9d3'), s1: _c('#2a78d6'), s2: _c('#eb6834'),
  o: [_c('#86b6ef'), _c('#3987e5'), _c('#1c5cab'), _c('#0d366b')],
);

/// Sistemin açık/koyu ayarına göre tema.
Tema temaOf(BuildContext context) =>
    MediaQuery.platformBrightnessOf(context) == Brightness.dark ? koyuTema : acikTema;
