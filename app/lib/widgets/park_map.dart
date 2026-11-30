// 카카오맵(실제 지도) ↔ 코스 개략도 전환.
//
// - 공식 안내의 경유지 이름을 Kakao Maps JS Places 검색으로 좌표화해 번호 핀으로 표시한다.
//   검색결과가 없는 경유지는 생략한다. 핀은 장소 검색 대표점이며 공식 코스 경로 좌표가 아니다.
//   핀을 직선으로 잇지 않는다. 대신 핀을 공식 순서대로 OSM 도보 길찾기(routing.openstreetmap.de)에 넘겨
//   실제 산책로를 따라가는 '추정 경로'를 그리고, 추정 거리와 공식 거리를 함께 보여준다 (공식 코스 선 아님).
// - 키: app/.env 의 KAKAO_JS_KEY (flutter run --dart-define-from-file=.env). 공개용 JavaScript 키이며
//   카카오 디벨로퍼스 > JavaScript 키 > JavaScript SDK 도메인에 _kakaoOrigin 이 등록돼 있어야 지도가 뜬다.
// - 키가 없으면(테스트 포함) 개략도만 보여준다.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'package:webview_flutter/webview_flutter.dart';

import '../models.dart';
import '../course_route.dart';
import '../theme.dart';
import 'course_map.dart';

const kakaoJsKey = String.fromEnvironment('KAKAO_JS_KEY');

/// WebView 페이지의 출처. 카카오 콘솔의 JavaScript SDK 도메인과 정확히 같아야 한다 (팀 등록값: localhost:5173)
const _kakaoOrigin = 'http://localhost:5173';

/// 지도 화면을 처음 열 때의 중심: 올림픽공원 (지도 보기 위치일 뿐, 코스 좌표 아님)
const _parkCenter = (lat: 37.5207, lng: 127.1214);

class ParkMapView extends StatefulWidget {
  const ParkMapView({
    super.key,
    required this.course,
    this.tone = MapTone.light,
    this.togglePadding = const EdgeInsets.all(12),
    this.badgePadding = const EdgeInsets.all(12),
  });

  final Course course;
  final MapTone tone;

  /// 지도/개략도 전환 버튼 위치 (왼쪽 위 기준)
  final EdgeInsets togglePadding;
  final EdgeInsets badgePadding;

  @override
  State<ParkMapView> createState() => _ParkMapViewState();
}

class _ParkMapViewState extends State<ParkMapView> {
  bool _real = kakaoJsKey.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final schematic = CourseMap(course: widget.course, tone: widget.tone, badgeAlignment: Alignment.topRight, badgePadding: widget.badgePadding);
    if (kakaoJsKey.isEmpty) return schematic;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_real)
          _KakaoMap(
            // 코스를 바꾸면 지도를 새로 만들어 그 코스의 핀을 찾는다
            key: ValueKey(widget.course.id),
            dark: widget.tone == MapTone.dark,
            officialKm: widget.course.distanceKm,
            waypoints: routeOf(widget.course).waypoints,
            anchors: courseLoopAnchors[widget.course.id] ?? const [],
            onFallback: () => setState(() => _real = false),
          )
        else
          schematic,
        Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: widget.togglePadding,
            child: _Toggle(real: _real, onChanged: (v) => setState(() => _real = v)),
          ),
        ),
      ],
    );
  }
}

