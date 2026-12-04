/*
 * Kelime verisi: assets/veri/kelimeler.json (scripts/build_all.py üretir; kaynak data/all_groups.json).
 * Gruplar sırasıyla (grup 1 → 30, grup içi isimler → fiiller → sıfatlar → zarflar → diğer).
 */
class Kelime {
  final String w, pos, sec, tr, ok, en;
  final List<String> ex;
  final Map<String, String> ipucuHaritasi;   // anlam → ipucu (ek anlamları, ör. "-ecek")
  final String? ipucu;                       // anlam kartında o anlamın ipucu
  String k = '';                             // SRS anahtarı ("grupNo|kelime"), katalog kurulunca

  Kelime({required this.w, this.pos = '', this.sec = '', this.tr = '', this.ok = '', this.en = '',
      this.ex = const [], this.ipucuHaritasi = const {}, this.ipucu});

  factory Kelime.json(Map<String, dynamic> j) {
    final ex = j['ex'];
    final ip = j['ipucu'];
    return Kelime(
      w: (j['w'] ?? '').toString(),
      pos: (j['pos'] ?? '').toString(),
      sec: (j['sec'] ?? '').toString(),
      tr: (j['tr'] ?? '').toString(),
      ok: (j['ok'] ?? '').toString(),
      en: (j['en'] ?? '').toString(),
      ex: ex is List ? ex.map((e) => e.toString()).where((e) => e.isNotEmpty).toList() : (ex is String && ex.isNotEmpty ? [ex] : const []),
      ipucuHaritasi: ip is Map ? ip.map((a, b) => MapEntry(a.toString(), b.toString())) : const {},
    );
  }

  /// Çok anlamlı kelimenin tek anlamlık kartı: tr yalnız o anlam, örnekler yok, ek anlamında ipucu.
  Kelime anlamKarti(String anlam) {
    final x = Kelime(w: w, pos: pos, sec: sec, tr: anlam, ok: ok, en: en, ex: const [], ipucuHaritasi: ipucuHaritasi,
        ipucu: ipucuHaritasi[anlam]);
    x.k = k;
    return x;
  }
}

class Grup {
  final int no;
  final String level;
  final List<Kelime> items;
  Grup(this.no, this.level, this.items);
  factory Grup.json(Map<String, dynamic> j) =>
      Grup((j['no'] as num).toInt(), (j['level'] ?? '').toString(), ((j['items'] as List?) ?? []).map((e) => Kelime.json(e as Map<String, dynamic>)).toList());
}
