// 러닝 탭 배경: 내 위치를 가운데 두고 비스듬히 내려다보는 3D 지도 (건물 높이 표시).
// - MapLibre GL JS + OpenFreeMap 'liberty' 스타일 (무료, 키 없음). 출처 표시는 지도 오른쪽 아래에 자동으로 붙는다.
//   (© OpenFreeMap © OpenMapTiles © OpenStreetMap contributors)
// - 카카오맵 JS는 기울이기(3D)를 지원하지 않아 러닝 탭만 이 지도를 쓴다.
// - 고른 거리의 코스를 OSM 도보 길찾기로 이은 추정 경로를 초록 선으로 그린다 (공식 코스 선 아님).
// - 내 위치 좌표는 이 지도 안에서만 쓰고 우리 서버·길찾기 서버로 보내지 않는다.
//   단, 지도 그림(타일)은 화면에 보이는 영역만큼 OpenFreeMap에서 받으므로 그 서버는 대략의 지역을 알 수 있다.
// - 테스트처럼 WebView가 없는 환경에서는 그리지 않는다.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../course_facts.dart';
import '../foot_route.dart';
import '../theme.dart';

/// WebView를 쓸 수 있는지 (flutter test 에서는 false)
final bool webMapsAvailable = !Platform.environment.containsKey('FLUTTER_TEST');

/// 올림픽공원 가운데 (지도 보기 위치·거리 판단용, 코스 좌표 아님)
const parkCenter = (lat: 37.5207, lng: 127.1214);

class RunMap3D extends StatefulWidget {
  const RunMap3D({super.key, required this.me, required this.courseId, this.trail = const []});

  /// 내 위치 (위도, 경도). 없으면 공원 가운데.
  final (double, double)? me;

  /// 경로를 그릴 코스 (coursePoints 에 있는 코스)
  final String? courseId;

  /// 걸어온 길 (위도, 경도) — 주황 선으로
  final List<(double, double)> trail;

  @override
  State<RunMap3D> createState() => _RunMap3DState();
}

