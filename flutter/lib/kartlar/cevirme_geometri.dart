/*
 * Kart çevirmenin geometrisi — eski cevirmeGeometri.js'in (three.js'deki hesabın aynısı) birebir karşılığı.
 * test/cevirme_test.dart bunu JS sürümünün ürettiği noktalarla karşılaştırır.
 *
 * Kart W×H bir düzlem; basılan yerin karşı kenarı menteşe (sağa basınca sol kenar). 650 ms'de 180° döner, dönerken
 * serbest kenar kavislenir (bombe), sona doğru kart ilk yerine oturur, 90°'yi geçince arka yüz görünür.
 * Kamera: dikey görüş açısı 40°, kart düzlemi tuvale piksel piksel denk gelecek uzaklıkta; tuval kartın çevresine
 * PAD kadar taşar. Düzlem NX sütun × NY satıra bölünür; her üçgenin dokusu düz (afin) yayılır.
 * Kenar yumuşasın diye doku kartın çevresinde M piksel saydam pay taşır; pay da aynı eğriyi izler.
 * Derinlik: sütunlar uzaktan yakına sıralanıp çizilir.
 */
import 'dart:math' as math;
import 'dart:typed_data';

const int cevirmeSuresi = 650; // ms
const double PHI = 0.75, PAD = 64;
const int NX = 64, NY = 8;
const double PAY = 4;   // yakalanan yüzün çevresindeki saydam pay (px)

double yumusak(double x) {
  x = x.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

class CevirmeAyari {
  final double W, H, M, ox, oy;
  final int s;    // -1: sol kenar menteşe, 1: sağ
  final int ny;   // dikey bölme (testte 1: three.js'deki düzlemin aynısı)
  const CevirmeAyari({required this.W, required this.H, this.M = PAY, required this.s, required this.ox, required this.oy, this.ny = NY});
}

class CevirmeKaresi {
  final Float32List noktalar;   // x0, y0, x1, y1, …  ((NX+1)·(NY+1) nokta)
  final Uint16List sira;        // üçgen köşe sırası
  final bool arka;
  CevirmeKaresi(this.noktalar, this.sira, this.arka);
}

/// p: 0..1 (doğrusal zaman).
CevirmeKaresi cevirmeKaresi(CevirmeAyari G, double p) {
  final W = G.W, H = G.H, M = G.M, s = G.s, NY = G.ny;
  final ang = yumusak(p) * math.pi;
  final rec = yumusak((p - 0.5) / 0.5);
  final gx = s * W * (0.5 - rec);
  final phi = math.sin(p * math.pi) * PHI;
  final R = phi < 1e-4 ? 0.0 : W / phi;
  final a = s * ang, ca = math.cos(a), sa = math.sin(a);
  final CH = H + 2 * PAD, D = (CH / 2) / math.tan((20 * math.pi) / 180);
  final cx = G.ox + W / 2, cy = G.oy + H / 2;
  final noktalar = Float32List((NX + 1) * (NY + 1) * 2);
  final sutunZ = Float64List(NX);
  for (var j = 0; j <= NY; j++) {
    final y0 = H / 2 + M - ((H + 2 * M) * j) / NY;
    for (var i = 0; i <= NX; i++) {
      final x0 = -W / 2 - M + ((W + 2 * M) * i) / NX;
      var x1 = x0, z1 = 0.0;
      if (R != 0) {
        final th = (x0 / W) * phi;
        x1 = R * math.sin(th);
        z1 = R * math.cos(th) - R;
      }
      final xm = x1 - (s * W) / 2;
      final xw = xm * ca + z1 * sa + gx, zw = -xm * sa + z1 * ca;
      final f = D / (D - zw);
      final n = (j * (NX + 1) + i) * 2;
      noktalar[n] = cx + xw * f;
      noktalar[n + 1] = cy - y0 * f;
      if (i < NX) sutunZ[i] += zw;
      if (i > 0) sutunZ[i - 1] += zw;
    }
  }
  final sutunlar = List<int>.generate(NX, (i) => i)..sort((u, v) => sutunZ[u].compareTo(sutunZ[v]));
  final sira = Uint16List(NX * NY * 6);
  var n = 0;
  for (var c = 0; c < NX; c++) {
    final i = sutunlar[c];
    for (var j = 0; j < NY; j++) {
      final a0 = j * (NX + 1) + i, b0 = a0 + 1, a1 = a0 + NX + 1, b1 = a1 + 1;
      sira[n++] = a0; sira[n++] = b0; sira[n++] = a1;
      sira[n++] = b0; sira[n++] = b1; sira[n++] = a1;
    }
  }
  return CevirmeKaresi(noktalar, sira, ang >= math.pi / 2);
}

/// Doku koordinatları (resmin pikselinde). Arka yüz yatayda aynalanır (yoksa 180° dönünce yazı ters görünürdü).
Float32List dokuNoktalari(double genislik, double yukseklik, bool arka, [int ny = NY]) {
  final out = Float32List((NX + 1) * (ny + 1) * 2);
  for (var j = 0; j <= ny; j++) {
    for (var i = 0; i <= NX; i++) {
      final u = i / NX, n = (j * (NX + 1) + i) * 2;
      out[n] = (arka ? 1 - u : u) * genislik;
      out[n + 1] = (j / ny) * yukseklik;
    }
  }
  return out;
}
