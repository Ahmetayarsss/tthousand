/*
 * "Sayfalar nerede? 🗺️" — ilk açılışta bir kez: sayfalar arası parmakla geçiş (kaydir.dart, gezinme.dart → KOMSU)
 * haritada gösterilir. Takma ad / bildirim kurulumu pencereleri önce açılır; art arda 1 sn hiç pencere yoksa çıkar.
 * Görüldüğü ox3000_tanitim_v1'de. Masaüstünde ok tuşları da anlatılır.
 */
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../cekirdek/cekirdek.dart';
import '../tema.dart';
import 'pencere.dart';

const _TANK = 'ox3000_tanitim_v1';

void tanitim() {
  bool gor;
  try { gor = (DEPO.getItem(_TANK) ?? '').isNotEmpty; } catch (_) { gor = true; }
  if (gor) return;
  Timer(const Duration(milliseconds: 1500), () {
    var bos = 0;
    Timer.periodic(const Duration(milliseconds: 500), (z) {
      if (pencereAcikMi()) { bos = 0; return; }
      if (++bos < 2) return;
      z.cancel();
      void tamam(VoidCallback kapat) {
        kapat();
        try { DEPO.setItem(_TANK, '1'); } catch (_) {}
        OXLOG.add('tanitim', {'a': 'tamam'});
      }
      pencereAc((context, kapat) => _Harita(tamam: () => tamam(kapat)), tamam);
      OXLOG.add('tanitim', {'a': 'goster'});
    });
  });
}

class _Harita extends StatelessWidget {
  final VoidCallback tamam;
  const _Harita({required this.tamam});

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    final masaustu = !Platform.isAndroid;
    Widget sayfa(String i, String ad, [bool burada = false]) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: burada ? t.solid : t.bg,
              border: Border.all(color: burada ? t.solid : t.ayrac, width: 1.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(i, style: const TextStyle(fontSize: 17, height: 19 / 17)),
              const SizedBox(height: 3),
              Text(ad, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, height: 12 / 10.5, color: burada ? t.onSolid : t.ink)),
              if (burada) const Text('Buradasın', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Color(0xFFF3D77E))),
            ]),
          ),
        );
    Widget yatay() => SizedBox(width: 8, child: Center(child: Container(height: 2, color: t.ayrac)));
    Widget bos([bool dar = false]) => dar ? const SizedBox(width: 8) : const Expanded(child: SizedBox());
    Widget dikey() => SizedBox(
          height: 10,
          child: Row(children: [
            Expanded(child: Center(child: Container(width: 2, color: t.ayrac))),
            bos(true), bos(), bos(true), bos(), bos(true), bos(),
          ]),
        );
    Widget madde(String ok, String b, String m) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 22, child: Text(ok, style: TextStyle(fontSize: 14, color: t.ink))),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: b, style: TextStyle(fontWeight: FontWeight.w800, color: t.ink)),
                TextSpan(text: ' $m'),
              ]), style: TextStyle(fontSize: 13, height: 18 / 13, color: t.en)),
            ),
          ]),
        );
    Widget satir(List<Widget> c) => SizedBox(height: 56, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: c));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      const Baslik('Sayfalar nerede? 🗺️'),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
            masaustu
                ? 'Sayfalar arasında fareyle sürükleyerek ya da klavyenin ok tuşlarıyla geçersin. Hepsi bu haritadaki gibi yan yana ve üst üste durur.'
                : 'Sayfalar arasında parmağını kaydırarak geçersin. Hepsi bu haritadaki gibi yan yana ve üst üste durur.',
            style: TextStyle(fontSize: 13.5, height: 19 / 13.5, color: t.ex)),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(children: [
          satir([sayfa('⚙️', 'Ayarlar'), yatay(), sayfa('📊', 'İstatistikler'), bos(true), bos(), bos(true), bos()]),
          dikey(),
          satir([sayfa('📖', 'Sözlük'), yatay(), sayfa('🏠', 'Ana sayfa', true), yatay(), sayfa('🃏', 'Test / Sınav'), yatay(), sayfa('📈', 'İlerleme')]),
          dikey(),
          satir([sayfa('👥', 'Arkadaşlar'), bos(true), bos(), bos(true), bos(), bos(true), bos()]),
        ]),
      ),
      if (masaustu) ...[
        madde('↔', 'Yandaki sayfa:', 'sağ ya da sol ok tuşu (veya fareyle yana sürükle).'),
        madde('↕', 'Üstteki / alttaki sayfa:', 'yukarı ya da aşağı ok tuşu.'),
        madde('⎋', 'Geri:', 'Esc tuşu.'),
      ] else ...[
        madde('↔', 'Yandaki sayfa:', 'parmağını sağa ya da sola kaydır.'),
        madde('⬇', 'Üstteki sayfa:', 'sayfanın en üstündeyken aşağı çek.'),
        madde('⬆', 'Alttaki sayfa:', 'sayfanın en altındayken yukarı it.'),
      ],
      const SizedBox(height: 8),
      Dugme(metin: 'Anladım', onBas: tamam),
    ]);
  }
}
