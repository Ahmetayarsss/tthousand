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
    expect(kisayolEylemi(LogicalKeyboardKey.space), 'ac');
    expect(kisayolEylemi(LogicalKeyboardKey.digit1), 'bilemedim');
    expect(kisayolEylemi(LogicalKeyboardKey.digit2), 'bildim');
    expect(kisayolEylemi(LogicalKeyboardKey.keyR), 'oku');
    expect(kisayolEylemi(LogicalKeyboardKey.keyQ), isNull);
    expect(tusAdi(LogicalKeyboardKey.space), 'Boşluk');
    expect(tusAdi(LogicalKeyboardKey.keyR), 'R');
  });

  test('atama kalıcı, eski tuş boşa çıkar', () {
    kisayolAta('bildim', LogicalKeyboardKey.keyD);
    expect(kisayolEylemi(LogicalKeyboardKey.keyD), 'bildim');
    expect(kisayolEylemi(LogicalKeyboardKey.digit2), isNull);
    expect(DEPO.getItem(KISAYOL_ANAHTARI), isNotNull);
  });

  test('başka eylemin tuşu atanınca takas', () {
    kisayolAta('ac', LogicalKeyboardKey.digit2);
    expect(kisayolEylemi(LogicalKeyboardKey.digit2), 'ac');
    expect(kisayolEylemi(LogicalKeyboardKey.space), 'bildim');
    expect(kisayollar().values.toSet().length, KISAYOL_EYLEMLERI.length);
  });

  test('sıfırlama ve bozuk kayıt', () {
    kisayolAta('oku', LogicalKeyboardKey.keyL);
    kisayollariSifirla();
    expect(kisayolEylemi(LogicalKeyboardKey.keyR), 'oku');
    DEPO.setItem(KISAYOL_ANAHTARI, 'bozuk{');
    expect(kisayolEylemi(LogicalKeyboardKey.space), 'ac');
  });

  test('atanamayan tuşlar', () {
    for (final k in [LogicalKeyboardKey.escape, LogicalKeyboardKey.f11, LogicalKeyboardKey.enter, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.shiftLeft]) {
      expect(atanamazNedeni(k), isNotNull, reason: k.debugName);
    }
    expect(atanamazNedeni(LogicalKeyboardKey.keyK), isNull);
  });
}
