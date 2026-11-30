// 카카오맵(실제 지도) ↔ 코스 개략도 전환.
//
// - 공식 안내의 경유지 이름을 Kakao Maps JS Places 검색으로 좌표화해 번호 핀으로 표시한다.
//   검색결과가 없는 경유지는 생략한다. 핀은 장소 검색 대표점이며 공식 코스 경로 좌표가 아니다.
//   검증된 경로 좌표가 없으므로 핀을 선으로 잇지 않는다.
// - 키: app/.env 의 KAKAO_JS_KEY (flutter run --dart-define-from-file=.env). 공개용 JavaScript 키이며
//   카카오 디벨로퍼스 > JavaScript 키 > JavaScript SDK 도메인에 _kakaoOrigin 이 등록돼 있어야 지도가 뜬다.
// - 키가 없으면(테스트 포함) 개략도만 보여준다.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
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
    final schematic = CourseMap(
      course: widget.course,
      tone: widget.tone,
      badgeAlignment: Alignment.topRight,
      badgePadding: widget.badgePadding,
    );
    if (kakaoJsKey.isEmpty) return schematic;
    return Stack(fit: StackFit.expand, children: [
      if (_real)
        _KakaoMap(
          // 코스를 바꾸면 지도를 새로 만들어 그 코스의 핀을 찾는다
          key: ValueKey(widget.course.id),
          dark: widget.tone == MapTone.dark,
          waypoints: routeOf(widget.course).waypoints,
          onFallback: () => setState(() => _real = false),
        )
      else
        schematic,
      Align(
        alignment: Alignment.topLeft,
        child: Padding(padding: widget.togglePadding, child: _Toggle(real: _real, onChanged: (v) => setState(() => _real = v))),
      ),
    ]);
  }
}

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
      child: Stack(fit: StackFit.expand, children: [
        if (real)
          _KakaoMap(
            // 코스가 바뀌면 핀을 새로 찾는다
            key: ValueKey(widget.course.id),
            dark: false,
            background: true,
            waypoints: routeOf(widget.course).waypoints,
            onFallback: () => setState(() => _failed = true),
          )
        else
          Opacity(opacity: 0.55, child: CourseMap(course: widget.course, tone: MapTone.faint, labels: false, badge: false)),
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
      ]),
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
          child: Row(mainAxisSize: MainAxisSize.min, children: [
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
          ]),
        ),
      );
}

/// 카카오맵 JavaScript SDK를 WebView 안에서 띄운다.
class _KakaoMap extends StatefulWidget {
  const _KakaoMap({super.key, required this.dark, required this.waypoints, required this.onFallback, this.background = false});
  final bool dark;

  /// 배경용: 안내 문구·이름표·로딩/실패 카드 없이 번호 핀만, 실패하면 바로 개략도로
  final bool background;
  final List<String> waypoints;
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
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${pin['order']} $name', style: const TextStyle(fontFamily: kBold, fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          const Text(
            '핀은 장소 검색 위치예요. 실제로 걸을 수 있는 길은 카카오맵이 안내해요.',
            style: TextStyle(fontSize: 14, height: 1.4, color: C.body),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: C.ink, minimumSize: const Size.fromHeight(54), shape: const StadiumBorder()),
            onPressed: () {
              Navigator.pop(c);
              openWalkingRoute(name: name, lat: lat, lng: lng);
            },
            icon: const Icon(Icons.directions_walk),
            label: const Text('카카오맵에서 걸어서 길찾기', style: TextStyle(fontFamily: kBold, fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  String _html() => '''
<!doctype html>
<html><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<style>html,body,#map{margin:0;padding:0;width:100%;height:100%;}</style>
<script src="https://dapi.kakao.com/v2/maps/sdk.js?appkey=$kakaoJsKey&autoload=false&libraries=services"
        onerror="MapStatus.postMessage('error')"></script>
</head><body><div id="map"></div>
<script>
  var waypointNames = ${jsonEncode(widget.waypoints)};
  var background = ${widget.background};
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

      function searchNext(index) {
        if (index >= searches.length) {
          if (found > 0) map.setBounds(bounds);
          if (background) { MapStatus.postMessage('ready:' + found + '/' + waypointNames.length); return; }
          var pinNotice = document.createElement('div');
          pinNotice.style.cssText = 'position:absolute;left:12px;right:12px;bottom:28px;background:#ffffffed;color:#24342e;padding:8px 12px;border-radius:10px;font:12px/1.4 sans-serif;text-align:center;box-shadow:0 2px 8px #0002;z-index:10';
          pinNotice.textContent = waypointNames.length
            ? found + '/' + waypointNames.length + '개 경유지 · 핀을 누르면 걸어서 길찾기 · 핀은 장소 위치(경로 아님)'
            : '공식 안내에 개별 경유지가 없어 핀을 표시하지 않았어요';
          document.body.appendChild(pinNotice);
          MapStatus.postMessage('ready:' + found + '/' + waypointNames.length);
          return;
        }
        var item = searches[index];
        places.keywordSearch(item.query + ' 올림픽공원', function (results, status) {
          if (status === kakao.maps.services.Status.OK) {
            var hit = results.find(function (place) {
              var lat = Number(place.y), lng = Number(place.x);
              return lat >= parkBounds.minLat && lat <= parkBounds.maxLat && lng >= parkBounds.minLng && lng <= parkBounds.maxLng;
            });
            if (hit) {
              var position = new kakao.maps.LatLng(Number(hit.y), Number(hit.x));
              var orderLabel = item.orders.join('·');
              var displayName = item.names.join(' / ');
              if (background) {
                // 배경: 이름표 없이 번호 동그라미만
                new kakao.maps.CustomOverlay({
                  map: map,
                  position: position,
                  content: '<div style="min-width:22px;height:22px;padding:0 4px;box-sizing:border-box;border-radius:11px;background:#0F6B42;color:#fff;border:2px solid #fff;font:700 11px/18px sans-serif;text-align:center;box-shadow:0 1px 4px #0003">' + orderLabel + '</div>'
                });
                bounds.extend(position);
                found += item.orders.length;
                searchNext(index + 1);
                return;
              }
              var pin = JSON.stringify({ order: orderLabel, name: item.names[0], lat: Number(hit.y), lng: Number(hit.x) });
              var tap = function () { PinTap.postMessage(pin); };
              var marker = new kakao.maps.Marker({ map: map, position: position, title: orderLabel + ' ' + displayName, clickable: true });
              kakao.maps.event.addListener(marker, 'click', tap);
              var label = document.createElement('div');
              label.style.cssText = 'background:#183b31;color:#fff;border:2px solid #fff;border-radius:14px;padding:4px 8px;font:700 12px sans-serif;white-space:nowrap;box-shadow:0 2px 7px #0004;cursor:pointer';
              label.textContent = orderLabel + ' ' + displayName;
              label.onclick = tap;
              new kakao.maps.CustomOverlay({ map: map, position: position, yAnchor: 1.35, clickable: true, content: label });
              bounds.extend(position);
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
    return Stack(fit: StackFit.expand, children: [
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
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.map_outlined, color: C.muted, size: 32),
                  const SizedBox(height: 8),
                  const Text('카카오맵을 불러오지 못했어요', style: TextStyle(fontFamily: kBold, fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text(
                    '인터넷 연결이나 카카오 디벨로퍼스의 JavaScript SDK 도메인($_kakaoOrigin) 등록을 확인해 주세요.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, height: 1.4, color: C.body),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: widget.onFallback, child: const Text('개략도로 보기')),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}
