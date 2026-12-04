/*
 * Ortadaki pencere: tek yer, uygulamanın kökünde (PencereAlani, main.dart).
 * pencereAc(ciz, vazgec) → ciz(context, kapat) pencerenin içini çizer; aynı anda tek pencere, sonra açılan sıraya girer.
 * vazgec(kapat): geri tuşu ya da pencerenin dışına dokunma ("Vazgeç"); verilmezse pencere yalnız kendi düğmeleriyle
 * kapanır (ör. kurtarma kodunu kaydetme). Hazır olanlar: onayla (Tamam/Vazgeç) ve girdiIste.
 */
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../tema.dart';

typedef PencereCizici = Widget Function(BuildContext context, VoidCallback kapat);

class _Pencere {
  final PencereCizici ciz;
  late final VoidCallback kapat;
  VoidCallback? vazgec;
  _Pencere(this.ciz);
}

class _Sira extends ChangeNotifier {
  final List<_Pencere> l = [];
  void yenile() => notifyListeners();
}

final _Sira _sira = _Sira();

VoidCallback pencereAc(PencereCizici ciz, [void Function(VoidCallback kapat)? vazgec]) {
  final p = _Pencere(ciz);
  p.kapat = () { _sira.l.remove(p); _sira.yenile(); };
  if (vazgec != null) p.vazgec = () => vazgec(p.kapat);
  _sira.l.add(p);
  _sira.yenile();
  return p.kapat;
}

bool pencereAcikMi() => _sira.l.isNotEmpty;

/// Geri tuşu: açık pencere varsa "vazgeç"i çağırır (yoksa yutar). Pencere varsa true.
bool pencereGeri() {
  if (_sira.l.isEmpty) return false;
  final v = _sira.l.first.vazgec;
  if (v != null) v();
  return true;
}

