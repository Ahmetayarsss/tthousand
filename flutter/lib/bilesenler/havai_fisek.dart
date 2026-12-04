/*
 * 3000 kelimenin hepsi çalışılınca Liste'de havai fişek + OLMİŞDUR: koyu panelde ~7 sn boyunca roketler yükselip
 * patlar; eskiler izi solarak kaybolur (son IZ karenin çizimleri SOLMA^k güçle yeniden çizilir). Dokununca baştan.
 * Fizik kare başınadır (her ekran karesinde bir adım).
 */
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

const _ZEMIN = Color(0xFF141B26);
const _IZ = 12;
const _SOLMA = 0.78;

Color _hsl(double h, double s, double l) => HSLColor.fromAHSL(1, ((h % 360) + 360) % 360, s / 100, l / 100).toColor();

class _Roket { double x, y; final double vy, ty, h; final Color c; _Roket(this.x, this.y, this.vy, this.ty, this.h, this.c); }
class _Parca { double x, y, vx, vy, l = 1; final Color c; _Parca(this.x, this.y, this.vx, this.vy, this.c); }
class _Cizim { final List<(double, double, double, Color)> r = []; final List<(double, double, double, Color)> p = []; }

class _Gosteri {
  final double W, H;
  final Random _r = Random();
  Duration? t0, son;
  bool bitti = false;
  final List<_Roket> roket = [];
  final List<_Parca> parca = [];
  final List<_Cizim> gecmis = [];
  _Gosteri(this.W, this.H);

  void adim(Duration t) {
    t0 ??= t; son ??= t;
    if (bitti) return;
    final ms = (t - t0!).inMilliseconds;
    if (ms < 7000 && (t - son!).inMilliseconds > 420 + _r.nextDouble() * 300) {
      void at() {
        final h = _r.nextDouble() * 360;
        roket.add(_Roket(W * (0.15 + _r.nextDouble() * 0.7), H, -(H * 0.018 + _r.nextDouble() * H * 0.006),
            H * (0.15 + _r.nextDouble() * 0.35), h, _hsl(h, 90, 75)));
      }
      at();
      if (_r.nextDouble() < 0.35) at();
      son = t;
    }
    final c = _Cizim();
    roket.removeWhere((r) {
      final y0 = r.y;
      r.y += r.vy;
      c.r.add((r.x, y0, r.y, r.c));
      if (r.y <= r.ty) {
        final n = 60 + _r.nextInt(40);
        for (var i = 0; i < n; i++) {
          final a = _r.nextDouble() * pi * 2, v = 1 + _r.nextDouble() * 3.6, h = r.h + _r.nextDouble() * 40 - 20;
          parca.add(_Parca(r.x, r.y, cos(a) * v, sin(a) * v, _hsl(h, 95, 62)));
        }
        return true;
      }
      return false;
    });
    parca.removeWhere((p) {
      p.x += p.vx; p.y += p.vy; p.vy += 0.045; p.vx *= 0.985; p.vy *= 0.985; p.l -= 0.012;
      if (p.l <= 0) return true;
      c.p.add((p.x, p.y, p.l, p.c));
      return false;
    });
    gecmis.insert(0, c);
    if (gecmis.length > _IZ) gecmis.removeRange(_IZ, gecmis.length);
    if (ms >= 7000 && roket.isEmpty && parca.isEmpty) { bitti = true; gecmis.clear(); }
  }
}

class _Boya extends CustomPainter {
  final _Gosteri g;
  _Boya(this.g, Listenable l) : super(repaint: l);
  @override
  void paint(Canvas cv, Size s) {
    final cizgi = Paint()..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round..isAntiAlias = true;
    final nokta = Paint()..isAntiAlias = true;
    for (var k = g.gecmis.length - 1; k >= 0; k--) {
      final f = pow(_SOLMA, k).toDouble(), c = g.gecmis[k];
      for (final r in c.r) { cizgi.color = r.$4.withValues(alpha: f); cv.drawLine(Offset(r.$1, r.$2), Offset(r.$1, r.$3), cizgi); }
      for (final p in c.p) { nokta.color = p.$4.withValues(alpha: (p.$3 * f).clamp(0, 1)); cv.drawCircle(Offset(p.$1, p.$2), 1.8, nokta); }
    }
  }
  @override
  bool shouldRepaint(_Boya o) => o.g != g;
}

class _GosteriAlani extends StatefulWidget {
  final double W, H;
  const _GosteriAlani({super.key, required this.W, required this.H});
  @override
  State<_GosteriAlani> createState() => _GosteriAlaniState();
}

class _GosteriAlaniState extends State<_GosteriAlani> with SingleTickerProviderStateMixin {
  late final _Gosteri _g = _Gosteri(widget.W, widget.H);
  final ValueNotifier<int> _kare = ValueNotifier(0);
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((t) {
      _g.adim(t);
      _kare.value++;
      if (_g.bitti) _ticker.stop();
    })..start();
  }

  @override
  void dispose() { _ticker.dispose(); _kare.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Boya(_g, _kare), size: Size(widget.W, widget.H));
}

class HavaiFisek extends StatefulWidget {
  const HavaiFisek({super.key});
  @override
  State<HavaiFisek> createState() => _HavaiFisekState();
}

class _HavaiFisekState extends State<HavaiFisek> {
  int _tur = 0;
  @override
  Widget build(BuildContext context) {
    final h = max(320.0, MediaQuery.sizeOf(context).height * 0.62);
    return Semantics(
      button: true,
      label: 'Bütün kelimeler çalışılıyor. Havai fişek, tekrar için dokun',
      child: GestureDetector(
        onTap: () => setState(() => _tur++),
        child: Container(
          height: h,
          margin: const EdgeInsets.only(top: 6),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: _ZEMIN, borderRadius: BorderRadius.circular(20)),
          child: LayoutBuilder(builder: (context, k) => Stack(children: [
                _GosteriAlani(key: ValueKey(_tur), W: k.maxWidth, H: k.maxHeight),
                const Center(
                  child: Text('OLMİŞDUR',
                      style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 44, fontWeight: FontWeight.w900, letterSpacing: 1.76,
                          shadows: [Shadow(color: Color.fromRGBO(255, 200, 80, .55), blurRadius: 18, offset: Offset(0, 2))])),
                ),
              ])),
        ),
      ),
    );
  }
}
