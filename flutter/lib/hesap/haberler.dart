/*
 * Arkadaş haberleri (alttaki kısa bildirimle): görülmemiş arkadaşlık istekleri ve son 24 saatteki dürtmeler;
 * görülenler ox3000_istek_gor ve ox3000_durt_gor'da. Açılışta (Liste) ve kurtarma koduyla hesap geri gelince.
 */
import 'dart:async';
import 'dart:convert';

import '../bilesenler/duyuru.dart';
import '../cekirdek/cekirdek.dart';
import 'uygulama_hesabi.dart';

void haberler() {
  HESAP.dashboard().then(_goster, onError: (_) {});
}

void _goster(Map<String, dynamic>? d) {
  List oku(String k) { try { final v = jsonDecode(DEPO.getItem(k) ?? '[]'); return v is List ? v : []; } catch (_) { return []; } }
  void yaz(String k, Object v) { try { DEPO.setItem(k, jsonEncode(v)); } catch (_) {} }
  final gelen = (d?['incoming'] as List?) ?? const [], m = <String>[];
  final gorulen = oku('ox3000_istek_gor');
  final yeni = gelen.where((r) => !gorulen.contains(r['id'])).toList();
  if (yeni.isNotEmpty) {
    m.add('👥 ${yeni.length == 1 ? '${yeni[0]['nick']} sana arkadaşlık isteği gönderdi' : '${yeni.length} yeni arkadaşlık isteği'} — Arkadaşlar sayfasında.');
  }
  yaz('ox3000_istek_gor', gelen.map((r) => r['id']).toList());
  final dz = (d?['durtmeler'] as List?) ?? const [], dg = oku('ox3000_durt_gor'), kim = <Map>[];
  for (final x in dz.where((x) => !dg.contains(x['id']))) {
    if (!kim.any((y) => y['from'] == x['from'])) kim.add(x as Map);
  }
  if (kim.isNotEmpty) m.add('👉 ${kim[0]['nick']}${kim.length > 1 ? ' ve ${kim.length - 1} kişi daha' : ''} seni dürttü: Hadi çalış!');
  yaz('ox3000_durt_gor', dz.map((x) => x['id']).toList());
  for (var i = 0; i < m.length; i++) {
    final x = m[i];
    Timer(Duration(milliseconds: i * 4300), () => duyur(x, 4000));
  }
}
