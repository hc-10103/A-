// 카카오맵(실제 지도) ↔ 코스 개략도 전환.
//
// - 카카오맵은 올림픽공원 주변 실제 지도만 보여준다. 코스 경로 좌표는 아직 검증되지 않아
//   (shared/courses.json coordinates_status) 실제 지도 위에 코스 선을 그리지 않는다.
//   코스 경로는 '개략도'로 전환해서 본다.
// - 키: app/.env 의 KAKAO_JS_KEY (flutter run --dart-define-from-file=.env). 공개용 JavaScript 키이며
//   카카오 디벨로퍼스 > JavaScript 키 > JavaScript SDK 도메인에 _kakaoOrigin 이 등록돼 있어야 지도가 뜬다.
// - 키가 없으면(테스트 포함) 개략도만 보여준다.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models.dart';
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
      if (_real) _KakaoMap(dark: widget.tone == MapTone.dark, onFallback: () => setState(() => _real = false)) else schematic,
      Align(
        alignment: Alignment.topLeft,
        child: Padding(padding: widget.togglePadding, child: _Toggle(real: _real, onChanged: (v) => setState(() => _real = v))),
      ),
      if (_real)
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            child: Material(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(12),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Text(
                  '코스 좌표를 확인하기 전이라 실제 지도에는 코스 선을 그리지 않아요. 경로는 \'개략도\'에서 보세요.',
                  style: TextStyle(fontSize: 12, height: 1.35, color: C.body),
                ),
              ),
            ),
          ),
        ),
    ]);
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
  const _KakaoMap({required this.dark, required this.onFallback});
  final bool dark;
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
      ..addJavaScriptChannel('MapStatus', onMessageReceived: (m) => _set(m.message == 'ready' ? _Load.ready : _Load.failed))
      // baseUrl 이 카카오에 등록한 JavaScript SDK 도메인과 같아야 한다
      ..loadHtmlString(_html(), baseUrl: _kakaoOrigin);
    _timeout = Timer(const Duration(seconds: 12), () {
      if (_load == _Load.loading) _set(_Load.failed);
    });
  }

  void _set(_Load l) {
    if (!mounted) return;
    _timeout?.cancel();
    setState(() => _load = l);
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
<script src="https://dapi.kakao.com/v2/maps/sdk.js?appkey=$kakaoJsKey&autoload=false"
        onerror="MapStatus.postMessage('error')"></script>
</head><body><div id="map"></div>
<script>
  try {
    kakao.maps.load(function () {
      var center = new kakao.maps.LatLng(${_parkCenter.lat}, ${_parkCenter.lng});
      var map = new kakao.maps.Map(document.getElementById('map'), { center: center, level: 5 });
      kakao.maps.event.addListener(map, 'tilesloaded', function () { MapStatus.postMessage('ready'); });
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
          gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
        ),
      ),
      if (_load == _Load.loading) const Center(child: CircularProgressIndicator()),
      if (_load == _Load.failed)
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
