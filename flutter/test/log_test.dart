// log.dart testleri (tests/log.test.js'in karşılığı): olaylar toplu ve ertelenmiş yazılır, arka planda kaybolmaz.
// Fark: eski sürümde her sayfa açılışı kendiliğinden bir "sayfa" olayı ekliyordu; Flutter'da tek uygulama olduğu için yok.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:thousand/cekirdek/depo.dart';
import 'package:thousand/cekirdek/log.dart';

class SayanDepo extends BellekDepo {
  int yazim = 0;
  SayanDepo(Map<String, String> m) : super(m);
  @override
  void setItem(String k, String v) { if (k == OxLog.KEY) yazim++; super.setItem(k, v); }
}

/// Bir açılış: ls paylaşılan depo içeriği, zamanlayıcı elle ilerletilir.
class Acilis {
  final SayanDepo depo;
  final Map<int, void Function()> bekleyen = {};
  var _no = 0;
  late final OxLog L;
  Acilis(Map<String, String> ls) : depo = SayanDepo(ls) {
    L = OxLog(depo, zamanla: (f, _) { bekleyen[++_no] = f; return _no; }, iptal: (i) => bekleyen.remove(i));
  }
  void zamanGecsin() { final b = List.of(bekleyen.values); bekleyen.clear(); for (final f in b) { f(); } }
}

List<dynamic> kayit(Map<String, String> ls) => jsonDecode(ls[OxLog.KEY] ?? '[]') as List;

void main() {
  test('olaylar toplu yazılır; sonraki açılış hepsini görür; arka plana geçince yazılır', () {
    final ls = <String, String>{};
    final s = Acilis(ls);
    for (var i = 0; i < 50; i++) { s.L.add('cevap', {'i': i}); }
    expect(s.depo.yazim, 0, reason: 'olaylar hemen yazılmaz');
    expect(ls.containsKey(OxLog.KEY), false);
    expect([s.L.count(), s.L.events().length, s.L.sira()], [50, 50, 50], reason: 'bellekte görünür');
    s.zamanGecsin();
    expect(s.depo.yazim, 1, reason: 'bekleme bitince tek seferde yazılır');
    expect(kayit(ls).length, 50);
    expect(ls[OxLog.SEQK], '50');
    s.zamanGecsin();
    expect(s.depo.yazim, 1, reason: 'yeni olay yoksa tekrar yazılmaz');

    s.L.add('cevap', {'i': 'son'});
    s.L.yaz();   // arka plana geçiş / kapanış (main.dart → hepsiniYaz)
    expect(kayit(ls).length, 51);
    expect((kayit(ls)[50] as List)[2]['i'], 'son');
    final s2 = Acilis(ls);
    expect([s2.L.count(), s2.L.sira()], [51, 51], reason: 'sonraki açılış önceki olayları görür, sıra sürer');
  });

  test("size() bekleyenleri önce yazar (Ayarlar'daki KB doğru)", () {
    final ls = <String, String>{};
    final s = Acilis(ls);
    s.L.add('cevap', {});
    expect(s.L.size(), greaterThan(0));
    expect(kayit(ls).length, 1);
  });

  test('yerAc en eski yarıyı siler ve hemen yazar; bekleyen yazım eski hali geri yazmaz', () {
    final ls = <String, String>{};
    final s = Acilis(ls);
    for (var i = 0; i < 9; i++) { s.L.add('cevap', {'i': i}); }
    s.L.yerAc();
    expect([kayit(ls).length, s.L.count()], [4, 4]);
    s.zamanGecsin();
    expect(kayit(ls).length, 4);
  });

  test('en fazla 5000 olay tutulur, sıra numarası saymaya devam eder', () {
    final ls = <String, String>{};
    final s = Acilis(ls);
    for (var i = 0; i < 5100; i++) { s.L.add('cevap', {'i': i}); }
    s.zamanGecsin();
    expect([kayit(ls).length, s.L.sira()], [5000, 5100]);
  });
}
