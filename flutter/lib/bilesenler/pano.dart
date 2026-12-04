// Beyaz kart: başlık (büyük harf), başlığın yanında isteğe bağlı ek (ör. sayı rozeti), isteğe bağlı açıklama.
// baslikRengi: başlığın rengi (ör. geliştirici modu mor); sik: başlık altı 4 px; kesik: kesik çizgili kenar (geliştirici).
import 'package:flutter/widgets.dart';

import '../tema.dart';

String buyukHarf(String s) => s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
String kucukHarf(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

class Pano extends StatelessWidget {
  final String? baslik, aciklama;
  final Widget? ek;
  final List<Widget> children;
  final Color? baslikRengi, kenarRengi;
  final bool sik;
  const Pano({super.key, this.baslik, this.aciklama, this.ek, required this.children, this.baslikRengi, this.kenarRengi, this.sik = false});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kenarRengi ?? t.kartLine, width: kenarRengi != null ? 1.5 : 1),
        boxShadow: [BoxShadow(color: t.golge, blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (baslik != null)
            Padding(
              padding: EdgeInsets.only(bottom: aciklama != null || sik ? 4 : 12),
              child: Row(children: [
                Semantics(header: true, child: Text(buyukHarf(baslik!), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: baslikRengi ?? t.muted))),
                if (ek != null) ...[const SizedBox(width: 8), ek!],
              ]),
            ),
          if (aciklama != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(aciklama!, style: TextStyle(fontSize: 12, color: t.muted))),
          ...children,
        ],
      ),
    );
  }
}
