// Kart çevirme geometrisi (lib/kartlar/cevirme_geometri.dart; tests/cevirme.test.js'in karşılığı) three.js'in hesabıyla
// birebir mi: test/veri/cevirme_threejs.json aynı sahnenin three.js'le hesaplanmış köşe noktalarıdır
// (üretmek için: node flutter/test/veri/cevirme_uret.js).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/kartlar/cevirme_geometri.dart';

const anlar = [0.0, 0.05, 0.2, 0.33, 0.5, 0.61, 0.75, 0.9, 0.97, 1.0];

void main() {
  test('köşe noktaları three.js ile aynı yerde (her boyut, iki menteşe, bütün anlar)', () {
    final sahneler = jsonDecode(File('test/veri/cevirme_threejs.json').readAsStringSync()) as List;
    expect(sahneler.length, 60);
    var enCok = 0.0;
    for (final u in sahneler.cast<Map<String, dynamic>>()) {
      final rx = (u['rx'] as num).toDouble(), p = (u['p'] as num).toDouble();
      final k = cevirmeKaresi(CevirmeAyari(W: (u['W'] as num).toDouble(), H: (u['H'] as num).toDouble(), M: 0, ny: 1,
          s: rx >= 0.5 ? -1 : 1, ox: (u['ox'] as num).toDouble(), oy: (u['oy'] as num).toDouble()), p);
      final beklenen = (u['noktalar'] as List).cast<num>();
      expect(k.noktalar.length, beklenen.length);
      for (var v = 0; v < beklenen.length; v++) { enCok = math.max(enCok, (k.noktalar[v] - beklenen[v]).abs()); }
      expect(k.arka, u['arka'], reason: 'arka yüze geçiş anı (p=$p)');
    }
    // Noktalar 32 bitlik sayıyla tutulur (Float32List, three.js de öyle); fark pikselin yüzde birinden az.
    expect(enCok, lessThan(1e-2), reason: 'en büyük fark $enCok px');
  });

  test('ince bölme (NY satır) ve saydam pay eğrinin üstünde kalır', () {
    for (final p in anlar) {
      final kaba = cevirmeKaresi(const CevirmeAyari(W: 366, H: 600, M: 0, ny: 1, s: -1, ox: 0, oy: 0), p);
      final ince = cevirmeKaresi(const CevirmeAyari(W: 366, H: 600, M: 0, ny: 24, s: -1, ox: 0, oy: 0), p);
      for (var i = 0; i <= 64; i++) {
        expect((kaba.noktalar[i * 2] - ince.noktalar[i * 2]).abs(), lessThan(1e-3));
        expect((kaba.noktalar[(65 + i) * 2 + 1] - ince.noktalar[(24 * 65 + i) * 2 + 1]).abs(), lessThan(1e-3));
      }
    }
  });

  test('başta ve sonda kart yerinde, düz', () {
    for (final s in [-1, 1]) {
      for (final p in [0.0, 1.0]) {
        final k = cevirmeKaresi(CevirmeAyari(W: 300, H: 500, M: 0, ny: 1, s: s, ox: 10, oy: 20), p);
        final xs = [for (var i = 0; i < k.noktalar.length; i += 2) k.noktalar[i]];
        expect((xs.reduce(math.min) - 10).abs() < 1e-3 && (xs.reduce(math.max) - 310).abs() < 1e-3, true, reason: 's=$s p=$p');
      }
    }
  });

  test('üçgen sırası her sütunu bir kez çizer', () {
    final k = cevirmeKaresi(const CevirmeAyari(W: 300, H: 500, M: 4, ny: 24, s: 1, ox: 0, oy: 0), 0.45);
    expect(k.sira.length, 64 * 24 * 6);
    expect(k.sira.toSet().length, 65 * 25);
  });

  test('arka yüz dokusu aynalı', () {
    final on = dokuNoktalari(100, 50, false, 2), arka = dokuNoktalari(100, 50, true, 2);
    expect([on[0], on[1]], [0, 0]);
    expect([arka[0], arka[1]], [100, 0]);
    expect([arka[128], arka[129]], [0, 0]);
  });
}
