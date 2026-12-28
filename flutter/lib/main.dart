/*
 * Thousand (Flutter): Android ve Windows.
 * Ekranlar: Liste · Kartlar · İlerleme · Sözlük · Arkadaş · Ayarlar · İstatistikler (analiz), görünür çubuk yok.
 * Geri tuşu (bilgisayarda Esc) önce açık pencereyi kapatır, sonra ekranın kendi işini yapar, sonra bir önceki sayfaya
 * döner (gezinme.dart). Sayfalar arası kaydırma ekranlarda (bilesenler/kaydir.dart); bilgisayarda ok tuşları da.
 * Kökte bir kez: ortadaki pencere (karşılama, onaylar), alttaki kısa bildirimler, kayıt hatası uyarısı.
 * Arka plana geçerken depo ve kayıtlar hemen yazılır, hesap işleri (özet, eşitleme, hatırlatmalar) yapılır.
 * Windows'ta "--arka" ile pencere açmadan çalışır (windows/runner/main.cpp): hesabı eşitler (telefondaki çalışma
 * gelsin), yüzde yüz köprüsünü yazar (kopru/kopru.dart) ve kapanır; Görev Zamanlayıcı çağırır. "--arka --sifirla"
 * ilerlemeyi sıfırlar, "--arka --gun-sil=YYYY-AA-GG" kart cevabı olmayan bir günün süresini her cihazdan siler.
 * Geliştirirken/denerken açılan uygulama deneme modundadır (cekirdek/deneme.dart): ayrı depo, süre ve köprü yok.
 */
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'bilesenler/duyuru.dart';
import 'bilesenler/pencere.dart';
import 'cekirdek/cekirdek.dart';
import 'cekirdek/deneme.dart';
import 'cekirdek/sqlite_depo.dart';
import 'cekirdek/srs.dart' show gunMs;
import 'ekranlar/analiz.dart';
import 'ekranlar/arkadas.dart';
import 'ekranlar/ayarlar.dart';
import 'ekranlar/ilerleme.dart';
import 'ekranlar/kartlar.dart';
import 'ekranlar/liste.dart';
import 'ekranlar/sozluk.dart';
import 'gezinme.dart';
import 'hesap/uygulama_hesabi.dart';
import 'kopru/kopru.dart';
import 'kopru/sure.dart';
import 'okuma/okuma.dart';
import 'ses.dart';
import 'tema.dart';

final ValueNotifier<bool> _kayitHatasi = ValueNotifier(false);

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  denemeBelirle(args);
  if (args.contains('--arka')) { await _arkaPlan(args); return; }
  Object? hata;
  try {
    await cekirdekKur();
    SRS.kayitUyarisi = () => _kayitHatasi.value = true;
    final d = DEPO;
    if (d is SqliteDepo) {
      d.hataDinle = (e) {
        try { OXLOG.add('hata', {'f': 'depo', 'm': e.toString().length > 80 ? e.toString().substring(0, 80) : e.toString()}); } catch (_) {}
        _kayitHatasi.value = true;
      };
    }
    await hesapKur();
    kopruPlanla();
    okumaKur();
    unawaited(sesleriYukle());
  } catch (e) {
    hata = e;
  }
  runApp(Uygulama(hata: hata));
}

/// Penceresiz çalışma: eşitle, köprüyü yaz, kapan (en çok ~1 dk).
Future<void> _arkaPlan(List<String> args) async {
  try {
    await cekirdekKur();
    await hesapKur(arka: true);
    if (args.contains('--sifirla')) {
      await HESAP.ilerlemeyiSifirla().timeout(const Duration(seconds: 60));
    } else if (args.any((a) => a.startsWith('--gun-sil='))) {
      final d = DateTime.parse(args.firstWhere((a) => a.startsWith('--gun-sil=')).substring(10));
      await HESAP.gunSil(DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ gunMs).timeout(const Duration(seconds: 60));
    } else {
      await HESAP.esitle(true).timeout(const Duration(seconds: 60));
    }
  } catch (e) {
    final m = e.toString();
    try { OXLOG.add('hesap_hata', {'f': 'arka', 'm': m.length > 120 ? m.substring(0, 120) : m}); } catch (_) {}
  }
  try { kopruYaz(); } catch (_) {}
  try { await hepsiniYaz().timeout(const Duration(seconds: 10)); } catch (_) {}
  exit(0);
}

/// Bilgisayarda ok tuşları sayfa değiştirir: uygulamanın kendi ok tuşu kısayolları (odak gezdirme) kaldırılır.
final Map<ShortcutActivator, Intent> _kisayollar = Map.of(WidgetsApp.defaultShortcuts)
  ..removeWhere((k, _) => k is SingleActivator &&
      [LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown].contains(k.trigger));

