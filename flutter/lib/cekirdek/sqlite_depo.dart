/*
 * Telefonda ve bilgisayarda depo: SQLite, tablo storage(key, value).
 *
 * Android'de dosya, eski (React Native / expo-sqlite) uygulamanın kullandığı dosyanın KENDİSİ:
 * <uygulama dosyaları>/SQLite/ExpoSQLiteStorage. Yeni sürüm eskisinin üstüne kurulunca ilerleme, hesap, ayarlar
 * olduğu gibi kalır; taşıma gerekmez. Biçim de aynı (expo-sqlite: CREATE TABLE storage (key TEXT PRIMARY KEY, value TEXT)).
 * Windows'ta aynı biçimde, uygulamanın destek klasöründe.
 *
 * Açılışta bütün kayıtlar belleğe okunur (en çok birkaç MB). setItem belleği hemen değiştirir, diske yazma kuyruğa
 * girer ve kısa süre içinde tek işlemde (transaction) yazılır; uygulama arka plana geçerken yaz() hemen yazar.
 * Diske yazılamazsa hataDinle'ye haber verilir (kullanıcı uyarılır, ilerleme bellekte kalır).
 */
import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sq;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'deneme.dart';
import 'depo.dart';

class SqliteDepo implements Depo {
  final sq.Database _db;
  final Map<String, String> _m;
  final Map<String, String?> _bekleyen = {};   // anahtar → yeni değer (null: sil)
  Timer? _zaman;
  Future<void> _sira = Future.value();
  void Function(Object hata)? hataDinle;

  SqliteDepo._(this._db, this._m);

  static Future<String> dosyaYolu() async {
    final kok = await getApplicationSupportDirectory();   // Android: context.getFilesDir() (expo-sqlite ile aynı kök)
    return p.join(kok.path, DENEME ? 'SQLite-deneme' : 'SQLite', 'ExpoSQLiteStorage');
  }

  static Future<SqliteDepo> ac() async {
    final yol = await dosyaYolu();
    await Directory(p.dirname(yol)).create(recursive: true);
    final sq.DatabaseFactory fabrika;
    if (Platform.isWindows || Platform.isLinux) {
      ffi.sqfliteFfiInit();
      fabrika = ffi.databaseFactoryFfi;
    } else {
      fabrika = sq.databaseFactory;
    }
    final db = await fabrika.openDatabase(yol, options: sq.OpenDatabaseOptions(singleInstance: true));
    await db.execute('CREATE TABLE IF NOT EXISTS storage (key TEXT PRIMARY KEY NOT NULL, value TEXT);');
    final satirlar = await db.rawQuery('SELECT key, value FROM storage;');
    final m = <String, String>{};
    for (final r in satirlar) {
      final k = r['key'], v = r['value'];
      if (k is String && v is String) m[k] = v;
    }
    return SqliteDepo._(db, m);
  }

  @override
  String? getItem(String k) => _m[k];

  @override
  void setItem(String k, String v) {
    _m[k] = v;
    _bekleyen[k] = v;
    _planla();
  }

  @override
  void removeItem(String k) {
    _m.remove(k);
    _bekleyen[k] = null;
    _planla();
  }

  @override
  Iterable<String> get anahtarlar => _m.keys;

  void _planla() {
    _zaman ??= Timer(const Duration(milliseconds: 250), () { _zaman = null; yaz(); });
  }

  /// Bekleyen yazmaları hemen diske yazar (sırayla; önceki yazma bitince).
  Future<void> yaz() {
    _zaman?.cancel();
    _zaman = null;
    if (_bekleyen.isEmpty) return _sira;
    final is_ = Map<String, String?>.from(_bekleyen);
    _bekleyen.clear();
    _sira = _sira.then((_) async {
      try {
        await _db.transaction((tx) async {
          final b = tx.batch();
          is_.forEach((k, v) {
            if (v == null) {
              b.rawDelete('DELETE FROM storage WHERE key = ?;', [k]);
            } else {
              b.rawInsert('INSERT INTO storage (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;', [k, v]);
            }
          });
          await b.commit(noResult: true);
        });
      } catch (e) {
        // Yazılamayanlar bir sonraki yazmada yeniden denenir (daha yenisi gelmediyse).
        is_.forEach((k, v) { _bekleyen.putIfAbsent(k, () => v); });
        final f = hataDinle;
        if (f != null) f(e);
      }
    });
    return _sira;
  }
}
