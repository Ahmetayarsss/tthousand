/*
 * Testlerin ortak yardımcıları: kelime verisi (assets/veri/kelimeler.json) ve sahte depolar.
 * `flutter test` paket kökünde (flutter/) çalışır.
 */
import 'dart:convert';
import 'dart:io';

import 'package:thousand/cekirdek/depo.dart';
import 'package:thousand/cekirdek/kelime.dart';

List<Grup> gruplariOku() {
  final ham = File('assets/veri/kelimeler.json').readAsStringSync();
  return (jsonDecode(ham) as List).map((e) => Grup.json(e as Map<String, dynamic>)).toList();
}

/// Bellekte depo; sinir verilirse toplam boyut aşılınca yazma hata fırlatır (hafıza dolu benzetimi).
class KotaliDepo extends BellekDepo {
  int? sinir;
  @override
  void setItem(String k, String v) {
    final s = sinir;
    if (s != null) {
      final top = m.entries.fold<int>(0, (t, e) => t + (e.key == k ? 0 : e.value.length)) + v.length;
      if (top > s) throw Exception('QuotaExceededError: dolu');
    }
    super.setItem(k, v);
  }
}
