/*
 * Sözlük: 3000 kelimenin hepsinde arama (İngilizce ya da Türkçe), en çok 60 sonuç; boşken 📖. Karta dokununca kelime
 * okunur ve klavye kapanır. Arama sozluk/arama.dart'ta. Ekrandan çıkınca arama silinir. Kaydırma: sola Liste,
 * en üstte aşağı çekince Ayarlar, en altta yukarı itince Arkadaşlar.
 */
import 'package:material_ui/material_ui.dart';

import '../bilesenler/kaydir.dart';
import '../bilesenler/kelime_karti.dart';
import '../cekirdek/cekirdek.dart';
import '../ses.dart';
import '../sozluk/arama.dart';
import '../tema.dart';

List<SozlukOge>? _LISTE;

class SozlukEkrani extends StatefulWidget {
  const SozlukEkrani({super.key});
  @override
  State<SozlukEkrani> createState() => _SozlukEkraniState();
}

class _SozlukEkraniState extends State<SozlukEkrani> {
  final _q = TextEditingController();
  String? _okunan;

  @override
  void initState() {
    super.initState();
    _LISTE ??= kelimeListesi(GRUPLAR);
    OXLOG.add('sayfa', {'p': 'sozluk'});
  }

  @override
  void dispose() { durdur(); _q.dispose(); super.dispose(); }

  void _oku(SozlukOge x) {
    FocusScope.of(context).unfocus();
    setState(() => _okunan = x.d.k);
    kelimeyiOku(x.d.w, bitti: () { if (mounted && _okunan == x.d.k) setState(() => _okunan = null); }, hiz: 0.9);
  }

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    final dolu = _q.text.trim().isNotEmpty;
    final sonuc = ara(_LISTE!, _q.text);
    final liste = dolu
        ? ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 60),
            itemCount: sonuc.length,
            itemBuilder: (context, i) {
              final x = sonuc[i];
              return KelimeKarti(key: ValueKey(x.d.k), sozluk: true, d: x.d, seviye: x.seviye, okunuyor: _okunan == x.d.k, onBas: () => _oku(x));
            },
          )
        : Padding(padding: const EdgeInsets.only(top: 40), child: Text('📖', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, color: t.muted)));
    return KenarIzleyici(
      child: liste,
      builder: (context, kenar, liste) => Kaydir(
        ad: 'sozluk',
        kenar: dolu ? kenar : const Kenar(true, true),
        child: Container(
          color: t.bg,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line, width: 0.5))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Semantics(header: true, child: Text('Sözlük', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.34, color: t.ink))),
                      const SizedBox(height: 10),
                      Semantics(
                        label: 'Sözlükte ara (İngilizce ya da Türkçe)',
                        child: TextField(
                          controller: _q,
                          onChanged: (_) => setState(() {}),
                          autocorrect: false,
                          enableSuggestions: false,
                          style: TextStyle(fontSize: 15, color: t.ink),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true, fillColor: t.field,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.line)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.line)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.accent)),
                            suffixIcon: !dolu ? null : IconButton(icon: Icon(Icons.close, size: 18, color: t.muted), onPressed: () => setState(_q.clear)),
                          ),
                        ),
                      ),
                    ]),
                  ),
                  Expanded(child: liste),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
