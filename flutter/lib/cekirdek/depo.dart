/*
 * Kalıcı anahtar-değer deposu (eski uygulamadaki localStorage'ın karşılığı). Anahtarlar ox3000_*; değerler JSON metni.
 * Okuma ve yazma eşzamanlı (bellekteki kopya); diske yazma arkadan, sırayla (sqlite_depo.dart).
 * Testlerde BellekDepo kullanılır.
 */
abstract class Depo {
  String? getItem(String k);
  void setItem(String k, String v);
  void removeItem(String k);
  Iterable<String> get anahtarlar;
}

class BellekDepo implements Depo {
  final Map<String, String> m;
  BellekDepo([Map<String, String>? ilk]) : m = ilk ?? {};
  @override
  String? getItem(String k) => m[k];
  @override
  void setItem(String k, String v) => m[k] = v;
  @override
  void removeItem(String k) => m.remove(k);
  @override
  Iterable<String> get anahtarlar => m.keys;
}
