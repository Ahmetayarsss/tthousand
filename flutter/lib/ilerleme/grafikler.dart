/*
 * İstatistikler sayfasının grafikleri (CustomPainter). Bir işarete dokununca ipucu kutusu açılır (değer önde, etiket
 * arkada), işaretin alanı hafifçe koyulaşır; doğruluk çizgisinde parmak en yakın güne oturur. Eksen yazıları çizim
 * alanının dışına taşabilir (kartın iç boşluğuna), "1.500" ya da sondaki "%100" kesilmez.
 * Ipucu (grafik, i, x, y, baslik, satirlar) ekran tutar; goster(grafik, ipucu | null).
 */
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../cekirdek/srs.dart';
import '../tema.dart';
import 'veri.dart' as V;

class IpSatir { final Color? c; final String v, l; const IpSatir(this.v, this.l, [this.c]); }

class Ipucu {
  final String grafik;
  final int i;
  final double x, y;
  final String baslik;
  final List<IpSatir> satirlar;
  const Ipucu(this.grafik, this.i, this.x, this.y, this.baslik, [this.satirlar = const []]);
}

typedef Goster = void Function(String grafik, Ipucu? ip);

const _vurgu = Color.fromRGBO(27, 36, 48, .05);

// ---- çizim yardımcıları ----
void _yazi(Canvas c, String m, double x, double y, Color renk, {String anchor = 'start', bool kalin = false, double boy = 11}) {
  final tp = TextPainter(
    text: TextSpan(text: m, style: TextStyle(fontSize: boy, color: renk, fontWeight: kalin ? FontWeight.w700 : FontWeight.w400)),
    textDirection: TextDirection.ltr,
  )..layout();
  final dx = anchor == 'end' ? -tp.width : anchor == 'middle' ? -tp.width / 2 : 0.0;
  // SVG'de y yazının taban çizgisi.
  tp.paint(c, Offset(x + dx, y - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
}

void _cizgi(Canvas c, double x1, double y1, double x2, double y2, Color renk, [double w = 1]) =>
    c.drawLine(Offset(x1, y1), Offset(x2, y2), Paint()..color = renk..strokeWidth = w);

/// Veri ucu yuvarlak, taban kare: yukarı sütun.
Path sutunYolu(double x, double y, double w, double h, double r) {
  r = math.min(r, math.min(w / 2, h));
  return Path()
    ..moveTo(x, y + h)
    ..lineTo(x, y + r)
    ..quadraticBezierTo(x, y, x + r, y)
    ..lineTo(x + w - r, y)
    ..quadraticBezierTo(x + w, y, x + w, y + r)
    ..lineTo(x + w, y + h)
    ..close();
}

/// Sağa çubuk.
Path cubukYolu(double x, double y, double w, double h, double r) {
  r = math.min(r, math.min(h / 2, w));
  return Path()
    ..moveTo(x, y)
    ..lineTo(x + w - r, y)
    ..quadraticBezierTo(x + w, y, x + w, y + r)
    ..lineTo(x + w, y + h - r)
    ..quadraticBezierTo(x + w, y + h, x + w - r, y + h)
    ..lineTo(x, y + h)
    ..close();
}

class _Boya extends CustomPainter {
  final void Function(Canvas c, Size s) f;
  final Object? anahtar;
  _Boya(this.f, this.anahtar);
  @override
  void paint(Canvas c, Size s) => f(c, s);
  @override
  bool shouldRepaint(_Boya o) => true;
}

/// Grafiğin kabı: genişliği ölçer, dokunuşları (yarışmasız) grafiğe verir, ipucunu üstüne çizer.
class _Kap extends StatelessWidget {
  final String id;
  final Ipucu? ip;
  final double H;
  final String etiket;
  final void Function(Canvas c, double W) ciz;
  final void Function(double W, double x, double y)? dokun;
  final Widget? alt;
  const _Kap({required this.id, required this.ip, required this.H, required this.etiket, required this.ciz, this.dokun, this.alt});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    return LayoutBuilder(builder: (context, k) {
      final W = k.maxWidth.roundToDouble();
      final d = dokun;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Stack(clipBehavior: Clip.none, children: [
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: d == null ? null : (e) { IpucuKapatici.tutuldu = true; d(W, e.localPosition.dx, e.localPosition.dy); },
            onPointerMove: d == null ? null : (e) => d(W, e.localPosition.dx, e.localPosition.dy),
            child: Semantics(label: etiket, child: CustomPaint(size: Size(W, H), painter: _Boya((c, _) => ciz(c, W), ip))),
          ),
          if (ip != null && ip!.grafik == id) _IpucuKutusu(key: ValueKey(ip), ip: ip!, genislik: W, t: t),
        ]),
        ?alt,
      ]);
    });
  }
}

