/*
 * Deneme modu: uygulama geliştirilirken ya da denenirken açıldığında kullanıcının verisine karışmasın. Bu modda
 *   - ayrı, boş bir depo kullanılır (SQLite-deneme; hesap yoktur, hiçbir şey eşitlenmez),
 *   - çalışma süresi sayılmaz (kopru/sure.dart), köprüye hiçbir şey yazılmaz (kopru/kopru.dart),
 *   - köşede DENEME şeridi görünür.
 * Kendiliğinden açılır: hata ayıklama derlemesi, derleme klasöründen (build\windows) açılan Windows sürümü, Claude
 * Code'un kabuğundan açılan uygulama. Kurulu sürümü denemek için elle:
 *   Windows: thousand.exe --deneme      Telefon: adb shell am start -n <paket>/.MainActivity --ez deneme true
 */
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Baştan açık: yalnız uygulamanın kendi main'i kapatabilir (otomatik testler gerçek köprüye yazamasın).
bool DENEME = true;

@visibleForTesting
bool denemeMi(List<String> args, {required bool yayin, required String exe, required Iterable<String> ortam}) =>
    args.contains('--deneme') || !yayin ||
    exe.replaceAll('/', r'\').toLowerCase().contains(r'\build\windows\') ||
    ortam.any((k) => k.toUpperCase().startsWith('CLAUDE_CODE') || k.toUpperCase() == 'CLAUDECODE');

void denemeBelirle(List<String> args) =>
    DENEME = denemeMi(args, yayin: kReleaseMode, exe: Platform.resolvedExecutable, ortam: Platform.environment.keys);
