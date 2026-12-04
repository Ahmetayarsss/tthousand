/*
 * Bildirim kurulumu penceresi: bildirimlerin gelmesi için gereken izinler, her biri tek dokunuşla — bildirim izni,
 * otomatik başlatma (yalnız uygulamaları kendiliğinden kapatan markalarda). Telefonun ayarlarından dönünce durum
 * yenilenir. Android'de; başka yerde açılmaz.
 * bildirimKurulumu(zorla, bitti): zorla değilse yalnız bir kez ve eksik adım varsa; açılmadıysa izni bir kez sorar.
 */
import 'package:material_ui/material_ui.dart';

import '../bilesenler/pencere.dart';
import '../hesap/hesap.dart';
import '../hesap/uygulama_hesabi.dart';
import '../tema.dart';

Future<bool> bildirimKurulumu({bool zorla = false, VoidCallback? bitti}) async {
  final d = await HESAP.kurulumDurum();
  if (d == null) { bitti?.call(); return false; }
  if (!zorla && !await HESAP.kurulumGosterilsin()) { HESAP.izinIlk(); bitti?.call(); return false; }
  void kapat2(VoidCallback kapat) { kapat(); bitti?.call(); }
  pencereAc((context, kapat) => _Kurulum(ilk: d, kapat: () => kapat2(kapat)), kapat2);
  return true;
}

class _Kurulum extends StatefulWidget {
  final KurulumDurumu ilk;
  final VoidCallback kapat;
  const _Kurulum({required this.ilk, required this.kapat});
  @override
  State<_Kurulum> createState() => _KurulumState();
}

class _KurulumState extends State<_Kurulum> with WidgetsBindingObserver {
  late KurulumDurumu _d = widget.ilk;
  String _not = '';

  @override
  void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); }
  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); super.dispose(); }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) Future.delayed(const Duration(milliseconds: 400), _yenile);
  }

  Future<void> _yenile() async {
    final d = await HESAP.kurulumDurum();
    if (mounted && d != null) setState(() => _d = d);
  }

  Future<void> _adim(String id) async {
    final r = await HESAP.kurulumAdim(id);
    if (id == 'otobas' && mounted) {
      setState(() => _not = r == 'otobas' ? '' : r == 'uygulama' ? 'Açılan sayfada “Otomatik başlatma”yı bulup aç.' : 'Bu telefonda otomatik başlatma ayarı bulunamadı; gerekmeyebilir.');
    }
    await _yenile();
  }

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), d = _d;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Baslik('Bildirimleri ayarla 🔔'),
        Metin('Hatırlatmalar ve dürtmeler zamanında gelsin diye telefonunda ${d.adim.length > 1 ? '${d.adim.length} küçük izin' : 'bir izin'} gerekiyor. Her biri tek dokunuş.'),
        for (var i = 0; i < d.adim.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: t.kartLine))),
            child: Row(children: [
              Container(
                width: 28, height: 28, alignment: Alignment.center,
                decoration: BoxDecoration(color: d.adim[i].ok ? t.green : t.soft, shape: BoxShape.circle),
                child: Text(d.adim[i].ok ? '✓' : '${i + 1}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: d.adim[i].ok ? Colors.white : t.ink)),
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.adim[i].t, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.ink)),
                const SizedBox(height: 2),
                Text(d.adim[i].s, style: TextStyle(fontSize: 12.5, height: 17 / 12.5, color: t.muted)),
              ])),
              const SizedBox(width: 10),
              d.adim[i].ok
                  ? Text('Tamam', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: t.green))
                  : Dugme(kucuk: true, tur: 'mavi', metin: d.adim[i].btn, onBas: () => _adim(d.adim[i].id)),
            ]),
          ),
        if (_not.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_not, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.yaziIpucu))),
        Dugme(metin: d.tamam ? 'Bitti' : 'Sonra', onBas: widget.kapat),
      ],
    );
  }
}
