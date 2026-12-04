/*
 * Kart çevirme katmanı: kartın iki yüzü resim olarak yakalanır (RepaintBoundary → toImage), 64 sütunlu bir ağa doku
 * olarak kaplanır, ağ her karede cevirme_geometri.dart'taki hesapla (three.js ile birebir; test/cevirme_test.dart)
 * eğilir ve döner. 90°'yi geçince arka yüz görünür. Katman bütün ekranın üstünde çizer ama kartın 64 px çevresiyle
 * kırpılır; dokunuşları geçirir. iptal(): süren çevirmeyi bırakır, bitti çağrılmaz.
 *
 * hazirla(onAnahtar, arkaAnahtar) → (on, arka) ya da null: yüzler önceden yakalanır.
 * oynat(onAnahtar, arkaAnahtar, hazir, kart, s, yakalandi, ilkKare, bitti):
 *   anahtarlar: yakalanacak yüzlerin RepaintBoundary'si (çevresinde PAY kadar saydam pay; hazir verildiyse yakalanmaz),
 *   kart: katmandaki yeri, s: -1 sol kenar menteşe (sağa basıldı), 1 sağ kenar. yakalandi(): yüzler alındı,
 *   ilkKare(): katman ilk kez çizdi (asıl kart gizlenebilir), bitti(ok): ok=false → yakalanamadı.
 */
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'cevirme_geometri.dart';

const double _KIRP = 64;

typedef Yuzler = (ui.Image, ui.Image);

Future<ui.Image?> yuzYakala(GlobalKey k) async {
  final r = k.currentContext?.findRenderObject();
  if (r is! RenderRepaintBoundary || !r.attached) return null;
  final dpr = MediaQuery.maybeDevicePixelRatioOf(k.currentContext!) ?? 1;
  try {
    // Henüz boyanmadıysa bir kare bekle.
    if (r.debugNeedsPaint) await SchedulerBinding.instance.endOfFrame;
    if (!r.attached) return null;
    return await r.toImage(pixelRatio: dpr);
  } catch (_) {
    return null;
  }
}

class _Is {
  final ui.Image on, arka;
  final Float32List dokuOn, dokuArka;
  final CevirmeAyari G;
  final Rect klip;
  final VoidCallback ilkKare;
  final void Function(bool) bitti;
  final int surum;
  _Is(this.on, this.arka, this.dokuOn, this.dokuArka, this.G, this.klip, this.ilkKare, this.bitti, this.surum);
}

class Cevirme extends StatefulWidget {
  const Cevirme({super.key});
  @override
  State<Cevirme> createState() => CevirmeDurumu();
}

class CevirmeDurumu extends State<Cevirme> with SingleTickerProviderStateMixin {
  _Is? _is;
  int _surum = 0;   // iptal edilen çevirmenin geç gelen adımları yok sayılır
  double _p = 0;
  late final Ticker _ticker = createTicker(_adim);

  Future<Yuzler?> hazirla(GlobalKey onA, GlobalKey arkaA) async {
    final l = await Future.wait([yuzYakala(onA), yuzYakala(arkaA)]);
    return l[0] != null && l[1] != null ? (l[0]!, l[1]!) : null;
  }

  Future<void> oynat({
    required GlobalKey onA, required GlobalKey arkaA, Yuzler? hazir, required Rect kart, required int s,
    required VoidCallback yakalandi, required VoidCallback ilkKare, required void Function(bool ok) bitti,
  }) async {
    final benim = ++_surum;
    final y = hazir ?? await hazirla(onA, arkaA);
    if (benim != _surum || !mounted) return;
    yakalandi();
    if (y == null) { bitti(false); return; }
    final G = CevirmeAyari(W: kart.width, H: kart.height, s: s, ox: kart.left, oy: kart.top);
    _ticker.stop();
    setState(() {
      _p = 0;
      _is = _Is(y.$1, y.$2,
          dokuNoktalari(y.$1.width.toDouble(), y.$1.height.toDouble(), false),
          dokuNoktalari(y.$2.width.toDouble(), y.$2.height.toDouble(), true),
          G, kart.inflate(_KIRP), ilkKare, bitti, benim);
    });
    SchedulerBinding.instance.addPostFrameCallback((_) { if (_is?.surum == benim) ilkKare(); });
    _ticker.start();
  }

  void _adim(Duration t) {
    final i = _is;
    if (i == null) { _ticker.stop(); return; }
    final p = (t.inMicroseconds / 1000 / cevirmeSuresi).clamp(0.0, 1.0);
    setState(() => _p = p);
    if (p >= 1) {
      _ticker.stop();
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (i.surum != _surum || !mounted) return;
        setState(() => _is = null);
        i.bitti(true);
      });
    }
  }

  void iptal() {
    _surum++;
    _ticker.stop();
    if (mounted && _is != null) setState(() => _is = null);
  }

  @override
  void dispose() { _ticker.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final i = _is;
    if (i == null) return const SizedBox.shrink();
    return IgnorePointer(child: CustomPaint(size: Size.infinite, painter: _Boya(i, _p)));
  }
}

class _Boya extends CustomPainter {
  final _Is i;
  final double p;
  _Boya(this.i, this.p);

  @override
  void paint(Canvas c, Size s) {
    final k = cevirmeKaresi(i.G, p);
    final resim = k.arka ? i.arka : i.on;
    final paint = Paint()
      ..isAntiAlias = true
      ..filterQuality = FilterQuality.medium   // kıvrılan kenarda doku net kalsın
      ..shader = ImageShader(resim, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage, filterQuality: FilterQuality.medium);
    c.save();
    c.clipRect(i.klip);
    c.drawVertices(
      ui.Vertices.raw(VertexMode.triangles, k.noktalar, textureCoordinates: k.arka ? i.dokuArka : i.dokuOn, indices: k.sira),
      BlendMode.srcOver,
      paint,
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_Boya o) => o.p != p || o.i != i;
}
