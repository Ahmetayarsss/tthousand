/*
 * İstatistikler: genel kutucuklar, son 30 günün cevapları ve doğruluğu, kutu dağılımı, önümüzdeki 7 günün tekrar
 * yükü, en çok yanlış yapılanlar. Hesaplar ilerleme/veri.dart'ta, grafikler ilerleme/grafikler.dart'ta. Grafiğin
 * dışına dokununca ipucu kapanır. Ayarlar'dan sola kaydırarak açılır, sağa kaydırınca Ayarlar.
 */
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../bilesenler/kaydir.dart';
import '../bilesenler/pano.dart';
import '../cekirdek/cekirdek.dart';
import '../ilerleme/grafikler.dart';
import '../ilerleme/veri.dart' as V;
import '../tema.dart';

class AnalizEkrani extends StatefulWidget {
  const AnalizEkrani({super.key});
  @override
  State<AnalizEkrani> createState() => _AnalizEkraniState();
}

class _AnalizEkraniState extends State<AnalizEkrani> {
  late final String _baslik;
  late final List<List<String>> _kutucuk;
  late final List<V.GunSayisi> _gun;
  late final List<int> _kutu;
  late final List<V.GunTekrar> _yedi;
  late final List<V.Kayit> _yanlis;
  Ipucu? _ip;
  final Map<String, bool> _acik = {};

  @override
  void initState() {
    super.initState();
    final kay = V.kayitlar(SRS, ANAHTARLA), lv = SRS.topLevel();
    _baslik = '${SRS.inCycle()}${lv != null ? ' · $lv' : ''}';
    _kutucuk = V.kutucuklar(SRS, (k) => ANAHTARLA[k] != null ? math.max(1, SRS.meanings(ANAHTARLA[k]!.d).length) : 1);
    _gun = V.son30(SRS);
    _kutu = V.kutuDagilimi(kay);
    _yedi = V.yediGun(SRS, kay);
    _yanlis = V.enCokYanlis(kay);
    OXLOG.add('sayfa', {'p': 'analiz'});
  }