class _RunMap3DState extends State<RunMap3D> {
  late final WebViewController _web;
  bool _ready = false;
  final _routes = <String, FootRoute?>{};

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(C.ground)
      ..addJavaScriptChannel('MapStatus', onMessageReceived: (m) {
        if (m.message == 'ready') {
          _ready = true;
          _sync();
        }
      })
      ..loadHtmlString(_html(), baseUrl: 'https://localhost');
    // 같은 위치로 다시 부를 때 카메라가 매번 튀지 않게 setMe 는 위치가 바뀔 때만 카메라를 옮긴다
  }

  @override
  void didUpdateWidget(RunMap3D old) {
    super.didUpdateWidget(old);
    if (old.me != widget.me || old.courseId != widget.courseId || old.trail.length != widget.trail.length) _sync();
  }

  Future<void> _sync() async {
    if (!_ready) return;
    final me = widget.me;
    await _web.runJavaScript('setMe(${me == null ? 'null' : '[${me.$2},${me.$1}]'})');
    await _web.runJavaScript('setTrail(${jsonEncode([for (final t in widget.trail) [t.$2, t.$1]])})');
    final id = widget.courseId;
    final pts = id == null ? null : coursePoints[id];
    if (id == null || pts == null || pts.isEmpty) {
      await _web.runJavaScript('setRoute(null)');
      return;
    }
    if (!_routes.containsKey(id)) _routes[id] = await fetchFootRoute(loopCoords(pts));
    if (!mounted || widget.courseId != id) return;
    await _web.runJavaScript('setRoute(${jsonEncode(_routes[id]?.coords)})');
  }

  String _html() => '''
<!doctype html>
<html><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<link rel="stylesheet" href="https://unpkg.com/maplibre-gl@4.7.1/dist/maplibre-gl.css">
<script src="https://unpkg.com/maplibre-gl@4.7.1/dist/maplibre-gl.js"></script>
<style>
html,body,#map{margin:0;padding:0;width:100%;height:100%;background:#F7F7F4;}
.me{position:relative;width:46px;height:46px;}
.me .halo{position:absolute;left:-17px;top:-17px;width:80px;height:80px;border-radius:40px;background:#0F6B4226;animation:pulse 2s ease-out infinite;}
.me .body{position:absolute;left:0;top:0;width:40px;height:40px;border-radius:20px;background:#0F3D2A;border:3px solid #fff;box-shadow:0 6px 12px #0005;display:flex;align-items:center;justify-content:center;}
.me .shadow{position:absolute;left:6px;top:40px;width:34px;height:10px;border-radius:50%;background:#0003;filter:blur(2px);}
@keyframes pulse{0%{transform:scale(.5);opacity:1}100%{transform:scale(1.2);opacity:0}}
.maplibregl-ctrl-attrib{font-size:10px;}
</style>
</head><body><div id="map"></div>
<script>
  var park = [${parkCenter.lng}, ${parkCenter.lat}];
  var map = new maplibregl.Map({
    container: 'map', style: 'https://tiles.openfreemap.org/styles/liberty',
    center: park, zoom: 15.2, pitch: 60, bearing: -25, maxPitch: 80, interactive: false, attributionControl: { compact: true }
  });
  var meMarker = null, route = null, me = null;
  function frame() {
    // 내 위치가 있으면 가운데, 없으면 공원 가운데. 코스가 있으면 코스까지 보이게.
    if (!map.loaded()) return;
    // 게임의 3인칭 시점처럼: 아주 가까이(줌 18.6), 거의 눕혀서(77도), 나는 화면 아래쪽 1/3에
    if (me) {
      var h = document.getElementById('map').clientHeight;
      map.easeTo({ center: me, zoom: 18.6, pitch: 77, bearing: -25, padding: { top: Math.round(h * 0.42), bottom: 0, left: 0, right: 0 }, duration: 1200 });
      return;
    }
    if (route) {
      var b = route.reduce(function (b, c) { return b.extend(c); }, new maplibregl.LngLatBounds(route[0], route[0]));
      map.fitBounds(b, { padding: { top: 120, bottom: 260, left: 30, right: 30 }, pitch: 55, bearing: -25, duration: 900 });
    }
  }
  window.setMe = function (p) {
    if (p && me && p[0] === me[0] && p[1] === me[1]) return;
    me = p;
    if (meMarker) { meMarker.remove(); meMarker = null; }
    if (p) {
      var el = document.createElement('div');
      el.className = 'me';
      // 걷는 사람 모양 (직접 그린 단순한 아이콘)
      el.innerHTML = '<div class="halo"></div><div class="shadow"></div><div class="body">'
        + '<svg width="24" height="24" viewBox="0 0 24 24" fill="#C8F24A"><circle cx="13.5" cy="4" r="2.2"/>'
        + '<path d="M10.2 8.3l2.6-1.1c.9-.4 2 .1 2.3 1l1 3 2.6 1.3-.8 1.5-3.2-1.6-.6-1.8-1.1 4.4 2.5 2.6V22h-1.8v-3.6l-2.6-2.6-.9 3.9L7.6 22l-1.7-.6 2.6-3.7 1.4-6.6-1.5.7V14H6.6v-3.9z"/></svg></div>';
      meMarker = new maplibregl.Marker({ element: el, pitchAlignment: 'viewport', rotationAlignment: 'viewport' }).setLngLat(p).addTo(map);
    }
    frame();
  };
  window.setRoute = function (coords) {
    route = coords && coords.length > 1 ? coords : null;
    var data = { type: 'Feature', geometry: { type: 'LineString', coordinates: route || [] } };
    if (map.getSource('route')) map.getSource('route').setData(data);
    else {
      map.addSource('route', { type: 'geojson', data: data });
      map.addLayer({ id: 'route-casing', type: 'line', source: 'route', paint: { 'line-color': '#ffffff', 'line-width': 10, 'line-opacity': 0.9 }, layout: { 'line-join': 'round', 'line-cap': 'round' } });
      map.addLayer({ id: 'route', type: 'line', source: 'route', paint: { 'line-color': '#0F6B42', 'line-width': 6 }, layout: { 'line-join': 'round', 'line-cap': 'round' } });
    }
    frame();
  };
  window.setTrail = function (coords) {
    var data = { type: 'Feature', geometry: { type: 'LineString', coordinates: coords && coords.length > 1 ? coords : [] } };
    if (map.getSource('trail')) { map.getSource('trail').setData(data); return; }
    map.addSource('trail', { type: 'geojson', data: data });
    map.addLayer({ id: 'trail', type: 'line', source: 'trail', paint: { 'line-color': '#F07A1A', 'line-width': 5, 'line-dasharray': [1.5, 1] }, layout: { 'line-join': 'round', 'line-cap': 'round' } });
  };
  map.on('load', function () {
    // 지명은 한국어 이름이 있으면 한국어로
    map.getStyle().layers.forEach(function (l) {
      if (l.type === 'symbol' && l.layout && l.layout['text-field']) {
        map.setLayoutProperty(l.id, 'text-field', ['coalesce', ['get', 'name:ko'], ['get', 'name']]);
      }
    });
    MapStatus.postMessage('ready');
  });
</script>
</body></html>''';

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Semantics(label: '내 위치 주변 3D 지도', child: WebViewWidget(controller: _web)),
  );
}