/// 경유지 이름이 없는 순환 코스의 기준점 (경도, 위도).
/// KSPO 공식 산책·조깅 코스 안내의 코스 지도 그림(분홍 선)을 보고, 그 선이 지나는 OSM 길 위에 고른 점이다.
/// 앱은 이 점들을 순서대로 OSM 도보 길찾기로 이어 '추정 경로'로 보여준다. 공식 좌표가 아니다.
/// 토성의 길: 공식 코스 지도 그림이 아직 없어(사이트 미게시) 몽촌토성 규모(남북 약 730m·동서 약 540m)와
/// 공식 설명 '몽촌토성 순환로'에 맞는 OSM 둘레 길 위에 고른 점이다. OSM 기준 약 2.46km (공식 2.21km).
const courseLoopAnchors = <String, List<(double, double)>>{
  'earthen-wall-road': [
    (127.121545, 37.523829),
    (127.122778, 37.523063),
    (127.123703, 37.522035),
    (127.124217, 37.520975),
    (127.121709, 37.518364),
    (127.120722, 37.516896),
    (127.119386, 37.517467),
    (127.118770, 37.519343),
    (127.118091, 37.520647),
    (127.118667, 37.522117),
    (127.120106, 37.523225),
  ],
  'youth-road': [
    (127.117416, 37.521208),
    (127.117416, 37.522990),
    (127.118843, 37.524144),
    (127.121750, 37.525245),
    (127.123600, 37.525245),
    (127.125714, 37.524354),
    (127.127168, 37.522886),
    (127.127036, 37.520159),
    (127.126507, 37.518061),
    (127.124393, 37.517432),
    (127.122014, 37.517275),
    (127.119900, 37.516226),
    (127.117786, 37.516908),
    (127.116861, 37.518795),
  ],
};

/// 카카오맵 앱이 있으면 앱의 도보 길찾기로, 없으면 카카오맵 웹 길찾기로 연다.
/// 출발지는 지정하지 않아 카카오맵이 현재 위치에서 시작한다 (앱이 위치를 넘기지 않음).
Future<void> openWalkingRoute({required String name, required double lat, required double lng}) async {
  final app = Uri.parse('kakaomap://route?ep=$lat,$lng&by=FOOT');
  try {
    if (await launchUrl(app, mode: LaunchMode.externalNonBrowserApplication)) return;
  } catch (_) {}
  await launchUrl(Uri.parse('https://map.kakao.com/link/to/${Uri.encodeComponent(name)},$lat,$lng'), mode: LaunchMode.externalApplication);
}

/// 러닝 탭(홈) 배경용 흐린 지도: 카카오맵 + 경유지 번호 핀만, 손으로 조작하지 않음.
/// 키가 없거나 지도를 못 불러오면 개략도를 흐리게 보여준다.
class ParkMapBackground extends StatefulWidget {
  const ParkMapBackground({super.key, required this.course});
  final Course course;

  @override
  State<ParkMapBackground> createState() => _ParkMapBackgroundState();
}

