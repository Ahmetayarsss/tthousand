// Sözlük araması (lib/sozluk/arama.dart; tests/sozluk.test.js'in karşılığı): sıra ve sınır.
import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/sozluk/arama.dart';

import 'yardimci.dart';

void main() {
  final L = kelimeListesi(gruplariOku());
  List<String> ws(String q) => ara(L, q).map((x) => x.d.w).toList();

  test('3000 kelimenin hepsi listede, seviyesiyle', () {
    expect(L.length, 3000);
    expect(L.every((x) => ['A1', 'A2', 'B1', 'B2'].contains(x.seviye)), true);
  });

  test('boş arama sonuç vermez', () {
    expect(ara(L, ''), isEmpty);
    expect(ara(L, '   '), isEmpty);
  });

  test('tam eşleşme önce, sonra baştan eşleşen, sonra alfabetik', () {
    final r = ws('art');
    expect(r[0], 'art');
    final bas = r.indexWhere((w) => !w.toLowerCase().startsWith('art'));
    expect(bas, greaterThan(1), reason: r.join(','));
    expect(r.sublist(bas).every((w) => !w.toLowerCase().startsWith('art')), true);
    final ilk = r.sublist(1, bas);
    expect(ilk, List.of(ilk)..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));
  });

  // Büyük "İ" küçük "i" sayılır; Türkçe küçültme İngilizce aramayı bozardı ("It" → "ıt"), o yüzden yalnız "İ" çevrilir.
  test('Türkçe anlamda da arar, baştaki büyük harf fark etmez; İ de i', () {
    expect(ws('Daire'), contains('apartment'));
    expect(ws('DAİRE'), contains('apartment'));
    expect(ws('İyi'), contains('good'));
    expect(ara(L, 'It'), isNotEmpty);
  });

  test('en çok 60 sonuç', () => expect(ara(L, 'e').length, 60));
}