KeyEventResult _tus(FocusNode _, KeyEvent e) {
  if (e is! KeyDownEvent) return KeyEventResult.ignored;
  calismaDokun();
  final hw = HardwareKeyboard.instance;
  if (hw.isControlPressed || hw.isAltPressed || hw.isMetaPressed || hw.isShiftPressed) return KeyEventResult.ignored;
  final k = e.logicalKey;
  if (k == LogicalKeyboardKey.escape) {
    if (!pencereGeri()) geriTusu();
    return KeyEventResult.handled;
  }
  if (pencereAcikMi()) return KeyEventResult.ignored;
  final m = KOMSU[GEZGIN.su];
  if (m == null) return KeyEventResult.ignored;
  // Sola kaydırmak sağdaki sayfayı getirir: sağ ok = "sol" komşu.
  final hedef = k == LogicalKeyboardKey.arrowRight ? m.sol
      : k == LogicalKeyboardKey.arrowLeft ? m.sag
      : k == LogicalKeyboardKey.arrowUp ? m.ust
      : k == LogicalKeyboardKey.arrowDown ? m.alt
      : null;
  if (hedef == null) return KeyEventResult.ignored;
  git(hedef);
  return KeyEventResult.handled;
}

class Uygulama extends StatelessWidget {
  final Object? hata;
  const Uygulama({super.key, this.hata});

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _tus,
      child: MaterialApp(
        title: 'Thousand',
        debugShowCheckedModeBanner: false,
        shortcuts: _kisayollar,
        builder: (context, c) => DENEME ? Banner(message: 'DENEME', location: BannerLocation.topEnd, child: c) : c!,
        theme: ThemeData(colorSchemeSeed: acikTema.accent, brightness: Brightness.light),
        darkTheme: ThemeData(colorSchemeSeed: koyuTema.accent, brightness: Brightness.dark),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('tr', 'TR')],
        locale: const Locale('tr', 'TR'),
        home: hata != null ? _Hata(hata!) : const Kok(),
      ),
    );
  }
}

class _Hata extends StatelessWidget {
  final Object hata;
  const _Hata(this.hata);
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: Text('Uygulama açılamadı.\n\n$hata', textAlign: TextAlign.center)),
          ),
        ),
      );
}

Widget _ekran(String ad) => switch (ad) {
      'kartlar' => const KartlarEkrani(),
      'ilerleme' => const IlerlemeEkrani(),
      'sozluk' => const SozlukEkrani(),
      'arkadas' => const ArkadasEkrani(),
      'ayarlar' => const AyarlarEkrani(),
      'analiz' => const AnalizEkrani(),
      _ => const ListeEkrani(),
    };

class Kok extends StatefulWidget {
  const Kok({super.key});
  @override
  State<Kok> createState() => _KokState();
}

class _KokState extends State<Kok> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Timer(const Duration(milliseconds: 500), _hedefeGit);
  }

  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); super.dispose(); }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden || s == AppLifecycleState.detached) {
      hepsiniYaz();
      try { HESAP.arkaPlan(); } catch (_) {}
      try { kopruYaz(); } catch (_) {}
    } else if (s == AppLifecycleState.resumed) {
      Timer(const Duration(milliseconds: 300), _hedefeGit);
      try { HESAP.esitle(false).catchError((_) => false); } catch (_) {}   // öteki cihazda çalışıldıysa gelsin
    }
  }

  // Bildirime dokununca: hedef ekrana geç (uygulama kapalıyken açıldıysa da, açıkken öne geldiyse de).
  // Sınav sürerken onay sorulur; hedef zaten süren sınavsa hiçbir şey olmaz.
  Future<void> _hedefeGit() async {
    final h = await bildirimHedefi();
    if (h == null || !mounted) return;
    OXLOG.add('bildirim', {'a': 'ac', 'p': h[0]! + (h[1] != null ? '?${h[1]}' : '')});
    git(h[0]!, h[1]);
  }

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    final koyu = t.koyu;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (koyu ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: t.bg,
        systemNavigationBarIconBrightness: koyu ? Brightness.light : Brightness.dark,
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) { if (!didPop && !pencereGeri()) geriTusu(); },
        child: Material(
          color: t.bg,
          child: Stack(children: [
            Positioned.fill(
              child: Listener(   // çalışma süresi: her dokunuş sayılır (kopru/sure.dart)
                behavior: HitTestBehavior.translucent,
                onPointerDown: (_) => calismaDokun(),
                child: ListenableBuilder(
                  listenable: GEZGIN,
                  builder: (context, _) => KeyedSubtree(key: ValueKey(GEZGIN.ziyaret), child: _ekran(GEZGIN.su)),
                ),
              ),
            ),
            const Positioned.fill(child: DuyuruAlani()),
            const Positioned.fill(child: PencereAlani()),
            ValueListenableBuilder<bool>(
              valueListenable: _kayitHatasi,
              builder: (context, v, _) => !v
                  ? const SizedBox.shrink()
                  : Positioned(
                      left: 12, right: 12, top: MediaQuery.paddingOf(context).top + 12,
                      child: Semantics(
                        liveRegion: true,
                        child: GestureDetector(
                          onTap: () => _kayitHatasi.value = false,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFB03A2E), borderRadius: BorderRadius.circular(12),
                              boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 0, 0, .3), blurRadius: 18, offset: Offset(0, 6))],
                            ),
                            child: Text(
                              Platform.isAndroid
                                  ? '⚠️ İlerlemen kaydedilemedi — telefonun hafızası dolu olabilir. Biraz yer açıp uygulamayı yeniden aç. (Kapatmak için dokun)'
                                  : '⚠️ İlerlemen kaydedilemedi — diskte yer kalmamış olabilir. Biraz yer açıp uygulamayı yeniden aç. (Kapatmak için tıkla)',
                              style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}
