// Kartlar ekranının klavye kısayolları (lib/kartlar/kisayollar.dart): varsayılanlar, atama, takas, sıfırlama.
// Çalıştır: flutter test test/kisayol_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/cekirdek/cekirdek.dart';
import 'package:thousand/cekirdek/depo.dart';
import 'package:thousand/kartlar/kisayollar.dart';

import 'yardimci.dart';

void main() {
  final gruplar = gruplariOku();
  setUp(() => cekirdekBagla(BellekDepo(), gruplar));

  test('varsayılanlar', () {
    expect(kisayolEylemleri(LogicalKeyboardKey.space), {'ac'});
    expect(kisayolEylemleri(LogicalKeyboardKey.digit1), {'bilemedim'});
    expect(kisayolEylemleri(LogicalKeyboardKey.digit2), {'bildim'});
    expect(kisayolEylemleri(LogicalKeyboardKey.keyR), {'oku'});
    expect(kisayolEylemleri(LogicalKeyboardKey.keyQ), isEmpty);
    expect(tusAdi(LogicalKeyboardKey.space), 'Boşluk');
    expect(tusAdi(LogicalKeyboardKey.keyR), 'R');
  });

  test('atama kalıcı, eski tuş boşa çıkar', () {
    kisayolAta('bildim', LogicalKeyboardKey.keyD);
    expect(kisayolEylemleri(LogicalKeyboardKey.keyD), {'bildim'});
    expect(kisayolEylemleri(LogicalKeyboardKey.digit2), isEmpty);
    expect(DEPO.getItem(KISAYOL_ANAHTARI), isNotNull);
  });

  test('kartı çevir cevap tuşuyla paylaşır, diğerleri takas', () {
    kisayolAta('ac', LogicalKeyboardKey.digit2);
    expect(kisayolEylemleri(LogicalKeyboardKey.digit2), {'ac', 'bildim'});
    expect(kisayolEylemleri(LogicalKeyboardKey.space), isEmpty);
    kisayolAta('bilemedim', LogicalKeyboardKey.digit2);   // Bildim ile paylaşamaz: Bildim 1'e geçer, çevir kalır
    expect(kisayolEylemleri(LogicalKeyboardKey.digit2), {'ac', 'bilemedim'});
    expect(kisayolEylemleri(LogicalKeyboardKey.digit1), {'bildim'});
    kisayolAta('oku', LogicalKeyboardKey.digit2);   // dinle hiçbiriyle paylaşamaz
    expect(kisayolEylemleri(LogicalKeyboardKey.digit2), {'oku'});
    expect(kisayolEylemleri(LogicalKeyboardKey.keyR), {'ac', 'bilemedim'});
  });

  test('sıfırlama ve bozuk kayıt', () {
    kisayolAta('oku', LogicalKeyboardKey.keyL);
    kisayollariSifirla();
    expect(kisayolEylemleri(LogicalKeyboardKey.keyR), {'oku'});
    DEPO.setItem(KISAYOL_ANAHTARI, 'bozuk{');
    expect(kisayolEylemleri(LogicalKeyboardKey.space), {'ac'});
  });

  test('atanamayan tuşlar', () {
    for (final k in [LogicalKeyboardKey.escape, LogicalKeyboardKey.f11, LogicalKeyboardKey.enter, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.shiftLeft]) {
      expect(atanamazNedeni(k), isNotNull, reason: k.debugName);
    }
    expect(atanamazNedeni(LogicalKeyboardKey.keyK), isNull);
  });
}
