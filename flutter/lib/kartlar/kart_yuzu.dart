/*
 * Kartın bir yüzü: beyaz yüz, iç içe kalın çerçeve, üstte seviye ve (sınavda) Yeni/Tekrar etiketi; yazılı kartta
 * altın zemin. Düzen her kartta ve her yönde aynı: ana yazı hep aynı yükseklikte (üstten %22), altında okunuş, ayraç,
 * Türkçe anlam, örnekler.
 *   ön yüz: soru (tr2en → Türkçe anlam, en2tr → İngilizce kelime); ek anlamlarında ("-ecek") altında ipucu
 *   arka yüz: yön ne olursa olsun İngilizce kelime, okunuş, ayraç, Türkçe anlam, örnekler
 * golge=false: çevirme için yakalanan kopya (gölgesiz).
 */
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../cekirdek/kelime.dart';
import '../tema.dart';

/// CSS'teki linear-gradient(150deg, …) kutunun gerçek boyutuyla: çizgi merkezden geçer, boyu W·|sin a| + H·|cos a|.
(Alignment, Alignment) aci150(double W, double H) {
  const a = 150 * math.pi / 180;
  final dx = math.sin(a), dy = -math.cos(a);
  final L = W * dx.abs() + H * dy.abs();
  Alignment hiz(double fx, double fy) => Alignment(fx * 2 - 1, fy * 2 - 1);
  return (
    hiz(0.5 - dx * L / 2 / W, 0.5 - dy * L / 2 / H),
    hiz(0.5 + dx * L / 2 / W, 0.5 + dy * L / 2 / H),
  );
}

final _etiketSil = RegExp(r'</?b>');

class KartYuzu extends StatelessWidget {
  final Kelime d;
  final String yuz;     // "on" | "arka"
  final String yon;     // "tr2en" | "en2tr"
  final String seviye;
  final String? etiket; // "Yeni" | "Tekrar"
  final bool yazili, golge;
  const KartYuzu({super.key, required this.d, required this.yuz, required this.yon, required this.seviye, this.etiket,
      this.yazili = false, this.golge = true});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    final soruTr = yuz == 'on' && yon == 'tr2en';
    final ana = yuz == 'on' ? (soruTr ? (d.tr.isEmpty ? '—' : d.tr) : d.w) : d.w;
    Widget rozet(String m, Color c) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)),
          child: Text(m, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFFFFFFF))),
        );
    final kucuk = ana.length > 16;
    final icerik = LayoutBuilder(builder: (context, k) {
      return Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned.fill(
          child: OverflowBox(
           alignment: Alignment.topCenter, minHeight: 0, maxHeight: double.infinity,
           child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(height: k.maxHeight * 0.22),
            Text(ana, textAlign: TextAlign.center,
                style: TextStyle(fontSize: kucuk ? 27 : 34, height: kucuk ? 30 / 27 : 38 / 34, fontWeight: FontWeight.w800,
                    letterSpacing: -0.34, color: soruTr ? t.tr : t.ink)),
            if (soruTr && d.ipucu != null && d.ipucu!.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 10),
                  child: Text(d.ipucu!, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontStyle: FontStyle.italic, color: t.ex))),
            if (yuz == 'on') ...[
              if (yazili)
                Padding(padding: const EdgeInsets.only(top: 16),
                    child: Text('✎ Cevabı aşağıya yaz', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 0.25, color: t.yaziIpucu))),
            ] else ...[
              if (d.ok.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 8),
                    child: Text('Okunuş: ${d.ok}', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.ok))),
              Container(width: 44, height: 3, margin: const EdgeInsets.only(top: 16, bottom: 14),
                  decoration: BoxDecoration(color: t.ayrac, borderRadius: BorderRadius.circular(2))),
              Text(d.tr.isEmpty ? '—' : d.tr, textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, height: 27.5 / 22, fontWeight: FontWeight.w800, color: t.tr)),
              for (final x in d.ex)
                Padding(padding: const EdgeInsets.only(top: 12),
                    child: Text(x.replaceAll(_etiketSil, ''), textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, fontStyle: FontStyle.italic, color: t.ex))),
            ],
          ]),
          ),
        ),
        if (etiket != null) Positioned(top: 2, left: 2, child: rozet(etiket!, etiket == 'Yeni' ? const Color(0xFF2E9E5B) : const Color(0xFFE5892B))),
        Positioned(top: 2, right: 2, child: rozet(seviye, t.accent)),
      ]);
    });
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        border: Border.all(color: t.yuzCizgi),
        borderRadius: BorderRadius.circular(20),
        boxShadow: golge
            ? const [
                BoxShadow(color: Color.fromRGBO(20, 30, 50, .14), blurRadius: 22, offset: Offset(0, 8)),
                BoxShadow(color: Color.fromRGBO(20, 30, 50, .09), blurRadius: 2, offset: Offset(0, 1)),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: LayoutBuilder(builder: (context, k) {
          final yon = aci150(k.maxWidth, k.maxHeight);
          return Stack(children: [
            if (yazili)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: t.altin, stops: const [0, 0.42, 0.68, 1], begin: yon.$1, end: yon.$2),
                  ),
                ),
              ),
            Positioned(
              top: 14, left: 14, right: 14, bottom: 14,
              child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: t.ink, width: 5), borderRadius: BorderRadius.circular(16))),
            ),
            Positioned(top: 26, left: 26, right: 26, bottom: 26, child: icerik),
          ]);
        }),
      ),
    );
  }
}
