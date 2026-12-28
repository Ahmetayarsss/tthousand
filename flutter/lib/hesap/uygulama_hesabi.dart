/*
 * Uygulamanın hesabı: hesap.dart'ı bu cihazın deposuyla (ve Android'de bildirim köprüsüyle) kurar. Açılıştan 2 sn
 * sonra hatırlatmalar, özet/kayıtlar ve arkadaş bildirimleri; arka plana geçerken hatırlatmalar, özet, yedek ve
 * kayıtlar. Hesap değişince (açıldı, taşındı, silindi, ad değişti) HESAP_DEGISTI dinleyenleri yeniden çizer.
 */
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../bildirim/kopru.dart';
import '../cekirdek/cekirdek.dart';
import '../gezinme.dart';
import '../kopru/kopru.dart';
import 'hesap.dart';

late HesapIsleri HESAP;
String? SURUM;
String CIHAZ = '';

class _Degisti extends ChangeNotifier { void haber() => notifyListeners(); }
final _Degisti HESAP_DEGISTI = _Degisti();
void hesapDegisti() => HESAP_DEGISTI.haber();

final http.Client _istemci = http.Client();
Future<HttpCevap> _getir(String url, Map<String, String> basliklar, String govde) async {
  final r = await _istemci.post(Uri.parse(url), headers: basliklar, body: govde).timeout(const Duration(seconds: 30));
  return HttpCevap(r.statusCode, utf8Govde(r));
}

String utf8Govde(http.Response r) {
  try { return const Utf8Decoder().convert(r.bodyBytes); } catch (_) { return r.body; }
}

Future<void> hesapKur({bool arka = false}) async {
  try {
    final p = await PackageInfo.fromPlatform();
    SURUM = p.version;
  } catch (_) {}
  try {
    final di = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final a = await di.androidInfo;
      CIHAZ = 'Android ${a.version.release}; ${a.manufacturer} ${a.model}; Thousand $SURUM';
    } else if (Platform.isWindows) {
      final w = await di.windowsInfo;
      CIHAZ = 'Windows ${w.displayVersion}; ${w.productName}; Thousand $SURUM';
    } else {
      CIHAZ = '${Platform.operatingSystem} ${Platform.operatingSystemVersion}; Thousand $SURUM';
    }
  } catch (_) {
    CIHAZ = '${Platform.operatingSystem}; Thousand $SURUM';
  }
  HESAP = HesapIsleri(depo: DEPO, fetch: _getir, SRS: SRS, L: OXLOG, B: BILDIRIM, cihaz: CIHAZ, surum: SURUM);
  HESAP.sessiz = arka;
  if (arka) return;   // penceresiz çalışma: yalnız eşitleme (main.dart)
  // Eşitlemeyle öteki cihazın ilerlemesi geldi: köprü yazılsın, açık ekran yenilensin (süren sınav bozulmasın).
  HESAP.veriDegisti = () { kopruPlanla(); if (GEZGIN.su != 'kartlar') GEZGIN.yenile(); };
  Timer(const Duration(seconds: 2), () => HESAP.acilis());
  // Bilgisayarda uygulama gün boyu açık kalabilir: telefondaki çalışma 10 dakikada bir alınsın (köprüye de düşsün).
  if (Platform.isWindows) Timer.periodic(const Duration(minutes: 10), (_) => HESAP.esitle(false).catchError((_) => false));
}

// Bildirime dokunarak açıldıysa gidilecek ekran: (ad, mod). Bir kez verir.
const Map<String, List<String?>> _EKRAN = {
  'index.html': ['index', null], 'arkadaslar.html': ['arkadas', null],
  'kartlar.html?exam=1': ['kartlar', 'sinav'], 'kartlar.html': ['kartlar', null],
};

Future<List<String?>?> bildirimHedefi() async {
  final b = BILDIRIM;
  if (b == null) return null;
  final s = await b.launchTarget();
  if (s == null) return null;
  return _EKRAN[s] ?? _EKRAN['index.html'];
}
