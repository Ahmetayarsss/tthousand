/*
 * Sözlük araması: 3000 kelimenin hepsinde, İngilizce kelimede ya da Türkçe anlamda geçen; tam eşleşme önce, sonra
 * baştan eşleşen, sonra alfabetik; en çok 60. Büyük "İ" küçük "i" sayılır. test/sozluk_test.dart denetler.
 */
import '../cekirdek/kelime.dart';

String kucult(String x) => x.replaceAll('İ', 'i').toLowerCase();

class SozlukOge {
  final Kelime d;
  final String seviye, s;
  const SozlukOge(this.d, this.seviye, this.s);
}

List<SozlukOge> kelimeListesi(List<Grup> gruplar) => [
      for (final g in gruplar)
        for (final d in g.items) SozlukOge(d, g.level, kucult('${d.w} ${d.tr}')),
    ];

List<SozlukOge> ara(List<SozlukOge> liste, String? metin, [int enCok = 60]) {
  final q = kucult((metin ?? '').trim());
  if (q.isEmpty) return [];
  int sira(SozlukOge x) { final w = x.d.w.toLowerCase(); return w == q ? 0 : w.startsWith(q) ? 1 : 2; }
  final r = liste.where((x) => x.s.contains(q)).toList()
    ..sort((a, b) {
      final f = sira(a) - sira(b);
      return f != 0 ? f : a.d.w.toLowerCase().compareTo(b.d.w.toLowerCase());
    });
  return r.take(enCok).toList();
}
