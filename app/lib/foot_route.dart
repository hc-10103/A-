// OSM 도보 길찾기(routing.openstreetmap.de, 공개 데모 서버)로 점들을 순서대로 이은 '추정 경로'.
// 보내는 값은 공원 안 장소 좌표뿐이다. 사용자 위치는 보내지 않는다.
import 'dart:convert';

import 'package:http/http.dart' as http;

class FootRoute {
  const FootRoute({required this.meters, required this.seconds, required this.coords});
  final double meters;
  final double seconds;

  /// [경도, 위도] 목록
  final List<List<double>> coords;

  Map<String, Object> toJson() => {'meters': meters, 'seconds': seconds, 'coords': coords};
}

/// coords: '경도,위도;경도,위도;…' 형식
Future<FootRoute?> fetchFootRoute(String coords, {http.Client? client}) async {
  if (!RegExp(r'^[0-9.,;]+$').hasMatch(coords)) return null;
  final c = client ?? http.Client();
  try {
    final res = await c
        .get(
          Uri.parse('https://routing.openstreetmap.de/routed-foot/route/v1/foot/$coords?overview=full&geometries=geojson'),
          headers: {'User-Agent': 'OLPARK-RUN-MVP/0.1 (student project)'},
        )
        .timeout(const Duration(seconds: 10));
    final d = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    if (d['code'] != 'Ok') return null;
    final r = (d['routes'] as List).first as Map<String, dynamic>;
    return FootRoute(
      meters: (r['distance'] as num).toDouble(),
      seconds: (r['duration'] as num).toDouble(),
      coords: [
        for (final p in (r['geometry'] as Map)['coordinates'] as List) [(p as List)[0] as double, p[1] as double],
      ],
    );
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}

/// 코스 점들을 한 바퀴(처음 점으로 돌아오게) 이은 좌표 문자열
String loopCoords(List<(double, double)> pts) => [...pts, pts.first].map((p) => '${p.$1.toStringAsFixed(6)},${p.$2.toStringAsFixed(6)}').join(';');
