/*
 * Deste: üst üste duran DERINLIK kart (1 üst + 3 arka). Hareketler:
 *   yerleş: arka kartlar küçük (her kademe %3), 10 px aşağı, hafif eğik (-3,5°..3,5°) ve kaymış (-8..8 px);
 *           üst kart düz ve ortada. Kademe değişince 0,38 sn'de kayar.
 *   fırlat: Bildim → sağa / Bilemedim → sola (0,5 sn, kartonun hafif esnemesiyle), Test'te bilemeyince
 *           destenin altına iner (0,46 sn). Eski CSS anahtar kareleri aynen: her aralığın kendi eğrisi var.
 * Bakış: destenin perspektifi 1400 px, bakış noktası yüksekliğin %44'ü.
 * Yuva'yı GlobalKey<YuvaDurumu> ile sür: yerles(d, egim, kayma, anim), firlat(yon), sifirla().
 */
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

const int DERINLIK = 4;
const _KAY = Cubic(0.22, 0.61, 0.36, 1);
const _FIRLAT = Cubic(0.42, 0.03, 0.3, 1);
const _IN = Cubic(0.5, 0.04, 0.4, 1);

final _r = math.Random();
double rastgeleEgim() => _r.nextDouble() * 7 - 3.5;
double rastgeleKayma() => _r.nextDouble() * 16 - 8;

/// Bir değerin zaman içindeki yolu: başlangıçtan art arda (hedef, süre ms, eğri) parçaları.
class _Yol {
  final double bas;
  final List<(double, double, Curve)> p;
  _Yol(this.bas, this.p);
  double get sure => p.fold(0.0, (a, x) => a + x.$2);
  double deger(double ms) {
    var v = bas, t = ms;
    for (final x in p) {
      if (t <= x.$2) return v + (x.$1 - v) * x.$3.transform(x.$2 <= 0 ? 1 : (t / x.$2).clamp(0.0, 1.0));
      t -= x.$2;
      v = x.$1;
    }
    return v;
  }
}

class Yuva extends StatefulWidget {
  final int derinlik;
  final double egim, kayma;   // ilk yerleşim (sonra yerles ile)
  final bool ucuyor, gizli;
  final void Function(double rx)? onBas;   // rx: dokunulan yerin kartın genişliğine oranı (0 sol, 1 sağ)
  final Widget child;
  const Yuva({super.key, required this.derinlik, this.egim = 0, this.kayma = 0, this.ucuyor = false, this.gizli = false,
      this.onBas, required this.child});
  @override
  State<Yuva> createState() => YuvaDurumu();
}

class YuvaDurumu extends State<Yuva> with SingleTickerProviderStateMixin {
  // tx, ty, sc, rot, rx, op
  final List<double> _v = [0, 0, 1, 0, 0, 1];
  List<_Yol?> _yol = List.filled(6, null);
  late final AnimationController _a = AnimationController(vsync: this)..addListener(_adim);
  Size _boy = Size.zero;

  @override
  void initState() {
    super.initState();
    final d = widget.derinlik;
    _v.setAll(0, [d == 0 ? 0.0 : widget.kayma, d * 10.0, 1 - d * 0.03, d == 0 ? 0.0 : widget.egim, 0, 1]);
  }

  void _adim() {
    final ms = _a.value * (_a.duration?.inMilliseconds ?? 0);
    setState(() { for (var i = 0; i < 6; i++) { if (_yol[i] != null) _v[i] = _yol[i]!.deger(ms); } });
  }

  void _baslat(List<_Yol?> y) {
    _yol = y;
    final sure = y.fold(0.0, (a, x) => math.max(a, x?.sure ?? 0));
    _a.stop();
    if (sure <= 0) { _adim(); return; }
    _a.duration = Duration(milliseconds: sure.round());
    _a.forward(from: 0);
  }

  void yerles(int d, double egim, double kayma, [bool anim = true]) {
    final h = [d == 0 ? 0.0 : kayma, d * 10.0, 1 - d * 0.03, d == 0 ? 0.0 : egim];
    _v[4] = 0; _v[5] = 1;
    if (!anim) {
      _a.stop();
      setState(() { for (var i = 0; i < 4; i++) { _v[i] = h[i]; } _yol = List.filled(6, null); });
      return;
    }
    _baslat([for (var i = 0; i < 4; i++) _Yol(_v[i], [(h[i], 380, _KAY)]), null, null]);
  }

  /// yon: "right" | "left" | "sink". Yüzdeler kartın kendi boyuna göre.
  void firlat(String yon) {
    final W = _boy.width, H = _boy.height;
    if (yon == 'sink') {
      _baslat([
        null,
        _Yol(_v[1], [(18, 128.8, _IN), (66, 331.2, _IN)]),
        _Yol(_v[2], [(0.985, 128.8, _IN), (0.84, 331.2, _IN)]),
        null,
        _Yol(_v[4], [(14, 128.8, _IN), (2, 331.2, _IN)]),
        _Yol(_v[5], [(0, 460, _IN)]),
      ]);
      return;
    }
    final k = yon == 'right' ? 1.0 : -1.0;
    _baslat([
      _Yol(_v[0], [(-0.04 * k * W, 100, _FIRLAT), (1.32 * k * W, 400, _FIRLAT)]),
      _Yol(_v[1], [(-0.02 * H, 100, _FIRLAT), (0.16 * H, 400, _FIRLAT)]),
      _Yol(_v[2], [(1.025, 100, _FIRLAT), (0.9, 400, _FIRLAT)]),
      _Yol(_v[3], [(-5 * k, 100, _FIRLAT), (27 * k, 400, _FIRLAT)]),
      null,
      _Yol(_v[5], [(0, 500, _FIRLAT)]),
    ]);
  }

  void sifirla() {
    _a.stop();
    setState(() { _v.setAll(0, [0, 0, 1, 0, 0, 1]); _yol = List.filled(6, null); });
  }

  @override
  void dispose() { _a.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, k) {
      _boy = k.biggest;
      final oy = -0.06 * _boy.height;   // bakış noktası: merkezin %6 yukarısı
      final m = Matrix4.identity()
        ..translateByDouble(0, oy, 0, 1)
        ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 1400))
        ..translateByDouble(_v[0], -oy + _v[1], 0, 1)
        ..rotateZ(_v[3] * math.pi / 180)
        ..scaleByDouble(_v[2], _v[2], 1, 1)
        ..rotateX(_v[4] * math.pi / 180);
      final ust = widget.derinlik == 0;
      return Opacity(
        opacity: _v[5].clamp(0.0, 1.0),
        child: Transform(
          alignment: Alignment.center,
          transform: m,
          child: IgnorePointer(
            ignoring: !ust,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: ust && widget.onBas != null ? (e) => widget.onBas!(_boy.width > 0 ? e.localPosition.dx / _boy.width : 0.5) : null,
              child: Opacity(opacity: widget.gizli ? 0 : 1, child: widget.child),
            ),
          ),
        ),
      );
    });
  }
}
