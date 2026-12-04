/*
 * Çekirdek: depo (sqlite_depo.dart), SRS (srs.dart), kullanım kaydı (log.dart) ve kelime verisi. Uygulama açılırken
 * bir kez kur() çağrılır; sonra her yerden SRS, OXLOG, GRUPLAR, ANAHTARLA kullanılır.
 */
import 'dart:convert';

import 'package:flutter/services.dart';

import 'depo.dart';
import 'kelime.dart';
import 'log.dart';
import 'sqlite_depo.dart';
import 'srs.dart';

class KayitYeri {
  final Kelime d;
  final Grup g;
  const KayitYeri(this.d, this.g);
}

late Depo DEPO;
late Srs SRS;
late OxLog OXLOG;
late List<Grup> GRUPLAR;
final Map<String, KayitYeri> ANAHTARLA = {};   // anahtar → kelime ve grubu

/// Testlerde ve uygulamada: verilen depo ve gruplarla çekirdeği kurar.
void cekirdekBagla(Depo depo, List<Grup> gruplar) {
  DEPO = depo;
  OXLOG = OxLog(depo);
  SRS = Srs(depo)..log = OXLOG;
  GRUPLAR = gruplar;
  SRS.setCatalog(Srs.catalogFromGroups(gruplar));
  ANAHTARLA.clear();
  for (final g in gruplar) {
    for (final d in g.items) { ANAHTARLA[d.k] = KayitYeri(d, g); }
  }
}

Future<void> cekirdekKur() async {
  final depo = await SqliteDepo.ac();
  final ham = await rootBundle.loadString('assets/veri/kelimeler.json');
  final gruplar = (jsonDecode(ham) as List).map((e) => Grup.json(e as Map<String, dynamic>)).toList();
  cekirdekBagla(depo, gruplar);
}

/// Uygulama arka plana geçerken: biriken kayıtlar ve depo hemen yazılsın.
Future<void> hepsiniYaz() async {
  OXLOG.yaz();
  final d = DEPO;
  if (d is SqliteDepo) await d.yaz();
}
