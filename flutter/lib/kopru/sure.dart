/*
 * Çalışma süresi: kullanıcı Kartlar'da (sm) ya da Liste / Sözlük'te (dm) dokundukça ya da tuşa bastıkça geçen süre
 * bugünün kaydına eklenir (srs.dart → sureDokun; 60 sn'den uzun ara sayılmaz). "Listeyi oku" her kelimede sayar
 * (okuma.dart). Ardından köprü kaydı (kopru.dart) yenilenir.
 */
import '../cekirdek/cekirdek.dart';
import '../cekirdek/deneme.dart';
import '../gezinme.dart';
import 'kopru.dart';

void calismaDokun([String? alan]) {
  if (DENEME) return;
  final e = GEZGIN.su;
  final a = alan ?? (e == 'kartlar' ? 'sm' : (e == 'index' || e == 'sozluk') ? 'dm' : null);
  if (a == null) return;
  try { SRS.sureDokun(a); } catch (_) {}
  kopruPlanla();
}