class PencereAlani extends StatelessWidget {
  const PencereAlani({super.key});
  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    return ListenableBuilder(
      listenable: _sira,
      builder: (context, _) {
        final p = _sira.l.isNotEmpty ? _sira.l.first : null;
        return IgnorePointer(
          ignoring: p == null,
          child: AnimatedOpacity(
            opacity: p == null ? 0 : 1,
            duration: const Duration(milliseconds: 180),
            child: p == null
                ? const SizedBox.expand()
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () { if (p.vazgec != null) p.vazgec!(); },
                    child: Container(
                      color: t.scrim,
                      alignment: Alignment.center,
                      child: SafeArea(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(18),
                          child: Center(
                            child: GestureDetector(
                              onTap: () {},
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 400),
                                child: Material(
                                  color: t.card,
                                  borderRadius: BorderRadius.circular(20),
                                  elevation: 18,
                                  shadowColor: Colors.black54,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                                    child: KeyedSubtree(key: ObjectKey(p), child: Builder(builder: (c) => p.ciz(c, p.kapat))),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class Baslik extends StatelessWidget {
  final String metin;
  const Baslik(this.metin, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Semantics(header: true, child: Text(metin, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: temaOf(context).ink))),
      );
}

class Metin extends StatelessWidget {
  final String? metin;
  final InlineSpan? zengin;
  const Metin(this.metin, {super.key}) : zengin = null;
  const Metin.zengin(this.zengin, {super.key}) : metin = null;
  @override
  Widget build(BuildContext context) {
    final st = TextStyle(fontSize: 14, height: 20 / 14, color: temaOf(context).ex);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: zengin != null ? Text.rich(TextSpan(style: st, children: [zengin!])) : Text(metin ?? '', style: st),
    );
  }
}

/// tur: "dolu" (koyu), "bos" (açık), "kirmizi", "yesil", "mavi"; kucuk: satır içi düğme.
class Dugme extends StatefulWidget {
  final String metin;
  final VoidCallback? onBas;
  final String tur;
  final bool pasif, kucuk;
  final Color? yaziRengi, renk;   // renk: zemin rengi (turun yerine)
  final double? yaziBoyu;
  final EdgeInsets? dolgu;
  const Dugme({super.key, required this.metin, this.onBas, this.tur = 'dolu', this.pasif = false, this.kucuk = false,
      this.yaziRengi, this.yaziBoyu, this.dolgu, this.renk});
  @override
  State<Dugme> createState() => _DugmeState();
}

class _DugmeState extends State<Dugme> {
  bool _basili = false;
  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), w = widget;
    final bos = w.kucuk ? t.kartBg : (t.koyu ? t.soft : t.kartBg);
    final zemin = {'dolu': t.solid, 'bos': bos, 'kirmizi': t.red, 'yesil': t.green, 'mavi': t.accent}[w.tur] ?? t.solid;
    final yazi = w.tur == 'bos' ? t.ink : w.tur == 'dolu' ? t.onSolid : Colors.white;
    final kutu = Container(
      margin: w.kucuk ? EdgeInsets.zero : const EdgeInsets.only(top: 6),
      padding: w.dolgu ?? (w.kucuk ? const EdgeInsets.symmetric(vertical: 9, horizontal: 12) : const EdgeInsets.symmetric(vertical: 14)),
      alignment: w.kucuk ? null : Alignment.center,
      decoration: BoxDecoration(
        color: w.renk ?? zemin,
        borderRadius: BorderRadius.circular(w.kucuk ? 10 : 12),
        border: w.tur == 'bos' && w.kucuk ? Border.all(color: t.kartLine) : null,
      ),
      child: Text(w.metin,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: w.yaziBoyu ?? (w.kucuk ? 13 : 16), fontWeight: FontWeight.w800, color: w.yaziRengi ?? yazi)),
    );
    return Semantics(
      button: true,
      enabled: !w.pasif,
      child: GestureDetector(
        onTapDown: w.pasif ? null : (_) => setState(() => _basili = true),
        onTapUp: w.pasif ? null : (_) => setState(() => _basili = false),
        onTapCancel: () => setState(() => _basili = false),
        onTap: w.pasif ? null : w.onBas,
        child: MouseRegion(
          cursor: w.pasif ? SystemMouseCursors.basic : SystemMouseCursors.click,
          child: Opacity(opacity: w.pasif ? 0.55 : _basili ? 0.85 : 1, child: kutu),
        ),
      ),
    );
  }
}

/// Odaklanınca kenarı mavi.
class Girdi extends StatefulWidget {
  final TextEditingController denetci;
  final int? enCok;
  final String? ipucu;
  final bool otomatikOdak, buyukHarf;
  final ValueChanged<String>? onGonder;
  final ValueChanged<String>? onDegis;
  final TextStyle? stil;
  const Girdi({super.key, required this.denetci, this.enCok, this.ipucu, this.otomatikOdak = false, this.buyukHarf = false,
      this.onGonder, this.onDegis, this.stil});
  @override
  State<Girdi> createState() => _GirdiState();
}

class _GirdiState extends State<Girdi> {
  final FocusNode _odak = FocusNode();
  @override
  void initState() {
    super.initState();
    _odak.addListener(() => setState(() {}));
  }

  @override
  void dispose() { _odak.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final t = temaOf(context);
    return TextField(
      controller: widget.denetci,
      focusNode: _odak,
      autofocus: widget.otomatikOdak,
      autocorrect: false,
      enableSuggestions: false,
      maxLength: widget.enCok,
      textCapitalization: widget.buyukHarf ? TextCapitalization.characters : TextCapitalization.none,
      onSubmitted: widget.onGonder,
      onChanged: widget.onDegis,
      cursorColor: t.accent,
      style: widget.stil ?? TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: t.ink),
      decoration: InputDecoration(
        counterText: '',
        isDense: true,
        hintText: widget.ipucu,
        hintStyle: TextStyle(color: t.muted, fontWeight: FontWeight.w600, fontSize: 15),
        filled: true,
        fillColor: t.field,
        contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.kartLine, width: 2)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: t.accent, width: 2)),
      ),
    );
  }
}

class Hata extends StatelessWidget {
  final String metin;
  const Hata(this.metin, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 18),
          child: Text(metin, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: temaOf(context).red)),
        ),
      );
}

Future<bool> onayla(String baslik, String metin, {String evet = 'Tamam', bool tehlikeli = false}) {
  final c = Completer<bool>();
  pencereAc((context, kapat) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Baslik(baslik),
          if (metin.isNotEmpty) Metin(metin),
          Dugme(metin: evet, tur: tehlikeli ? 'kirmizi' : 'dolu', onBas: () { kapat(); c.complete(true); }),
          Dugme(metin: 'Vazgeç', tur: 'bos', onBas: () { kapat(); c.complete(false); }),
        ],
      ), (kapat) { kapat(); if (!c.isCompleted) c.complete(false); });
  return c.future;
}

Future<String?> girdiIste(String baslik, String ilk, int enCok) {
  final c = Completer<String?>();
  final d = TextEditingController(text: ilk);
  void bitir(VoidCallback kapat, String? v) { kapat(); if (!c.isCompleted) c.complete(v); }
  pencereAc((context, kapat) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Baslik(baslik),
          Girdi(denetci: d, enCok: enCok, otomatikOdak: true, onGonder: (v) => bitir(kapat, v)),
          const SizedBox(height: 10),
          Dugme(metin: 'Tamam', onBas: () => bitir(kapat, d.text)),
          Dugme(metin: 'Vazgeç', tur: 'bos', onBas: () => bitir(kapat, null)),
        ],
      ), (kapat) => bitir(kapat, null));
  return c.future;
}

@visibleForTesting
void pencereleriTemizle() { _sira.l.clear(); _sira.yenile(); }