/// İpucu kutusu: değer önde, etiket arkada; kabın içinde kalır.
class _IpucuKutusu extends StatefulWidget {
  final Ipucu ip;
  final double genislik;
  final Tema t;
  const _IpucuKutusu({super.key, required this.ip, required this.genislik, required this.t});
  @override
  State<_IpucuKutusu> createState() => _IpucuKutusuState();
}

class _IpucuKutusuState extends State<_IpucuKutusu> {
  final _a = GlobalKey();
  Size? _boy;
  @override
  Widget build(BuildContext context) {
    final t = widget.t, ip = widget.ip, b = _boy;
    if (b == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final r = _a.currentContext?.findRenderObject() as RenderBox?;
        if (mounted && r != null && r.hasSize) setState(() => _boy = r.size);
      });
    }
    final left = b != null ? math.max(0.0, math.min(widget.genislik - b.width, ip.x - b.width / 2)) : 0.0;
    final top = b != null ? math.max(-6.0, ip.y - b.height - 10) : 0.0;
    return Positioned(
      left: left, top: top,
      child: IgnorePointer(
        child: Opacity(
          opacity: b != null ? 1 : 0,
          child: Container(
            key: _a,
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
            decoration: BoxDecoration(
              color: t.card, border: Border.all(color: t.kartLine), borderRadius: BorderRadius.circular(10),
              boxShadow: const [BoxShadow(color: Color.fromRGBO(20, 30, 50, .14), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(ip.baslik, maxLines: 1, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: t.ink)),
              for (final r in ip.satirlar)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (r.c != null) ...[Container(width: 10, height: 2, decoration: BoxDecoration(color: r.c, borderRadius: BorderRadius.circular(1))), const SizedBox(width: 6)],
                    Text.rich(TextSpan(children: [
                      TextSpan(text: r.v, style: TextStyle(fontWeight: FontWeight.w700, color: t.ink)),
                      TextSpan(text: ' ${r.l}'),
                    ]), maxLines: 1, style: TextStyle(fontSize: 12, color: t.ink2)),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Sayfadaki boş yere dokununca ipucu kapanır; grafiğe dokunulduysa (aynı dokunuş) kapanmaz.
class IpucuKapatici extends StatelessWidget {
  static bool tutuldu = false;
  final VoidCallback kapat;
  final Widget child;
  const IpucuKapatici({super.key, required this.kapat, required this.child});
  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) { if (!tutuldu) kapat(); tutuldu = false; },
        child: child,
      );
}

// ---------- Günlük cevaplar: yığılmış sütun (doğru altta, yanlış üstte) ----------
class GunlukCevaplar extends StatelessWidget {
  final Srs srs;
  final List<V.GunSayisi> gunler;
  final Ipucu? ip;
  final Goster goster;
  const GunlukCevaplar({super.key, required this.srs, required this.gunler, required this.ip, required this.goster});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    const H = 170.0, ml = 30.0, mr = 6.0, mt = 8.0, mb = 22.0, ph = H - mt - mb;
    final sc = V.eksen(gunler.map((x) => x.n).reduce(math.max), 4), mx = sc.max;
    double y(num v) => mt + ph - (v / mx) * ph;
    final son = gunler.length - 1;
    return _Kap(
      id: 'gunluk', ip: ip, H: H, etiket: 'Son 30 gün günlük cevaplar',
      dokun: (W, px, py) {
        final band = (W - ml - mr) / gunler.length, i = ((px - ml) / band).floor();
        if (i < 0 || i >= gunler.length || py < mt || py > mt + ph) return;
        final x = gunler[i];
        goster('gunluk', Ipucu('gunluk', i, ml + band * i + band / 2, y(x.n), '${V.gunAy(srs, x.d)} · ${V.sayi(x.n)} cevap', x.n > 0
            ? [IpSatir(V.sayi(x.ok), 'doğru', t.s1), IpSatir(V.sayi(x.bad), 'yanlış', t.s2), IpSatir('%${(x.ok / x.n * 100).round()}', 'doğruluk')]
            : const []));
      },
      ciz: (c, W) {
        final pw = W - ml - mr, band = pw / gunler.length, bw = math.max(3.0, math.min(24.0, band - 3));
        for (double v = 0; v <= mx; v += sc.step) {
          final yy = y(v).roundToDouble() + 0.5;
          _cizgi(c, ml, yy, W - mr, yy, v > 0 ? t.izgara : t.eksen);
          _yazi(c, V.sayi(v), ml - 6, yy + 4, t.muted, anchor: 'end');
        }
        for (var i = 0; i < gunler.length; i++) {
          final x = gunler[i], cx = ml + band * i + (band - bw) / 2;
          if (x.ok > 0) {
            final top = y(x.ok), h = mt + ph - top;
            c.drawPath(x.bad > 0 ? (Path()..addRect(Rect.fromLTRB(cx, top, cx + bw, mt + ph))) : sutunYolu(cx, top, bw, h, 4), Paint()..color = t.s1);
          }
          if (x.bad > 0) {
            final base = x.ok > 0 ? y(x.ok) - 2 : mt + ph, top = y(x.n) - (x.ok > 0 ? 2 : 0), h = base - top;
            if (h > 0) c.drawPath(sutunYolu(cx, top, bw, h, 4), Paint()..color = t.s2);
          }
          if (ip != null && ip!.grafik == 'gunluk' && ip!.i == i) c.drawRect(Rect.fromLTWH(ml + band * i, mt, band, ph), Paint()..color = _vurgu);
        }
        for (var i = 0; i < gunler.length; i++) {
          if ((son - i) % 7 == 0) _yazi(c, i == son ? 'Bugün' : V.gunAy(srs, gunler[i].d), ml + band * i + band / 2, H - 6, t.muted, anchor: i == son ? 'end' : 'middle');
        }
        if (!gunler.any((x) => x.n > 0)) _yazi(c, 'Henüz sınav cevabı yok', ml + pw / 2, mt + ph / 2, t.muted, anchor: 'middle', boy: 12);
      },
    );
  }
}

// ---------- Günlük doğruluk: çizgi (cevap olmayan günde kopar) ----------
class GunlukDogruluk extends StatelessWidget {
  final Srs srs;
  final List<V.GunSayisi> gunler;
  final Ipucu? ip;
  final Goster goster;
  const GunlukDogruluk({super.key, required this.srs, required this.gunler, required this.ip, required this.goster});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    const H = 150.0, ml = 34.0, mr = 34.0, mt = 10.0, mb = 22.0, ph = H - mt - mb;
    final son = gunler.length - 1;
    double y(num v) => mt + ph - (v / 100) * ph;
    final pts = [for (var i = 0; i < gunler.length; i++) gunler[i].n > 0 ? (i: i, v: gunler[i].ok / gunler[i].n * 100, d: gunler[i]) : null];
    final sonNokta = pts.lastWhere((p) => p != null, orElse: () => null);
    final secili = ip != null && ip!.grafik == 'dogruluk' ? pts[ip!.i] : null;
    const beyaz = Color(0xFFFFFFFF);
    void nokta(Canvas c, double x, double yy, double r) {
      c.drawCircle(Offset(x, yy), r, Paint()..color = t.s1);
      c.drawCircle(Offset(x, yy), r, Paint()..color = beyaz..style = PaintingStyle.stroke..strokeWidth = 2);
    }
    return _Kap(
      id: 'dogruluk', ip: ip, H: H, etiket: 'Son 30 gün günlük doğruluk',
      dokun: sonNokta == null ? null : (W, px, py) {   // yalnız çizim alanında (eksen yazıları dışarıda)
        final pw = W - ml - mr;
        double x(int i) => ml + pw * i / son;
        if (px < ml - 6 || px > ml + pw + 6 || py < mt || py > mt + ph) return;
        ({int i, double v, V.GunSayisi d})? en;
        for (final p in pts) { if (p != null && (en == null || (x(p.i) - px).abs() < (x(en.i) - px).abs())) en = p; }
        if (en != null) {
          goster('dogruluk', Ipucu('dogruluk', en.i, x(en.i), y(en.v), '%${en.v.round()}', [IpSatir(V.gunAy(srs, en.d.d), '· ${en.d.ok}/${en.d.n} doğru', t.s1)]));
        }
      },
      ciz: (c, W) {
        final pw = W - ml - mr;
        double x(int i) => ml + pw * i / son;
        for (final v in [0, 25, 50, 75, 100]) {
          final yy = y(v).roundToDouble() + 0.5;
          _cizgi(c, ml, yy, W - mr, yy, v > 0 ? t.izgara : t.eksen);
          _yazi(c, '%$v', ml - 6, yy + 4, t.muted, anchor: 'end');
        }
        final yol = Path();
        var bos = true;
        for (var i = 0; i < pts.length; i++) {
          final p = pts[i];
          if (p == null) continue;
          if (i > 0 && pts[i - 1] != null) { yol.lineTo(x(i), y(p.v)); } else { yol.moveTo(x(i), y(p.v)); }
          bos = false;
        }
        if (!bos) {
          c.drawPath(yol, Paint()..color = t.s1..style = PaintingStyle.stroke..strokeWidth = 2..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
        }
        for (final p in pts) {
          if (p != null && !((p.i > 0 && pts[p.i - 1] != null) || (p.i < son && pts[p.i + 1] != null))) nokta(c, x(p.i), y(p.v), 4);
        }
        if (sonNokta != null) {
          nokta(c, x(sonNokta.i), y(sonNokta.v), 4);
          _yazi(c, '%${sonNokta.v.round()}', x(sonNokta.i) + 7, y(sonNokta.v) + 4, t.ink, kalin: true);
        }
        for (var i = 0; i < gunler.length; i++) {
          if ((son - i) % 7 == 0) _yazi(c, i == son ? 'Bugün' : V.gunAy(srs, gunler[i].d), x(i), H - 6, t.muted, anchor: i == son ? 'end' : 'middle');
        }
        if (sonNokta == null) _yazi(c, 'Henüz sınav cevabı yok', ml + pw / 2, mt + ph / 2, t.muted, anchor: 'middle', boy: 12);
        if (secili != null) {
          _cizgi(c, x(secili.i), mt, x(secili.i), mt + ph, t.eksen);
          nokta(c, x(secili.i), y(secili.v), 5);
        }
      },
    );
  }
}

// ---------- Kutu dağılımı: yatay çubuk, sıralı tek renk tonları ----------
const KUTULAR = ['Kutu 1 · 1 gün', 'Kutu 2 · 3 gün', 'Kutu 3 · 7 gün', 'Olgun · 7–60 gün'];

class KutuDagilimi extends StatelessWidget {
  final List<int> sayilar;
  final Ipucu? ip;
  final Goster goster;
  const KutuDagilimi({super.key, required this.sayilar, required this.ip, required this.goster});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    final tot = sayilar.fold(0, (a, b) => a + b);
    const rowH = 34.0, bh = 16.0, ml = 104.0, mr = 46.0, H = rowH * 4 + 4;
    final mx = math.max(1, sayilar.reduce(math.max));
    return _Kap(
      id: 'kutu', ip: ip, H: H, etiket: 'Kutu dağılımı',
      alt: tot == 0 ? Padding(padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('Henüz çalışılan kelime yok', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: t.muted))) : null,
      dokun: (W, px, py) {
        final i = ((py - 4) / rowH).floor();
        if (i < 0 || i > 3) return;
        final v = sayilar[i], yy = 4 + i * rowH + (rowH - bh) / 2, w = v / mx * (W - ml - mr);
        goster('kutu', Ipucu('kutu', i, ml + math.max(w, 30) / 2, yy, '${V.sayi(v)} kelime',
            [IpSatir(tot > 0 ? '%${(v / tot * 100).round()}' : '%0', KUTULAR[i], t.o[i])]));
      },
      ciz: (c, W) {
        final pw = W - ml - mr;
        _cizgi(c, ml + 0.5, 2, ml + 0.5, H - 2, t.eksen);
        for (var i = 0; i < 4; i++) {
          final v = sayilar[i], yy = 4 + i * rowH + (rowH - bh) / 2, w = v / mx * pw;
          if (ip != null && ip!.grafik == 'kutu' && ip!.i == i) c.drawRect(Rect.fromLTWH(0, 4 + i * rowH, W, rowH), Paint()..color = _vurgu);
          _yazi(c, KUTULAR[i], ml - 8, yy + bh / 2 + 4, t.ink2, anchor: 'end', boy: 12);
          if (v > 0) c.drawPath(cubukYolu(ml + 1, yy, w, bh, 4), Paint()..color = t.o[i]);
          _yazi(c, V.sayi(v), ml + 1 + w + 6, yy + bh / 2 + 4, t.ink, kalin: true, boy: 12);
        }
      },
    );
  }
}

// ---------- Önümüzdeki 7 gün: tek seri sütun, değer tepede ----------
class YediGun extends StatelessWidget {
  final Srs srs;
  final List<V.GunTekrar> gunler;
  final Ipucu? ip;
  final Goster goster;
  const YediGun({super.key, required this.srs, required this.gunler, required this.ip, required this.goster});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    const H = 150.0, ml = 6.0, mr = 6.0, mt = 18.0, mb = 22.0, ph = H - mt - mb;
    final mx = math.max(1, gunler.map((x) => x.n).reduce(math.max));
    double y(num v) => mt + ph - (v / mx) * ph;
    return _Kap(
      id: 'yedi', ip: ip, H: H, etiket: 'Önümüzdeki 7 günün tekrar yükü',
      dokun: (W, px, _) {
        final band = (W - ml - mr) / 7, bw = math.min(24.0, band - 8), i = ((px - ml) / band).floor();
        if (i < 0 || i > 6) return;
        final x = gunler[i], cx = ml + band * i + (band - bw) / 2;
        goster('yedi', Ipucu('yedi', i, cx + bw / 2, y(x.n), '${V.sayi(x.n)} tekrar', [IpSatir(V.gunAyYil(srs, x.d), V.gunAdi(srs, i, x.d), t.s1)]));
      },
      ciz: (c, W) {
        final band = (W - ml - mr) / 7, bw = math.min(24.0, band - 8);
        _cizgi(c, ml, mt + ph + 0.5, W - mr, mt + ph + 0.5, t.eksen);
        for (var i = 0; i < 7; i++) {
          final x = gunler[i], cx = ml + band * i + (band - bw) / 2, top = y(x.n);
          if (x.n > 0) c.drawPath(sutunYolu(cx, top, bw, mt + ph - top, 4), Paint()..color = t.s1);
          _yazi(c, V.sayi(x.n), cx + bw / 2, top - 5, t.ink, anchor: 'middle', kalin: true, boy: 12);
          _yazi(c, V.gunAdi(srs, i, x.d), cx + bw / 2, H - 6, t.muted, anchor: 'middle');
          if (ip != null && ip!.grafik == 'yedi' && ip!.i == i) c.drawRect(Rect.fromLTWH(ml + band * i, 0, band, H), Paint()..color = _vurgu);
        }
      },
    );
  }
}

