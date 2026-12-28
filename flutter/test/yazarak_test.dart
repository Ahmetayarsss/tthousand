// Bilgisayarda "yazarak onayla" (lib/ekranlar/kartlar.dart): bütün kartlar yalnız klavyeyle — harfler, Enter kontrol,
// Enter sıradaki, Tab Test/Sınav, çıkış onayında Enter çıkar. Yalnız masaüstünde anlamlı (Windows / Linux).
// Çalıştır: flutter test test/yazarak_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thousand/bilesenler/pencere.dart';
import 'package:thousand/cekirdek/cekirdek.dart';
import 'package:thousand/cekirdek/depo.dart';
import 'package:thousand/ekranlar/kartlar.dart';
import 'package:thousand/hesap/hesap.dart';
import 'package:thousand/hesap/uygulama_hesabi.dart';
import 'package:thousand/kartlar/kart_yuzu.dart';
import 'package:thousand/kartlar/kisayollar.dart';
import 'package:thousand/kartlar/klavye.dart';

import 'yardimci.dart';

void main() {
  final gruplar = gruplariOku();
  final baglam = TestWidgetsFlutterBinding.ensureInitialized();
  // Ses eklentilerinin testte karşılığı yok: çağrılar boş cevap alır.
  setUp(() {
    for (final ad in ['flutter_tts', 'xyz.luan/audioplayers', 'xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events', 'xyz.luan/audioplayers/events/kelime']) {
      baglam.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(ad), (_) async => 1);
    }
  });

  Future<void> bekle(WidgetTester t, [int ms = 1500]) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> yaz(WidgetTester t, String s) async {
    for (final c in s.toLowerCase().split('')) {
      if (!RegExp('[a-z ]').hasMatch(c)) continue;
      final k = c == ' ' ? LogicalKeyboardKey.space : LogicalKeyboardKey(c.codeUnitAt(0));
      await t.sendKeyEvent(k, character: c);
    }
    await t.pump();
  }

  Future<void> ac(WidgetTester t, BellekDepo depo) async {
    cekirdekBagla(depo, gruplar);
    HESAP = HesapIsleri(depo: DEPO, fetch: (u, b, g) async => HttpCevap(200, 'null'), SRS: SRS, L: OXLOG, zamanla: (f, ms) => 0, iptal: (_) {});
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Material(child: Stack(children: [Positioned.fill(child: KartlarEkrani()), Positioned.fill(child: PencereAlani())]))));
    await bekle(t, 400);
  }

  KartYuzu ust(WidgetTester t) => t.widgetList<KartYuzu>(find.byType(KartYuzu)).last;

  testWidgets('sınav baştan sona klavyeyle: doğru, yanlış, çıkış', (t) async {
    await ac(t, BellekDepo({'ox3000_settings_v1': '{"listN":5}'}));
    expect(yazarakMi(), true, reason: 'bilgisayarda varsayılan açık');
    await t.sendKeyEvent(LogicalKeyboardKey.tab);   // Test → Sınav
    await bekle(t, 400);
    expect(find.text('Bitir'), findsOneWidget);
    expect(find.byType(Klavye), findsNothing, reason: 'ekran klavyesi yok');
    expect(find.byType(Kutu), findsOneWidget);

    final ilk = ust(t);
    expect([ilk.yon, ilk.yuz], ['tr2en', 'on']);
    await yaz(t, ilk.d.w);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await bekle(t);
    expect(find.textContaining('Doğru ✓'), findsOneWidget);
    int cevap() => ((SRS.daily()['${SRS.today()}'] as Map?)?['k'] ?? (SRS.daily()['${SRS.today()}'] as Map?)?['n'] ?? 0) as int;
    expect(cevap(), 0, reason: 'geçmeden kaydedilmez');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await bekle(t);
    expect(cevap(), 1);

    await yaz(t, 'zzzz');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await bekle(t);
    expect(find.textContaining('Yanlış ✗'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await bekle(t);
    expect(cevap(), 2);
    expect(find.byType(Kutu), findsOneWidget, reason: 'sıradaki kart da yazılı');

    await t.sendKeyEvent(LogicalKeyboardKey.tab);   // sınav sürerken: onay
    await bekle(t, 400);
    expect(find.text('Emin misin?'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await bekle(t, 600);
    expect(find.text('Emin misin?'), findsNothing);
    expect(find.text('Bitir'), findsNothing, reason: 'Teste geçti');
    await t.pumpWidget(const SizedBox());
    await bekle(t, 5000);
  }, skip: !kisayolVarMi);

  testWidgets('Testte de yazılır, ilerlemeyi değiştirmez; ayar kapalıyken eski düğmeler', (t) async {
    await ac(t, BellekDepo({'ox3000_settings_v1': '{"listN":5}'}));
    expect(find.byType(Kutu), findsOneWidget);
    await yaz(t, ust(t).d.w);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await bekle(t);
    expect(find.textContaining('Doğru ✓'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await bekle(t);
    expect(SRS.records(), isEmpty);
    expect(find.byType(Kutu), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await bekle(t, 5000);

    await ac(t, BellekDepo({'ox3000_settings_v1': '{"listN":5}', YAZARAK_ANAHTARI: '0'}));
    expect(find.byType(Kutu), findsNothing);
    expect(find.text('Aç'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await bekle(t, 5000);
  }, skip: !kisayolVarMi);
}
