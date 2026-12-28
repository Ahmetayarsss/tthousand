/*
 * Sayfalar arası geçiş: parmakla kaydırarak (bilesenler/kaydir.dart), bilgisayarda ok tuşlarıyla ve bildirimle.
 * Görünür çubuk yok. Telefonun geri tuşu (bilgisayarda Esc) bir önceki sayfaya döner (gezilen sayfaların sırası);
 * geçmiş bitince uygulamadan çıkar.
 *   git(ad, mod): ekrana geç. Sınav sürerken önce Kartlar ekranı onay sorar (cikisBekcisi). Kartlar'a mod
 *     verilmezse Test açılır; bildirimden gelişte "sinav".
 *   KOMSU: kaydırma haritası: sol = sola kaydırınca, sag = sağa kaydırınca, ust = sayfanın en üstündeyken aşağı
 *     çekince, alt = en altındayken yukarı itince.
 */
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class Komsu {
  final String? sol, sag, ust, alt;
  const Komsu({this.sol, this.sag, this.ust, this.alt});
}

const EKRANLAR = ['index', 'kartlar', 'ilerleme', 'sozluk', 'arkadas', 'ayarlar', 'analiz'];

const Map<String, Komsu> KOMSU = {
  'index': Komsu(sol: 'kartlar', sag: 'sozluk'),
  'kartlar': Komsu(sol: 'ilerleme', sag: 'index'),
  'ilerleme': Komsu(sag: 'kartlar'),
  'sozluk': Komsu(sol: 'index', ust: 'ayarlar', alt: 'arkadas'),
  'arkadas': Komsu(ust: 'sozluk'),
  'ayarlar': Komsu(sol: 'analiz', alt: 'sozluk'),
  'analiz': Komsu(sag: 'ayarlar'),
};

class GitHedefi {
  final String ad;
  final String? mod;
  const GitHedefi(this.ad, [this.mod]);
}

/// Hangi ekranın açık olduğu ve geçmiş. Her geçişte ekran yeniden kurulur (ziyaret numarası değişir).
class Gezgin extends ChangeNotifier {
  final List<String> gecmis = ['index'];
  int ziyaret = 0;
  Map<String, String> parametre = {};   // ör. index → {kutla: "1"}

  String get su => gecmis.last;

  void _ac(String ad, {Map<String, String>? param}) {
    parametre = param ?? {};
    if (gecmis.last == ad && param == null) return;
    gecmis.add(ad);
    if (gecmis.length > 50) gecmis.removeAt(0);
    ziyaret++;
    notifyListeners();
  }

  /// Açık ekranı yeniden kur (ilerleme dışarıdan değişti: eşitleme).
  void yenile() { ziyaret++; notifyListeners(); }

  /// Bir önceki sayfa; geçmiş yoksa uygulamadan çık.
  void geri() {
    if (gecmis.length > 1) {
      gecmis.removeLast();
      parametre = {};
      ziyaret++;
      notifyListeners();
    } else if (Platform.isAndroid) {
      SystemNavigator.pop();   // bilgisayarda pencere açık kalır
    }
  }
}

final Gezgin GEZGIN = Gezgin();

// Sınav sürerken çıkış onayı. Kartlar ekranı bir bekçi kaydeder; bekçi geçişi üstlenirse true döner.
bool Function(void Function() gec, GitHedefi hedef)? _bekci;
void Function() cikisBekcisi(bool Function(void Function() gec, GitHedefi hedef) f) {
  _bekci = f;
  return () { if (_bekci == f) _bekci = null; };
}

bool cikisSor(void Function() gec, GitHedefi hedef) => _bekci != null && _bekci!(gec, hedef);

// Kartlar'ın açılacağı mod: ekrana gelince bir kez okunur. Kartlar zaten açıksa dinleyicisi çağrılır.
String? _istenen;
void Function()? _modDinle;
String? kartlarModu() { final m = _istenen; _istenen = null; return m; }
void Function() kartlarDinle(void Function() f) {
  _modDinle = f;
  return () { if (_modDinle == f) _modDinle = null; };
}

void git(String ad, [String? mod, Map<String, String>? param]) {
  void gec() {
    if (ad == 'kartlar') _istenen = mod ?? 'test';
    final zatenAcik = GEZGIN.su == ad && param == null;
    GEZGIN._ac(ad, param: param);
    if (ad == 'kartlar' && zatenAcik && _modDinle != null) _modDinle!();
  }
  if (!cikisSor(gec, GitHedefi(ad, mod))) gec();
}

// Geri tuşu: önce açık pencere, sonra ekranın kendi işleyicisi (ör. sınavdan çıkış onayı), sonra bir önceki sayfa.
final List<bool Function()> _geriIsleyiciler = [];
void Function() geriDinle(bool Function() f) {
  _geriIsleyiciler.add(f);
  return () => _geriIsleyiciler.remove(f);
}

void geriGit() => GEZGIN.geri();

void geriTusu() {
  for (final f in _geriIsleyiciler.reversed.toList()) {
    if (f()) return;
  }
  geriGit();
}
