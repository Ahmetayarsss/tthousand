// Liste kartı: kelime, tür · seviye, okunuş, Türkçe anlam, İngilizce açıklama, örnekler.
// Dokununca kelime okunur; okunurken kartın çevresinde turuncu halka ve gölge.
// sozluk: Sözlük'teki biçim (biraz büyük yazı, sol şerit bölüm renginde değil gri).
import 'package:flutter/widgets.dart';

import '../cekirdek/kelime.dart';
import '../tema.dart';

const _TUR = {'yardımcı fiil': 'yard. fiil'};

final _kalinIfade = RegExp(r'<b>(.*?)</b>');

/// Örnek cümlede kelime <b>…</b> içinde: kalın yazılır, başka etiket yok.
List<InlineSpan> ornekParcalari(String metin) {
  final l = <InlineSpan>[];
  var i = 0;
  for (final m in _kalinIfade.allMatches(metin)) {
    if (m.start > i) l.add(TextSpan(text: metin.substring(i, m.start)));
    l.add(TextSpan(text: m.group(1), style: const TextStyle(fontWeight: FontWeight.w700)));
    i = m.end;
  }
  if (i < metin.length) l.add(TextSpan(text: metin.substring(i)));
  return l;
}

/// Kesik yatay çizgi (örnek cümlenin üstünde).
class KesikCizgi extends StatelessWidget {
  final Color renk;
  const KesikCizgi(this.renk, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(height: 1, width: double.infinity, child: CustomPaint(painter: _Kesik(renk)));
}

class _Kesik extends CustomPainter {
  final Color renk;
  _Kesik(this.renk);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = renk..strokeWidth = 1;
    for (double x = 0; x < s.width; x += 6) { c.drawLine(Offset(x, .5), Offset((x + 3).clamp(0, s.width), .5), p); }
  }
  @override
  bool shouldRepaint(_Kesik o) => o.renk != renk;
}

class KelimeKarti extends StatefulWidget {
  final Kelime d;
  final String seviye;
  final bool okunuyor, sozluk;
  final VoidCallback? onBas;
  const KelimeKarti({super.key, required this.d, required this.seviye, this.okunuyor = false, this.onBas, this.sozluk = false});
  @override
  State<KelimeKarti> createState() => _KelimeKartiState();
}

class _KelimeKartiState extends State<KelimeKarti> {
  bool _basili = false;

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), d = widget.d, sz = widget.sozluk, ok = widget.okunuyor;
    final serit = sz ? t.diger : t.bolumRengi(d.sec);
    final kenar = ok ? t.speak : t.line;
    final ic = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Text(d.w, style: TextStyle(fontSize: sz ? 21 : 19, fontWeight: FontWeight.w800, letterSpacing: -0.19, color: t.ink))),
          const SizedBox(width: 11),
          Text('${_TUR[d.pos] ?? d.pos}${d.pos.isNotEmpty ? ' · ' : ''}${widget.seviye}', style: TextStyle(fontSize: 11, color: t.muted)),
        ]),
        if (d.ok.isNotEmpty)
          Padding(padding: EdgeInsets.only(top: sz ? 7 : 6),
              child: Text('Okunuş: ${d.ok}', style: TextStyle(fontSize: sz ? 14 : 13.5, fontWeight: FontWeight.w700, color: t.ok))),
        Padding(padding: EdgeInsets.only(top: sz ? 4 : 3), child: Text(d.tr, style: TextStyle(fontSize: sz ? 15 : 14, color: t.tr))),
        if (d.en.isNotEmpty)
          Padding(padding: EdgeInsets.only(top: sz ? 4 : 3), child: Text(d.en, style: TextStyle(fontSize: sz ? 13.5 : 13, color: t.en))),
        for (final x in d.ex)
          Padding(
            padding: EdgeInsets.only(top: sz ? 6 : 5),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              KesikCizgi(t.line),
              Padding(
                padding: EdgeInsets.only(top: sz ? 6 : 5),
                child: Text.rich(TextSpan(children: ornekParcalari(x)),
                    style: TextStyle(fontSize: sz ? 13.5 : 13, fontStyle: FontStyle.italic, color: t.ex)),
              ),
            ]),
          ),
      ],
    );
    // Sol kalın şerit + ince kenarlık: iç içe iki kutu (Flutter'da yuvarlak köşede farklı kalınlıklı kenar çizilmez).
    final kart = Container(
      margin: const EdgeInsets.symmetric(vertical: 4.5),
      decoration: BoxDecoration(
        color: kenar,
        borderRadius: BorderRadius.circular(14),
        boxShadow: ok ? [BoxShadow(color: t.speak, spreadRadius: 2), const BoxShadow(color: Color.fromRGBO(229, 137, 43, .18), blurRadius: 18, offset: Offset(0, 6))] : null,
      ),
      padding: const EdgeInsets.all(1),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Container(
          decoration: BoxDecoration(color: t.card, border: Border(left: BorderSide(color: serit, width: 4))),
          padding: sz ? const EdgeInsets.symmetric(vertical: 12, horizontal: 14) : const EdgeInsets.symmetric(vertical: 11, horizontal: 13),
          child: ic,
        ),
      ),
    );
    return Semantics(
      button: true,
      label: '${d.w}, ${d.tr}. Dinlemek için dokun',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onBas,
        onTapDown: sz ? (_) => setState(() => _basili = true) : null,
        onTapUp: sz ? (_) => setState(() => _basili = false) : null,
        onTapCancel: sz ? () => setState(() => _basili = false) : null,
        child: AnimatedScale(scale: _basili ? 0.99 : 1, duration: const Duration(milliseconds: 80), child: kart),
      ),
    );
  }
}
