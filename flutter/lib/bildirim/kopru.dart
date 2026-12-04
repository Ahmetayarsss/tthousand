/*
 * Android'deki bildirim kodunun (android/…/expo/modules/bildirim: Bildirimler, ArkadasWorker, HatirlatmaWorker)
 * köprüsü: MethodChannel "thousand/bildirim" (MainActivity.kt). Windows'ta yok (null).
 */
import 'dart:io';

import 'package:flutter/services.dart';

import '../hesap/hesap.dart';

const _kanal = MethodChannel('thousand/bildirim');

class AndroidBildirim implements BildirimKoprusu {
  Map<String, dynamic> _harita(Object? r) => r is Map ? r.map((k, v) => MapEntry(k.toString(), v)) : <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> configure(Map<String, dynamic> o) async => _harita(await _kanal.invokeMethod('configure', o));
  @override
  Future<void> disable() => _kanal.invokeMethod('disable');
  @override
  Future<Map<String, dynamic>> planla(List<Map<String, dynamic>> items) async => _harita(await _kanal.invokeMethod('planla', items));
  @override
  Future<void> seen(String son) => _kanal.invokeMethod('seen', son);
  @override
  Future<String?> permission() async => _harita(await _kanal.invokeMethod('permission'))['display'] as String?;
  @override
  Future<String?> requestPermission() async => _harita(await _kanal.invokeMethod('requestPermission'))['display'] as String?;
  @override
  Future<void> openSettings() => _kanal.invokeMethod('openSettings');
  @override
  Future<Map<String, dynamic>> cihaz() async => _harita(await _kanal.invokeMethod('cihaz'));
  @override
  Future<String> otomatikBaslatma() async => (_harita(await _kanal.invokeMethod('otomatikBaslatma'))['acildi'] ?? '').toString();

  /// Bildirime dokunarak açıldıysa hedef sayfa ("index.html", "kartlar.html?exam=1" …). Bir kez verir.
  Future<String?> launchTarget() async {
    try { return _harita(await _kanal.invokeMethod('launchTarget'))['sayfa'] as String?; } catch (_) { return null; }
  }
}

final AndroidBildirim? BILDIRIM = Platform.isAndroid ? AndroidBildirim() : null;
