// Arkadaş sayfası hesapla ve dolu panoyla telefon ve masaüstü boyutunda yerleşim hatası vermeden çiziliyor mu
// ("Arkadaş ekle" satırı kaydırılan sayfada sonsuz yükseklik alıyordu). Çalıştır: flutter test test/arkadas_test.dart
import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thousand/cekirdek/cekirdek.dart';
import 'package:thousand/cekirdek/depo.dart';
import 'package:thousand/ekranlar/arkadas.dart';
import 'package:thousand/hesap/hesap.dart';
import 'package:thousand/hesap/uygulama_hesabi.dart';

import 'yardimci.dart';

void main() {
  final simdi = DateTime.now().toUtc();
  final gun = '${simdi.year}-${simdi.month.toString().padLeft(2, '0')}-${simdi.day.toString().padLeft(2, '0')}';
  final pano = {
    'me': {'nick': 'Ahmet', 'code': 'AB12CD34'},
    'incoming': [{'id': 'i1', 'nick': 'Zeynep', 'code': 'ZZ11YY22', 'at': simdi.toIso8601String()}],
    'friends': [
      {'id': 'f1', 'nick': 'Mehmet', 'last_seen': simdi.toIso8601String(), 'stats': {'gun': gun, 'cevap': 120, 'dogru': 100, 'yeni': 12, 'dongu': 850, 'olgun': 300, 'seri': 14}},
      {'id': 'f2', 'nick': 'ÇokUzunBirTakmaAd', 'last_seen': simdi.toIso8601String(), 'durtuldu': true, 'stats': {'dongu': 20, 'olgun': 1}},
    ],
    'outgoing': [{'id': 'o1', 'nick': 'Ali', 'code': 'QQ33WW44', 'at': simdi.toIso8601String()}],
    'durtmeler': [{'id': 'd1', 'from': 'f1', 'at': simdi.toIso8601String()}],
  };
  for (final (ad, en, boy) in [('telefon', 393.0, 873.0), ('masaustu', 1440.0, 900.0)]) {
    testWidgets('arkadaş sayfası $ad', (t) async {
      cekirdekBagla(BellekDepo({
        AKEY: jsonEncode({'nick': 'Ahmet', 'code': 'AB12CD34', 'at': 1}),
        PKEY: jsonEncode(pano),
      }), gruplariOku());
      HESAP = HesapIsleri(depo: DEPO, fetch: (u, b, g) async => HttpCevap(200, jsonEncode(pano)), SRS: SRS, L: OXLOG);
      t.view.physicalSize = Size(en * 2, boy * 2);
      t.view.devicePixelRatio = 2;
      t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await t.pumpWidget(const MaterialApp(home: Material(child: ArkadasEkrani())));
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      for (final m in ['Mehmet', 'ÇokUzunBirTakmaAd', 'Zeynep', 'Ali', 'İstek gönder']) {
        expect(find.textContaining(m), findsWidgets, reason: m);
      }
      t.view.reset();
    });
  }
}