  void _goster(String grafik, Ipucu? x) => setState(() => _ip = x);

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    final cevapli = _gun.where((x) => x.n > 0).toList().reversed.toList();
    Widget bos(String m) => Padding(padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(m, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: t.muted)));
    Widget tabloDugmesi(String id) => Align(
          alignment: Alignment.centerLeft,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _acik[id] = !(_acik[id] ?? false)),
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4, right: 8),
              child: Text(_acik[id] == true ? 'Tabloyu gizle' : 'Tabloyu göster', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: t.s1)),
            ),
          ),
        );
    String yuzde(V.GunSayisi x) => '%${(x.ok / x.n * 100).round()}';

    return Kaydir(
      ad: 'analiz',
      child: Container(
        color: t.kartBg,
        child: SafeArea(
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (_) { if (_ip != null) setState(() => _ip = null); return false; },
            child: IpucuKapatici(
              kapat: () { if (_ip != null) setState(() => _ip = null); },
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Semantics(header: true, child: Text('İstatistikler', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: t.ink))),
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 12),
                          child: Text(_baslik, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: t.muted)),
                        ),
                        Pano(baslik: 'Genel', sik: true, children: [
                          const SizedBox(height: 8),
                          LayoutBuilder(builder: (context, k) {
                            // İki eşit sütun: uzun değerin (tarih) kutusu değeri sığacak kadar genişler.
                            final w = (k.maxWidth - 8) / 2;
                            return Wrap(spacing: 8, runSpacing: 8, children: [
                              for (final x in _kutucuk)
                                Container(
                                  width: math.max(w, x[1].length * 14.5 + 24).clamp(0, k.maxWidth),
                                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
                                  decoration: BoxDecoration(color: t.kartBg, borderRadius: BorderRadius.circular(12)),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(x[0], style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: t.muted)),
                                    const SizedBox(height: 3),
                                    Text(x[1], maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 24, height: 28 / 24, fontWeight: FontWeight.w800, color: t.ink)),
                                    if (x[2].isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2),
                                        child: Text(x[2], style: TextStyle(fontSize: 11, color: t.muted))),
                                  ]),
                                ),
                            ]);
                          }),
                        ]),
                        Pano(baslik: 'Günlük cevaplar', aciklama: 'Son 30 gün, sınavda verilen cevaplar', children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(children: [
                              for (final (ad, renk) in [('Doğru', t.s1), ('Yanlış', t.s2)]) ...[
                                Container(width: 10, height: 10, decoration: BoxDecoration(color: renk, borderRadius: BorderRadius.circular(2))),
                                const SizedBox(width: 5),
                                Text(ad, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.ink2)),
                                const SizedBox(width: 14),
                              ],
                            ]),
                          ),
                          GunlukCevaplar(srs: SRS, gunler: _gun, ip: _ip, goster: _goster),
                          tabloDugmesi('gunluk'),
                          if (_acik['gunluk'] == true)
                            cevapli.isEmpty
                                ? bos('Kayıt yok')
                                : Tablo(basliklar: const ['Gün', 'Cevap', 'Doğru', 'Yanlış', 'Doğruluk'], sayiSutun: const [1, 2, 3, 4], satirlar: [
                                    for (final x in cevapli) [V.gunAyYil(SRS, x.d), V.sayi(x.n), V.sayi(x.ok), V.sayi(x.bad), yuzde(x)],
                                  ]),
                        ]),
                        Pano(baslik: 'Günlük doğruluk', aciklama: 'Son 30 gün, cevap verilen günler (%)', children: [
                          GunlukDogruluk(srs: SRS, gunler: _gun, ip: _ip, goster: _goster),
                          tabloDugmesi('dogruluk'),
                          if (_acik['dogruluk'] == true)
                            cevapli.isEmpty
                                ? bos('Kayıt yok')
                                : Tablo(basliklar: const ['Gün', 'Doğru / Cevap', 'Doğruluk'], sayiSutun: const [1, 2], satirlar: [
                                    for (final x in cevapli) [V.gunAyYil(SRS, x.d), '${V.sayi(x.ok)} / ${V.sayi(x.n)}', yuzde(x)],
                                  ]),
                        ]),
                        Pano(baslik: 'Kutu dağılımı', aciklama: 'Çalışılan kelimelerin bulunduğu kutular', children: [
                          KutuDagilimi(sayilar: _kutu, ip: _ip, goster: _goster),
                        ]),
                        Pano(baslik: 'Önümüzdeki 7 gün', aciklama: 'Her gün vadesi gelecek tekrar sayısı (bugün = gecikenler dahil)', children: [
                          YediGun(srs: SRS, gunler: _yedi, ip: _ip, goster: _goster),
                          tabloDugmesi('yedi'),
                          if (_acik['yedi'] == true)
                            Tablo(basliklar: const ['Gün', 'Tarih', 'Tekrar'], sayiSutun: const [2], satirlar: [
                              for (final (i, x) in _yedi.indexed) [V.gunAdi(SRS, i, x.d), V.gunAyYil(SRS, x.d), V.sayi(x.n)],
                            ]),
                        ]),
                        Pano(baslik: 'En çok yanlış yapılanlar', sik: true, children: [
                          _yanlis.isEmpty
                              ? bos('Henüz yanlış cevap yok')
                              : Tablo(basliklar: const ['Kelime', 'Türkçe', 'Yanlış', 'Kutu'], sayiSutun: const [2], trSutun: const [1], satirlar: [
                                  for (final r in _yanlis) [ANAHTARLA[r.k]!.d.w, ANAHTARLA[r.k]!.d.tr, V.sayi(r.l), r.b >= 4 ? 'Olgun' : '${r.b}'],
                                ]),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
