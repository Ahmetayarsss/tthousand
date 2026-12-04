/*
 * İlerleme: genel olgun/öğreniliyor/yeni, seviyeye göre, 30 kısım, son sınavlar. Hesaplar ilerleme/veri.dart'ta.
 * Kaydırma: sağa Kartlar.
 */
import 'package:flutter/widgets.dart';

import '../bilesenler/kaydir.dart';
import '../bilesenler/pano.dart';
import '../cekirdek/cekirdek.dart';
import '../ilerleme/veri.dart' as V;
import '../kartlar/oturum.dart' show OTURUM_ANAHTARI;
import '../tema.dart';

double _oran(int x, int top) => top > 0 ? x / top : 0;

/// Yan yana renkli parçalar (oranları toplamı ≤ 1), kalanı zemin rengi.
Widget seritCubuk(double h, double r, Color zemin, List<(double, Color)> parca) => ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: Container(
        height: h, color: zemin,
        child: LayoutBuilder(builder: (context, k) => Row(children: [
              for (final (o, c) in parca) Container(width: k.maxWidth * o.clamp(0.0, 1.0), color: c),
            ])),
      ),
    );

Widget rozet(String m, Color c, {double boy = 13, double yatay = 6, double dikey = 3, double genislik = 0}) => Container(
      width: genislik > 0 ? genislik : null,
      padding: EdgeInsets.symmetric(horizontal: genislik > 0 ? 0 : yatay, vertical: dikey),
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)),
      child: Text(m, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, fontSize: boy, color: const Color(0xFFFFFFFF))),
    );

class IlerlemeEkrani extends StatefulWidget {
  const IlerlemeEkrani({super.key});
  @override
  State<IlerlemeEkrani> createState() => _IlerlemeEkraniState();
}

class _IlerlemeEkraniState extends State<IlerlemeEkrani> {
  late final String baslik;
  late final top = SRS.totals();
  late final seviye = V.seviyeler(SRS, GRUPLAR);
  late final kisim = V.kisimlar(SRS, GRUPLAR);
  late final List<V.SinavSatiri> sinav;

  @override
  void initState() {
    super.initState();
    final lv = SRS.topLevel();
    baslik = '${SRS.inCycle()}${lv != null ? ' · $lv' : ''}';
    sinav = V.sonSinavlar(SRS.getJ(OTURUM_ANAHTARI, []));
    OXLOG.add('sayfa', {'p': 'istatistik'});
  }

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), T = top;
    final sinifRengi = {'iyi': t.green, 'orta': t.amber, 'dusuk': t.red};
    return Kaydir(
      ad: 'ilerleme',
      child: Container(
        color: t.kartBg,
        child: SafeArea(
          child: SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Semantics(header: true, child: Text('İlerleme', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: t.ink))),
                        const SizedBox(height: 2),
                        Text(baslik, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: t.muted)),
                      ]),
                    ),
                    Pano(baslik: 'Genel', children: [
                      Row(children: [
                        for (final (i, (n, ad, renk)) in [(T.mature, 'Olgun', t.green), (T.learning, 'Öğreniliyor', t.amber), (T.fresh, 'Yeni', t.ink)].indexed) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                              decoration: BoxDecoration(color: t.kartBg, borderRadius: BorderRadius.circular(12)),
                              child: Column(children: [
                                Text('$n', style: TextStyle(fontSize: 26, height: 1, fontWeight: FontWeight.w800, color: renk)),
                                const SizedBox(height: 4),
                                Text(ad, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: t.muted)),
                              ]),
                            ),
                          ),
                        ],
                      ]),
                      const SizedBox(height: 14),
                      seritCubuk(12, 8, t.neu, [(_oran(T.mature, T.total), t.green), (_oran(T.learning, T.total), t.amber)]),
                    ]),
                    Pano(baslik: 'Seviyeye göre', children: [
                      for (final x in seviye)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(children: [
                            rozet(x.lv, t.accent, genislik: 34),
                            const SizedBox(width: 10),
                            Expanded(child: seritCubuk(9, 6, t.neu, [(_oran(x.mature, x.total), t.green)])),
                            const SizedBox(width: 10),
                            SizedBox(width: 62, child: Text('${x.mature}/${x.total}', textAlign: TextAlign.right,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.muted))),
                          ]),
                        ),
                    ]),
                    Pano(baslik: 'Kısımlar', children: [
                      Transform.translate(
                        offset: const Offset(0, -4),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(children: [
                            for (final (ad, renk) in [('olgun', t.green), ('öğreniliyor', t.amber), ('yeni', t.neu)]) ...[
                              Container(width: 9, height: 9, decoration: BoxDecoration(color: renk, borderRadius: BorderRadius.circular(3))),
                              const SizedBox(width: 4),
                              Text(ad, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: t.muted)),
                              const SizedBox(width: 12),
                            ],
                          ]),
                        ),
                      ),
                      LayoutBuilder(builder: (context, k) {
                        final w = (k.maxWidth - 16) / 3;
                        return Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final x in kisim)
                            Container(
                              width: w,
                              padding: const EdgeInsets.fromLTRB(8, 9, 8, 8),
                              decoration: BoxDecoration(
                                color: x.durum == 'tamam' ? t.greenBg : x.durum == 'acik' ? t.card : t.secgray,
                                border: Border.all(color: x.durum == 'tamam' ? t.green : t.kartLine, width: 1.5),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                  Flexible(child: Text('Kısım ${x.no}', maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: t.ink))),
                                  rozet(x.level, t.accent, boy: 10, dikey: 1),
                                ]),
                                Padding(
                                  padding: const EdgeInsets.only(top: 7, bottom: 6),
                                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                    for (final (n, c) in [(x.c.mature, t.green), (x.c.learning, t.amber), (x.c.fresh, t.secgrayInk)])
                                      Text('$n', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c)),
                                  ]),
                                ),
                                seritCubuk(5, 3, t.neu, [(_oran(x.c.mature, x.c.total), t.green), (_oran(x.c.learning, x.c.total), t.amber)]),
                              ]),
                            ),
                        ]);
                      }),
                    ]),
                    Pano(baslik: 'Son sınavlar', children: [
                      if (sinav.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Text('Henüz sınav yapmadın. Çalışma sayfasında “Sınav”ı dene.', textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13, color: t.muted)),
                        )
                      else
                        for (final (i, e) in sinav.indexed)
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(border: i > 0 ? Border(top: BorderSide(color: t.kartLine)) : null),
                            child: Row(children: [
                              Text('${e.ok}/${e.n}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: t.ink)),
                              const SizedBox(width: 10),
                              Expanded(child: Text(e.ayrinti, style: TextStyle(fontSize: 11.5, color: t.muted))),
                              const SizedBox(width: 10),
                              Text('%${e.yuzde}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: sinifRengi[e.sinif])),
                            ]),
                          ),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
