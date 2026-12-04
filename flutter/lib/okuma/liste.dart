/*
 * "Listeyi oku"nun okuma listesi, ekrandan bağımsız: servise verilen diziler (kelime, ses kaynağı, Türkçe anlam,
 * okunacak Türkçe metin, seviye). test/okuma_test.dart denetler.
 */
import '../cekirdek/cekirdek.dart';

/// Türkçe okuma metni: parantez içi atılır, ";" virgül olur, ek tiresi okunmaz ("-den" → "den").
String trSay(String? t) {
  var s = (t ?? '').replaceAll(RegExp(r'\([^)]*\)'), ' ').replaceAll(';', ',');
  s = s.replaceAllMapped(RegExp(r'(^|[\s,])-+'), (m) => m[1]!);
  s = s.replaceAll(RegExp(r'\s+,'), ',').replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'^[\s,]+|[\s,]+$'), '');
  return s;
}

class OkumaListesi {
  final List<String> words, slugs, trs, says, levels;
  OkumaListesi(this.words, this.slugs, this.trs, this.says, this.levels);
  Map<String, dynamic> harita() => {'words': words, 'slugs': slugs, 'trs': trs, 'says': says, 'levels': levels};
}

/// anahtarlar: listedeki sırayla; bul(k) → kelime ve grubu; kaynak(w) → sesin kaynağı ("" = kayıt yok, TTS okur).
OkumaListesi okumaListesi(List<String> anahtarlar, KayitYeri? Function(String) bul, String Function(String) kaynak) {
  final es = anahtarlar.map(bul).whereType<KayitYeri>().toList();
  return OkumaListesi(
    es.map((e) => e.d.w).toList(),
    es.map((e) => kaynak(e.d.w)).toList(),
    es.map((e) => e.d.tr).toList(),
    es.map((e) => trSay(e.d.tr)).toList(),
    es.map((e) => e.g.level).toList(),
  );
}
