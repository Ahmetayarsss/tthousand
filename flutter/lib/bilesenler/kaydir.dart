/*
 * Parmakla (bilgisayarda fareyle sürükleyerek) sayfa değiştirme: ekranın içeriğini sarar; nereye gidileceği
 * gezinme.dart → KOMSU'da. Kurallar: yatayda en az 50 px (hızlı fiskede 20 px) ve dikeyin 1,2 katı; dikeyde en az
 * 60 px (hızlı fiskede 25 px) ve yatayın 1,2 katı, yalnız sayfa en üstteyken aşağı çekince / en alttayken yukarı
 * itince (kenar: KenarIzleyici). Dokunuşlar yarışmaya girmez (Listener): listelerin kendi kaydırması bozulmaz.
 * kapali: kaydırma yok (ör. yazılı kartın klavyesi açıkken).
 * kaydirmayiEngelle(): sürgü gibi kendi kaydırması olan parça kullanılırken çağrılır; o sırada sayfa değişmez.
 */
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../gezinme.dart';

int _engel = 0;
void kaydirmayiEngelle() { _engel = DateTime.now().millisecondsSinceEpoch; }

class Kenar {
  final bool ust, alt;
  const Kenar(this.ust, this.alt);
}

class Kaydir extends StatefulWidget {
  final String ad;
  final Kenar? kenar;
  final bool kapali;
  final Widget child;
  const Kaydir({super.key, required this.ad, this.kenar, this.kapali = false, required this.child});
  @override
  State<Kaydir> createState() => _KaydirState();
}

class _KaydirState extends State<Kaydir> {
  int? _isaretci;
  Offset _bas = Offset.zero;
  Kenar _basKenar = const Kenar(false, false);
  VelocityTracker? _hiz;

  @override
  Widget build(BuildContext context) {
    final k = KOMSU[widget.ad] ?? const Komsu();
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        if (_isaretci != null || widget.kapali) return;
        if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryMouseButton) return;
        _isaretci = e.pointer;
        _bas = e.position;
        final kn = widget.kenar;
        _basKenar = Kenar(k.ust != null && kn != null && kn.ust, k.alt != null && kn != null && kn.alt);
        _hiz = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.position);
      },
      onPointerMove: (e) { if (e.pointer == _isaretci) _hiz?.addPosition(e.timeStamp, e.position); },
      onPointerCancel: (e) { if (e.pointer == _isaretci) _isaretci = null; },
      onPointerUp: (e) {
        if (e.pointer != _isaretci) return;
        _isaretci = null;
        if (widget.kapali || DateTime.now().millisecondsSinceEpoch - _engel < 1000) return;
        final v = _hiz?.getVelocity().pixelsPerSecond ?? Offset.zero;
        final dx = e.position.dx - _bas.dx, dy = e.position.dy - _bas.dy, ax = dx.abs(), ay = dy.abs();
        if (ay > ax * 1.2) {
          if (ay < 60 && !(ay >= 25 && v.dy.abs() >= 500)) return;
          if (dy > 0 && _basKenar.ust) { git(k.ust!); } else if (dy < 0 && _basKenar.alt) { git(k.alt!); }
          return;
        }
        if (ax < ay * 1.2 || (ax < 50 && !(ax >= 20 && v.dx.abs() >= 400))) return;
        if (dx < 0 && k.sol != null) { git(k.sol!); } else if (dx > 0 && k.sag != null) { git(k.sag!); }
      },
      child: widget.child,
    );
  }
}

/// Kaydırılan listenin kenarda olup olmadığını izler (dikey sayfa geçişi için). İçerik kaydırılamıyorsa iki kenar da açık.
/// builder(context, kenar, child): child, kaydırma bildirimlerini dinleyen sarmalayıcıyla birlikte verilir.
class KenarIzleyici extends StatefulWidget {
  final Widget Function(BuildContext context, Kenar kenar, Widget child) builder;
  final Widget child;
  const KenarIzleyici({super.key, required this.builder, required this.child});
  @override
  State<KenarIzleyici> createState() => _KenarIzleyiciState();
}

class _KenarIzleyiciState extends State<KenarIzleyici> {
  Kenar _k = const Kenar(true, true);

  bool _bildirim(ScrollMetricsNotification? m, ScrollNotification? s) {
    final metrik = m?.metrics ?? s?.metrics;
    if (metrik == null || metrik.axis != Axis.vertical) return false;
    final u = metrik.pixels <= metrik.minScrollExtent + 4, a = metrik.pixels >= metrik.maxScrollExtent - 8;
    if (u != _k.ust || a != _k.alt) setState(() => _k = Kenar(u, a));
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(
      context,
      _k,
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => _bildirim(n, null),
        child: NotificationListener<ScrollNotification>(onNotification: (n) => _bildirim(null, n), child: widget.child),
      ),
    );
  }
}
