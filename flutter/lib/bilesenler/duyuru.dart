// Alttaki kısa bildirim: duyur(metin, ms). Tek yer, kökte (DuyuruAlani, main.dart).
// Yenisi öncekinin yerine geçer. Yeri ekranın altından 22 px yukarı (telefonun alt boşluğu dahil).
import 'dart:async';

import 'package:flutter/widgets.dart';

import '../tema.dart';

class _Duyuru extends ChangeNotifier {
  String? metin;
  bool gorunur = false;
  Timer? zaman;
  void goster(String m, int ms) {
    zaman?.cancel();
    metin = m;
    gorunur = true;
    notifyListeners();
    zaman = Timer(Duration(milliseconds: ms), () { gorunur = false; notifyListeners(); });
  }
}

final _Duyuru _d = _Duyuru();

void duyur(String metin, [int ms = 2200]) => _d.goster(metin, ms);

class DuyuruAlani extends StatelessWidget {
  const DuyuruAlani({super.key});
  @override
  Widget build(BuildContext context) {
    final t = temaOf(context), alt = MediaQuery.paddingOf(context).bottom;
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: _d,
        builder: (context, _) {
          if (_d.metin == null) return const SizedBox.shrink();
          return Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(bottom: 22 + alt),
              child: AnimatedOpacity(
                opacity: _d.gorunur ? 1 : 0,
                duration: Duration(milliseconds: _d.gorunur ? 200 : 300),
                child: FractionallySizedBox(
                  widthFactor: 0.92,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
                      decoration: BoxDecoration(color: t.solid, borderRadius: BorderRadius.circular(20)),
                      child: Text(_d.metin!, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: t.onSolid)),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
