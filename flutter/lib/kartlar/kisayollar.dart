/*
 * Kartlar ekranının klavye kısayolları (bilgisayarda): kartı aç, Bilemedim / Tekrar, Bildim / Biliyorum, kelimeyi
 * yeniden dinle. Ayarlar'dan değiştirilir; bu cihaza özeldir (yedeklenmez), anahtar: ox3000_kisayol_v1
 * ({eylem: tuş kimliği}). Enter kartı her zaman açar; Esc, ok tuşları ve F11 (geri, sayfa değiştirme, tam ekran)
 * atanamaz. "Kartı çevir" Bildim ya da Bilemedim ile aynı tuşu paylaşabilir (kapalı kartı açar, açık kartı cevaplar);
 * diğer eylemler paylaşamaz: tuş çakışan eyleme atanınca iki eylem tuşlarını değiştirir.
 */
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../cekirdek/cekirdek.dart';

const KISAYOL_ANAHTARI = 'ox3000_kisayol_v1', YAZARAK_ANAHTARI = 'ox3000_yazarak_v1';

class KisayolEylemi {
  final String id, ad;
  final LogicalKeyboardKey varsayilan;
  const KisayolEylemi(this.id, this.ad, this.varsayilan);
}

const KISAYOL_EYLEMLERI = [
  KisayolEylemi('ac', 'Kartı çevir', LogicalKeyboardKey.space),
  KisayolEylemi('bilemedim', 'Bilemedim / Tekrar', LogicalKeyboardKey.digit1),
  KisayolEylemi('bildim', 'Bildim / Biliyorum', LogicalKeyboardKey.digit2),
  KisayolEylemi('oku', 'Kelimeyi yeniden dinle', LogicalKeyboardKey.keyR),
];

/// Kısayollar yalnız bilgisayarda gösterilir (telefonda klavye yok).
bool get kisayolVarMi => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

/// Bilgisayarda bütün kartlar yazarak onaylanır (varsayılan açık; Ayarlar'dan kapatılır, bu cihaza özel).
/// Telefonda hep kapalı: orada sınavın %10'u yazılıdır.
bool yazarakMi() => kisayolVarMi && DEPO.getItem(YAZARAK_ANAHTARI) != '0';
void yazarakAyarla(bool acik) { try { DEPO.setItem(YAZARAK_ANAHTARI, acik ? '1' : '0'); } catch (_) {} }

final _atanamaz = {
  LogicalKeyboardKey.escape, LogicalKeyboardKey.f11, LogicalKeyboardKey.enter, LogicalKeyboardKey.numpadEnter,
  LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown,
  LogicalKeyboardKey.shift, LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.shiftRight,
  LogicalKeyboardKey.control, LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.controlRight,
  LogicalKeyboardKey.alt, LogicalKeyboardKey.altLeft, LogicalKeyboardKey.altRight,
  LogicalKeyboardKey.meta, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.metaRight,
  LogicalKeyboardKey.tab, LogicalKeyboardKey.capsLock,
};

/// Bu tuş kısayol olabilir mi; olamıyorsa nedeni.
String? atanamazNedeni(LogicalKeyboardKey k) {
  if (k == LogicalKeyboardKey.escape) return 'Esc geri tuşudur.';
  if (k == LogicalKeyboardKey.f11) return 'F11 tam ekranı açıp kapatır.';
  if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) return 'Enter kartı her zaman açar.';
  if ({LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown}.contains(k)) {
    return 'Ok tuşları sayfa değiştirir.';
  }
  if (_atanamaz.contains(k)) return 'Bu tuş kısayol olamaz.';
  return null;
}

Map<String, int> _kayitli() {
  try {
    final v = jsonDecode(DEPO.getItem(KISAYOL_ANAHTARI) ?? '{}');
    if (v is Map) return {for (final e in v.entries) if (e.value is int) '${e.key}': e.value as int};
  } catch (_) {}
  return {};
}

/// Eylemlerin şu anki tuşları.
Map<String, LogicalKeyboardKey> kisayollar() {
  final k = _kayitli();
  return {
    for (final e in KISAYOL_EYLEMLERI)
      e.id: k[e.id] != null ? (LogicalKeyboardKey.findKeyByKeyId(k[e.id]!) ?? e.varsayilan) : e.varsayilan,
  };
}

/// Tuşa basılınca hangi eylemler (boş olabilir; "ac" ile bir cevap eylemi birlikte olabilir).
Set<String> kisayolEylemleri(LogicalKeyboardKey tus) => {for (final e in kisayollar().entries) if (e.value == tus) e.key};

/// İki eylem aynı tuşu paylaşabilir mi: yalnız "Kartı çevir" ile Bildim / Bilemedim.
bool _paylasir(String a, String b) {
  const cevap = {'bildim', 'bilemedim'};
  return (a == 'ac' && cevap.contains(b)) || (b == 'ac' && cevap.contains(a));
}

/// Eyleme tuş ata; tuş paylaşamayacağı bir eylemdeyse o eylem bu eylemin eski tuşunu alır.
void kisayolAta(String eylem, LogicalKeyboardKey tus) {
  final s = kisayollar(), eski = s[eylem]!;
  for (final e in s.entries.toList()) {
    if (e.key != eylem && e.value == tus && !_paylasir(eylem, e.key)) s[e.key] = eski;
  }
  s[eylem] = tus;
  _yaz(s);
}

void kisayollariSifirla() { try { DEPO.removeItem(KISAYOL_ANAHTARI); } catch (_) {} }

void _yaz(Map<String, LogicalKeyboardKey> s) {
  try { DEPO.setItem(KISAYOL_ANAHTARI, jsonEncode({for (final e in s.entries) e.key: e.value.keyId})); } catch (_) {}
}

/// Ekranda görünen tuş adı.
String tusAdi(LogicalKeyboardKey k) {
  if (k == LogicalKeyboardKey.space) return 'Boşluk';
  if (k == LogicalKeyboardKey.backspace) return '⌫';
  final a = k.keyLabel;
  if (a.trim().isEmpty) return k.debugName ?? '?';
  return a.length == 1 ? a.toUpperCase() : a;
}
