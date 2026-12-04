/*
 * Yazılı kart (altın) için cevap kutusu + uygulama içi Türkçe Q klavye. Telefon klavyesi hiç açılmaz → kart boyutu
 * değişmez, otomatik düzeltme/öneri yok. Harfe basılır basılmaz yazar; ⌫ basılı tutulunca art arda siler (0,42 sn
 * sonra, 70 ms'de bir). En çok 40 harf; başta ve art arda boşluk yok. Uzun yazının sonu görünür (üç noktasız);
 * sondaki boşluk da görünür. Kontrolden sonra klavye iner, kutu doğru/yanlış renginde kalır, altta sonuç düğmesi.
 * Masaüstünde bilgisayarın klavyesi de yazar (kartlar.dart).
 */
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../tema.dart';

const SATIRLAR = ['qwertyuıopğü', 'asdfghjklşi', 'zxcvbnmöç'];

String harfEkle(String v, String ch) {
  if (v.length >= 40 || (ch == ' ' && (v.isEmpty || v.endsWith(' ')))) return v;
  return v + ch;
}

class _Imlec extends StatefulWidget {
  final Color renk;
  const _Imlec(this.renk);
  @override
  State<_Imlec> createState() => _ImlecState();
}

class _ImlecState extends State<_Imlec> {
  bool _gor = true;
  late final Timer _z = Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() => _gor = !_gor));
  @override
  void initState() { super.initState(); _z; }
  @override
  void dispose() { _z.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) =>
      Container(width: 2, height: 22, margin: const EdgeInsets.only(left: 1), color: _gor ? widget.renk : const Color(0x00000000));
}

class Kutu extends StatelessWidget {
  final String deger, ipucu;
  final bool? isaret;   // null: yazılıyor, true doğru, false yanlış
  const Kutu({super.key, required this.deger, required this.ipucu, this.isaret});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), on = isaret == null;
    final cizgi = on ? t.kutuEtkin : isaret! ? t.green : t.red;
    final zemin = on ? t.kutu : isaret! ? t.goodBg : t.badBg;
    return Padding(
      padding: const EdgeInsets.fromLTRB(3, 0, 3, 9),
      child: Semantics(
        label: ipucu,
        value: deger,
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: zemin,
            border: Border.all(color: cizgi, width: 2),
            borderRadius: BorderRadius.circular(12),
            boxShadow: on ? const [BoxShadow(color: Color.fromRGBO(201, 162, 39, .25), spreadRadius: 3)] : null,
          ),
          child: deger.isNotEmpty
              // Sola yaslı; kutuya sığmazsa sağa yaslanır: baş kısım soldan kırpılır, son harfler ve imleç görünür.
              ? ClipRect(
                  child: LayoutBuilder(builder: (context, k) => OverflowBox(
                        alignment: Alignment.centerRight,
                        minWidth: 0, maxWidth: double.infinity,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minWidth: k.maxWidth),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(deger.replaceAll(' ', ' '), maxLines: 1, softWrap: false,
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: t.ink)),
                            if (on) _Imlec(t.imlec),
                          ]),
                        ),
                      )),
                )
              : Row(children: [
                  if (on) _Imlec(t.imlec),
                  Flexible(child: Text(ipucu, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.kutuIpucu))),
                ]),
        ),
      ),
    );
  }
}

class _Tus extends StatefulWidget {
  final String etiket;
  final String? erisim, tur;   // tur: null (harf) | "fn" | "sp" | "go"
  final VoidCallback onBas;
  final VoidCallback? onBirak;
  final int esnek;
  const _Tus({required this.etiket, required this.onBas, this.onBirak, this.esnek = 10, this.tur, this.erisim});
  @override
  State<_Tus> createState() => _TusState();
}

class _TusState extends State<_Tus> {
  bool _basili = false;
  void _birak() { if (!_basili) return; setState(() => _basili = false); widget.onBirak?.call(); }
  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), tur = widget.tur;
    final zemin = tur == 'go'
        ? (_basili ? const Color(0xFF977522) : const Color(0xFFB8902C))
        : tur == 'fn' ? (_basili ? t.tusIslevBasili : t.tusIslev) : (_basili ? t.tusBasili : t.tus);
    final stil = tur == 'go'
        ? const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFFFFFFFF))
        : tur == 'fn' ? TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.ink)
        : tur == 'sp' ? TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.muted)
        : TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: t.ink);
    return Expanded(
      flex: widget.esnek,
      child: Semantics(
        button: true,
        label: widget.erisim ?? widget.etiket,
        child: Listener(
          onPointerDown: (_) { setState(() => _basili = true); widget.onBas(); },
          onPointerUp: (_) => _birak(),
          onPointerCancel: (_) => _birak(),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: zemin,
              borderRadius: BorderRadius.circular(7),
              boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 0, 0, .2), offset: Offset(0, 1))],
            ),
            child: Text(widget.etiket, style: stil, maxLines: 1, softWrap: false, overflow: TextOverflow.clip),
          ),
        ),
      ),
    );
  }
}

class Klavye extends StatefulWidget {
  final void Function(String) onHarf;
  final VoidCallback onSil, onKontrol;
  final String kontrolMetni;
  const Klavye({super.key, required this.onHarf, required this.onSil, required this.onKontrol, required this.kontrolMetni});
  @override
  State<Klavye> createState() => _KlavyeState();
}

class _KlavyeState extends State<Klavye> {
  Timer? _bekle, _tekrar;
  void _silBirak() { _bekle?.cancel(); _tekrar?.cancel(); }
  void _sil() {
    widget.onSil();
    _silBirak();
    _bekle = Timer(const Duration(milliseconds: 420), () { _tekrar = Timer.periodic(const Duration(milliseconds: 70), (_) => widget.onSil()); });
  }
  @override
  void dispose() { _silBirak(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    // esnek değerleri 10 ile çarpılmış (0,5 → 5).
    List<Widget> harfler(String dizi) => [for (final c in dizi.split('')) _Tus(etiket: c, onBas: () => widget.onHarf(c))];
    Widget bosluk(int f) => Expanded(flex: f, child: const SizedBox());
    Widget satir(List<Widget> c) => Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(children: [for (var i = 0; i < c.length; i++) ...[if (i > 0) const SizedBox(width: 4), c[i]]]),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      satir(harfler(SATIRLAR[0])),
      satir([bosluk(5), ...harfler(SATIRLAR[1]), bosluk(5)]),
      satir([bosluk(15), ...harfler(SATIRLAR[2]), _Tus(etiket: '⌫', erisim: 'Sil', tur: 'fn', esnek: 15, onBas: _sil, onBirak: _silBirak)]),
      Row(children: [
        bosluk(25), const SizedBox(width: 4),
        _Tus(etiket: 'boşluk', tur: 'sp', esnek: 50, onBas: () => widget.onHarf(' ')),
        const SizedBox(width: 4),
        _Tus(etiket: widget.kontrolMetni, tur: 'go', esnek: 35, onBas: widget.onKontrol),
      ]),
    ]);
  }
}