// ---------- Tablo ----------
/// Sütun genişliği içeriğe göre: en uzun yazının uzunluğuyla orantılı.
class Tablo extends StatelessWidget {
  final List<String> basliklar;
  final List<List<String>> satirlar;
  final List<int> sayiSutun, trSutun;
  const Tablo({super.key, required this.basliklar, required this.satirlar, this.sayiSutun = const [], this.trSutun = const []});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    final agirlik = [
      for (var i = 0; i < basliklar.length; i++)
        [5, basliklar[i].length, ...satirlar.map((r) => r[i].length)].reduce(math.max),
    ];
    TextAlign hiza(int i) => sayiSutun.contains(i) ? TextAlign.right : TextAlign.left;
    Widget satir(List<Widget> c) => Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.kartLine))),
          child: Row(children: c),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        satir([
          for (var i = 0; i < basliklar.length; i++)
            Expanded(flex: agirlik[i], child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(basliklar[i], textAlign: hiza(i), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: t.muted)))),
        ]),
        for (final r in satirlar)
          satir([
            for (var i = 0; i < r.length; i++)
              Expanded(flex: agirlik[i], child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(r[i], textAlign: hiza(i),
                      style: TextStyle(fontSize: 12.5, color: trSutun.contains(i) ? t.tr : t.ink, fontFeatures: const [FontFeature.tabularFigures()])))),
          ]),
      ]),
    );
  }
}