class _ParkMapBackgroundState extends State<ParkMapBackground> {
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    final real = kakaoJsKey.isNotEmpty && !_failed;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (real)
            _KakaoMap(
              // 코스가 바뀌면 핀을 새로 찾는다
              key: ValueKey(widget.course.id),
              dark: false,
              background: true,
              officialKm: widget.course.distanceKm,
              waypoints: routeOf(widget.course).waypoints,
              anchors: courseLoopAnchors[widget.course.id] ?? const [],
              onFallback: () => setState(() => _failed = true),
            )
          else
            Opacity(
              opacity: 0.55,
              child: CourseMap(course: widget.course, tone: MapTone.faint, labels: false, badge: false),
            ),
          // 위쪽은 화면 바탕색으로 서서히 덮어 카드·글자가 잘 읽히게
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                // 위(카드 쪽)와 아래(시작 버튼 쪽)는 진하게 덮고 가운데만 지도가 비친다
                stops: [0, 0.3, 0.55, 0.85],
                colors: [C.ground, Color(0x8CF7F7F4), Color(0x8CF7F7F4), Color(0xF2F7F7F4)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.real, required this.onChanged});
  final bool real;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 3,
    shadowColor: const Color(0x33111613),
    borderRadius: BorderRadius.circular(99),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (v, label) in const [(true, '지도'), (false, '개략도')])
            Semantics(
              button: true,
              selected: real == v,
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  // alignment 를 주면 남는 높이를 다 차지하므로 패딩으로만 크기를 정한다
                  constraints: const BoxConstraints(minWidth: 64),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(color: real == v ? C.ink : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: kBold, fontSize: 14, fontWeight: FontWeight.w700, color: real == v ? Colors.white : C.ink),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// 카카오맵 JavaScript SDK를 WebView 안에서 띄운다.
class _KakaoMap extends StatefulWidget {
  const _KakaoMap({
    super.key,
    required this.dark,
    required this.waypoints,
    required this.officialKm,
    required this.onFallback,
    this.background = false,
    this.anchors = const [],
  });
  final bool dark;

  /// 공식 코스 거리 (추정 경로 거리와 나란히 보여준다)
  final double officialKm;

  /// 배경용: 안내 문구·이름표·로딩/실패 카드 없이 번호 핀만, 실패하면 바로 개략도로
  final bool background;
  final List<String> waypoints;

  /// 경유지 이름이 없는 순환 코스: 기준점(경도, 위도)을 따라 한 바퀴 (courseLoopAnchors)
  final List<(double, double)> anchors;
  final VoidCallback onFallback;

  @override
  State<_KakaoMap> createState() => _KakaoMapState();
}

enum _Load { loading, ready, failed }

class _KakaoMapState extends State<_KakaoMap> {
  late final WebViewController _web;
  _Load _load = _Load.loading;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(widget.dark ? C.brand : C.ground)
      // 핀을 누르면 그 장소까지 카카오맵 도보 길찾기를 열 수 있게
      // 경로 계산은 앱(Dart)에서: WebView 안 fetch 는 CORS 로 막힐 수 있다
      ..addJavaScriptChannel('RouteReq', onMessageReceived: (m) => _route(m.message))
      ..addJavaScriptChannel('PinTap', onMessageReceived: (m) => _onPinTap(m.message))
      ..addJavaScriptChannel('MapStatus', onMessageReceived: (m) => _set(m.message.startsWith('ready:') ? _Load.ready : _Load.failed))
      // baseUrl 이 카카오에 등록한 JavaScript SDK 도메인과 같아야 한다
      ..loadHtmlString(_html(), baseUrl: _kakaoOrigin);
    _timeout = Timer(const Duration(seconds: 25), () {
      if (_load == _Load.loading) _set(_Load.failed);
    });
  }

  void _set(_Load l) {
    if (!mounted) return;
    _timeout?.cancel();
    setState(() => _load = l);
    // 배경 지도는 실패 카드를 띄우지 않고 바로 개략도로
    if (l == _Load.failed && widget.background) widget.onFallback();
  }

  /// 핀 좌표(공식 순서)를 OSM 도보 길찾기에 넘겨 실제 산책로를 따라가는 추정 경로를 받는다.
  /// 보내는 것은 공원 안 장소 좌표뿐이고 사용자 위치는 보내지 않는다.
  Future<void> _route(String coords) async {
    if (!RegExp(r'^[0-9.,;]+$').hasMatch(coords)) return;
    Object? result;
    try {
      final res = await http
          .get(
            Uri.parse('https://routing.openstreetmap.de/routed-foot/route/v1/foot/$coords?overview=full&geometries=geojson'),
            headers: {'User-Agent': 'OLPARK-RUN-MVP/0.1 (student project)'},
          )
          .timeout(const Duration(seconds: 10));
      final d = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final r = (d['routes'] as List).first as Map<String, dynamic>;
      if (d['code'] == 'Ok') {
        result = {
          'meters': r['distance'],
          'seconds': r['duration'],
          'coords': (r['geometry'] as Map)['coordinates'],
          'legs': [
            for (final leg in r['legs'] as List) {'m': (leg as Map)['distance'], 's': leg['duration']},
          ],
        };
      }
    } catch (_) {}
    if (!mounted) return;
    await _web.runJavaScript('window.onRoute(${jsonEncode(result)})');
  }

  void _onPinTap(String message) {
    if (!mounted || widget.background) return;
    final Map<String, dynamic> pin;
    try {
      pin = jsonDecode(message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final name = '${pin['name']}';
    final lat = (pin['lat'] as num).toDouble();
    final lng = (pin['lng'] as num).toDouble();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${pin['order']} $name',
              style: const TextStyle(fontFamily: kBold, fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text('핀은 장소 검색 위치예요. 실제로 걸을 수 있는 길은 카카오맵이 안내해요.', style: TextStyle(fontSize: 14, height: 1.4, color: C.body)),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: C.ink, minimumSize: const Size.fromHeight(54), shape: const StadiumBorder()),
              onPressed: () {
                Navigator.pop(c);
                openWalkingRoute(name: name, lat: lat, lng: lng);
              },
              icon: const Icon(Icons.directions_walk),
              label: const Text(
                '카카오맵에서 걸어서 길찾기',
                style: TextStyle(fontFamily: kBold, fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  String _html() =>
      '''
<!doctype html>
<html><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<style>html,body,#map{margin:0;padding:0;width:100%;height:100%;}
/* 바탕 지도를 연하게: 경로·번호가 먼저 보이게 (경로·번호는 img 가 아니라 영향 없음) */
#map img{filter:saturate(.4) brightness(1.08) contrast(.85);}</style>
<script src="https://dapi.kakao.com/v2/maps/sdk.js?appkey=$kakaoJsKey&autoload=false&libraries=services"
        onerror="MapStatus.postMessage('error')"></script>
</head><body><div id="map"></div>
<script>
  var waypointNames = ${jsonEncode(widget.waypoints)};
  var background = ${widget.background};
  var officialKm = '${widget.officialKm.toStringAsFixed(2)}';
  var routeAnchors = ${jsonEncode([
        for (final a in widget.anchors) [a.$1, a.$2],
      ])};
  var searchAliases = {
    '몽촌토성 중심': '몽촌토성',
    '몽촌토성 순환': '몽촌토성 산책로',
    '움집터전시관': '백제집자리전시관'
  };
  var parkBounds = { minLat: 37.514, maxLat: 37.529, minLng: 127.112, maxLng: 127.133 };

  try {
    kakao.maps.load(function () {
      var center = new kakao.maps.LatLng(${_parkCenter.lat}, ${_parkCenter.lng});
      var map = new kakao.maps.Map(document.getElementById('map'), { center: center, level: 5 });
      var places = new kakao.maps.services.Places();
      var bounds = new kakao.maps.LatLngBounds();
      var found = 0;
      var groups = {};
      waypointNames.forEach(function (name, index) {
        var key = searchAliases[name] || name;
        if (!groups[key]) groups[key] = { query: key, names: [], orders: [] };
        if (groups[key].names.indexOf(name) < 0) groups[key].names.push(name);
        groups[key].orders.push(index + 1);
      });
      var searches = Object.keys(groups).map(function (key) { return groups[key]; });

      var points = {};
      var routeDone = null;
      var lastFit = null;
      // 숨은 탭에서 만들어지면 지도 크기가 0이라 최대 확대가 된다 → 보이게 될 때(크기 변경) 다시 맞춘다
      function refit() {
        if (!lastFit) return;
        var el = document.getElementById('map');
        if (el.clientHeight < 80 || el.clientWidth < 80) return;
        map.relayout();
        map.setBounds(lastFit, background ? 24 : 64, 20, background ? 24 : 56, 20);
      }
      window.addEventListener('resize', refit);
      window.onRoute = function (d) { if (routeDone) routeDone(d); };

      function notice(text) {
        if (background) return;
        var box = document.createElement('div');
        box.style.cssText = 'position:absolute;left:50%;transform:translateX(-50%);bottom:26px;max-width:calc(100% - 24px);box-sizing:border-box;background:#fffffff2;color:#111613;padding:6px 12px;border-radius:999px;font:600 12px/1.35 sans-serif;text-align:center;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;box-shadow:0 2px 8px #0002;z-index:10';
        box.textContent = text;
        document.body.appendChild(box);
      }

      function done(text) {
        notice(text);
        MapStatus.postMessage('ready:' + found + '/' + waypointNames.length);
      }

      // 핀을 공식 순서대로 놓고, OSM 도보 길찾기로 실제 산책로를 따라가는 추정 경로를 그린다.
      // 직선으로 잇지 않는다. 공식 코스 선이 아니므로 '추정'과 거리를 함께 표시한다.
      function finish() {
        if (found > 0) { lastFit = bounds; refit(); }
        if (routeAnchors.length) { loopRoute(); return; }
        if (!waypointNames.length) { done('공식 안내에 개별 경유지가 없어 핀을 표시하지 않았어요'); return; }
        var ordered = [];
        for (var i = 1; i <= waypointNames.length; i++) {
          var p = points[i];
          if (!p) continue;
          var last = ordered[ordered.length - 1];
          if (!last || !last.equals(p)) ordered.push(p);
        }
        var pinsText = found + '/' + waypointNames.length + '개 경유지';
        if (ordered.length < 2) { done(pinsText + ' · 핀을 누르면 걸어서 길찾기'); return; }
        var coords = ordered.map(function (p) { return p.getLng().toFixed(6) + ',' + p.getLat().toFixed(6); }).join(';');
        routeDone = function (d) {
          if (!d) { done(pinsText + ' · 추정 경로를 계산하지 못했어요 · 핀을 누르면 길찾기'); return; }
          drawRoute(d);
          done('도보 약 ' + Math.round(d.seconds / 60) + '분 · ' + (d.meters / 1000).toFixed(1) + 'km 추정 · 번호를 눌러 길찾기');
        };
        RouteReq.postMessage(coords);
      }

      // 경유지 대신 공식 코스 지도 그림을 따라 고른 기준점으로 한 바퀴 (OSM 길을 따라감)
      function loopRoute() {
        var pts = routeAnchors.concat([routeAnchors[0]]);
        var coords = pts.map(function (a) { return a[0].toFixed(6) + ',' + a[1].toFixed(6); }).join(';');
        routeDone = function (d) {
          if (!d) { done('추정 경로를 계산하지 못했어요'); return; }
          drawRoute(d);
          var s = d.coords[0];
          addStart(new kakao.maps.LatLng(s[1], s[0]));
          done('한 바퀴 도보 약 ' + Math.round(d.seconds / 60) + '분 · ' + (d.meters / 1000).toFixed(1) + 'km 추정 (공식 ' + officialKm + 'km)');
        };
        RouteReq.postMessage(coords);
      }

      function addStart(position) {
        var el = document.createElement('div');
        el.style.cssText = background
          ? 'width:14px;height:14px;border-radius:7px;background:#0F3D2A;border:2.5px solid #fff;box-shadow:0 1px 4px #0004'
          : 'background:#111613;color:#fff;border:2px solid #fff;border-radius:8px;padding:3px 8px;font:700 11px sans-serif;white-space:nowrap;box-shadow:0 2px 6px #0003';
        if (!background) el.textContent = '출발·도착';
        new kakao.maps.CustomOverlay({ map: map, position: position, zIndex: 3, content: el });
      }

      // 핀: 번호 동그라미 + 옆에 이름표 (배경에서는 번호만). 출발 지점은 진한 이름표.
      function addPin(position, item) {
        var orderLabel = item.orders.join('·');
        var last = waypointNames.length;
        var isStart = item.orders.indexOf(1) >= 0;
        var isEnd = item.orders.indexOf(last) >= 0;
        var el = document.createElement('div');
        el.style.cssText = 'display:flex;align-items:center;gap:4px;transform:translateX(-14px);cursor:pointer';
        var dot = document.createElement('div');
        dot.style.cssText = 'min-width:28px;height:28px;padding:0 6px;box-sizing:border-box;border-radius:14px;background:#0F3D2A;color:#fff;border:2.5px solid #fff;font:700 13px/23px sans-serif;text-align:center;box-shadow:0 2px 6px #0004';
        dot.textContent = orderLabel;
        el.appendChild(dot);
        if (!background) {
          // 이름은 아래 경유지 목록에 있으니 지도에는 출발점 표시만
          if (isStart || isEnd) {
            var tag = document.createElement('div');
            tag.style.cssText = 'background:#111613;color:#fff;border-radius:8px;padding:3px 7px;font:700 11px sans-serif;white-space:nowrap;box-shadow:0 2px 6px #0003';
            tag.textContent = isStart && isEnd ? '출발·도착' : isStart ? '출발' : '도착';
            el.appendChild(tag);
          }
          var pin = JSON.stringify({ order: orderLabel, name: item.names[0], lat: position.getLat(), lng: position.getLng() });
          el.onclick = function () { PinTap.postMessage(pin); };
        }
        new kakao.maps.CustomOverlay({ map: map, position: position, xAnchor: 0, yAnchor: 0.5, zIndex: 3, clickable: !background, content: el });
      }

      function drawRoute(d) {
        var path = d.coords.map(function (c) { return new kakao.maps.LatLng(c[1], c[0]); });
        // 흰 테두리 + 코스 초록 선
        new kakao.maps.Polyline({ map: map, path: path, strokeWeight: background ? 7 : 10, strokeColor: '#FFFFFF', strokeOpacity: 0.9, zIndex: 1 });
        new kakao.maps.Polyline({ map: map, path: path, strokeWeight: background ? 4 : 6, strokeColor: '#0F6B42', strokeOpacity: background ? 0.75 : 0.95, zIndex: 2 });
        if (!background) {
          var credit = document.createElement('div');
          credit.style.cssText = 'position:absolute;right:6px;bottom:6px;font:10px sans-serif;color:#444;background:#ffffffcc;padding:1px 4px;border-radius:4px;z-index:10';
          credit.textContent = '경로 © OpenStreetMap';
          document.body.appendChild(credit);
        }
        // 경로 전체가 꽉 차게 확대 (위: 지도/개략도 버튼, 아래: 안내 문구 자리)
        var fit = new kakao.maps.LatLngBounds();
        path.forEach(function (p) { fit.extend(p); });
        lastFit = fit;
        refit();
      }

      function searchNext(index) {
        if (index >= searches.length) { finish(); return; }
        var item = searches[index];
        places.keywordSearch(item.query + ' 올림픽공원', function (results, status) {
          if (status === kakao.maps.services.Status.OK) {
            var hit = results.find(function (place) {
              var lat = Number(place.y), lng = Number(place.x);
              return lat >= parkBounds.minLat && lat <= parkBounds.maxLat && lng >= parkBounds.minLng && lng <= parkBounds.maxLng;
            });
            if (hit) {
              var position = new kakao.maps.LatLng(Number(hit.y), Number(hit.x));
              addPin(position, item);
              bounds.extend(position);
              item.orders.forEach(function (o) { points[o] = position; });
              found += item.orders.length;
            }
          }
          searchNext(index + 1);
        }, { location: center });
      }

      kakao.maps.event.addListener(map, 'tilesloaded', function () {
        if (searches.length === 0) MapStatus.postMessage('ready:0/0');
      });
      searchNext(0);
    });
  } catch (e) { MapStatus.postMessage('error'); }
</script>
</body></html>''';

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          label: '올림픽공원 주변 카카오맵',
          child: WebViewWidget(
            controller: _web,
            // 지도 안에서는 끌기·확대가 지도로 가게 (러닝 화면의 좌우 넘김보다 우선)
            gestureRecognizers: widget.background ? const {} : {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
          ),
        ),
        if (_load == _Load.loading && !widget.background) const Center(child: CircularProgressIndicator()),
        if (_load == _Load.failed && !widget.background)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.map_outlined, color: C.muted, size: 32),
                      const SizedBox(height: 8),
                      const Text(
                        '카카오맵을 불러오지 못했어요',
                        style: TextStyle(fontFamily: kBold, fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '인터넷 연결이나 카카오 디벨로퍼스의 JavaScript SDK 도메인($_kakaoOrigin) 등록을 확인해 주세요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, height: 1.4, color: C.body),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: widget.onFallback, child: const Text('개략도로 보기')),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
