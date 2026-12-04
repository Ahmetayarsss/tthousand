// "Listeyi oku"nun okuma listesi (lib/okuma/liste.dart; tests/okuma.test.js'in karşılığı).
import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/cekirdek/cekirdek.dart';
import 'package:thousand/okuma/liste.dart';

import 'yardimci.dart';

void main() {
  final gruplar = gruplariOku();

  test("Türkçe okuma metni: parantez atılır, ';' virgül olur, ek tiresi okunmaz", () {
    const ornek = [
      ['saat (tam)', 'saat'], ['tür; yazmak (klavye)', 'tür, yazmak'], ['kurs; rota; yemek servisi', 'kurs, rota, yemek servisi'],
      ['boya; boyamak, resim yapmak', 'boya, boyamak, resim yapmak'], ['ne zaman; -dığında', 'ne zaman, dığında'], ['-de, -da', 'de, da'],
      ['irade; -ecek', 'irade, ecek'], ['olmak, -leşmek', 'olmak, leşmek'], ['(bir şeyden) -den; -e doğru', 'den, e doğru'],
    ];
    for (final o in ornek) { expect(trSay(o[0]), o[1], reason: o[0]); }
    final kotu = RegExp(r'[();]|(^|[\s,])-|^[\s,]|[\s,]$|\s{2}');
    var k = 0;
    for (final g in gruplar) {
      for (final d in g.items) {
        final s = trSay(d.tr);
        k++;
        expect(kotu.hasMatch(s), false, reason: '${d.w}: $s');
      }
    }
    expect(k, 3000);
  });

  test('okuma listesi: sırayla kelime, kaynak, anlam, okunacak metin, seviye; bilinmeyen anahtar atlanır', () {
    final g = gruplar[0], a = g.items[0], b = g.items.firstWhere((d) => d.w != a.w);
    final bul = {'a': KayitYeri(a, g), 'b': KayitYeri(b, g)};
    final r = okumaListesi(['a', 'yok|yok', 'b'], (k) => bul[k], (w) => w == a.w ? 'ses_$w' : '');
    expect(r.words, [a.w, b.w]);
    expect(r.slugs, ['ses_${a.w}', '']);
    expect(r.trs, [a.tr, b.tr]);
    expect(r.says[0], trSay(a.tr));
    expect(r.levels, ['A1', 'A1']);
  });
}
