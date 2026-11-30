// 여러 안드로이드 화면 크기·글자 크기에서 화면이 넘치지 않는지 (RenderFlex overflow 등) 확인한다.
// 데이터는 백엔드 시연 모드 응답을 그대로 저장한 것 (test/fixtures).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:olpark_run/api.dart';
import 'package:olpark_run/app_state.dart';
import 'package:olpark_run/location.dart';
import 'package:olpark_run/main.dart';
import 'package:olpark_run/run_history.dart';

import 'fakes.dart';

/// (이름, 논리 너비, 논리 높이) — 대부분의 안드로이드 폰이 이 범위 안에 있다
const _phones = [('small 360x640', 360.0, 640.0), ('S22 384x832', 384.0, 832.0), ('tall 412x915', 412.0, 915.0)];

final _rec = File('test/fixtures/recommendations_demo.json').readAsBytesSync();

/// 실데이터 응답(2026-11-30 공유 서버) + 카드에 주의사항 줄이 생기도록 긴 주의사항을 덧붙인 것
final _live = () {
  final j = jsonDecode(File('test/fixtures/recommendations_live.json').readAsStringSync()) as Map<String, dynamic>;
  for (final r in j['recommendations'] as List) {
    (r['cautions'] as List).addAll(['영하 기온입니다. 보온과 미끄럼에 유의하세요', '심야 시간대입니다. 공원 개방·조명 여부를 공식 안내로 확인하세요']);
  }
  return utf8.encode(jsonEncode(j));
}();
final _courses = File('test/fixtures/courses.json').readAsBytesSync();

/// GPS 스트림이 열리자마자 실패하는 기기 (권한 문제 등) → '위치 켜기' 카드가 가장 길다
class _BrokenGps extends FakeLocation {
  @override
  Stream<GeoFix> fixes() => Stream.error(StateError('no gps'));
}

void main() {

  final cases = [
    for (final p in _phones) (p, 1.0, false),
    for (final p in _phones) (p, 1.0, true),
    (_phones.first, 1.3, true), // 작은 폰 + 큰 글씨 + GPS 카드: 가장 빡빡한 경우
    (_phones[1], 1.3, false),
  ];

  for (final ((name, w, h), scale, brokenGps) in cases) {
    testWidgets('$name text×$scale${brokenGps ? ' live-data gps-error' : ' demo-data'}: no overflow', (tester) async {
      final problems = <String>[];
      final original = FlutterError.onError;
      FlutterError.onError = (d) => problems.add(d.exceptionAsString().split('\n').first);
      String? where;
      void check(String screen) {
        if (problems.isNotEmpty) where ??= '$screen: ${problems.join('; ')}';
        problems.clear();
      }

      try {
        tester.view.physicalSize = Size(w * 3, h * 3);
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(() {
          tester.view.reset();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });

        final client = MockClient(
          (req) async => http.Response.bytes(req.url.path == '/api/courses' ? _courses : (brokenGps ? _live : _rec), 200, headers: {'content-type': 'application/json'}),
        );
        final state = AppState(
          api: ApiClient(client: client, baseUrl: 'http://test'),
          location: brokenGps ? _BrokenGps() : FakeLocation(),
          history: MemoryRunHistory()
            ..add(RunRecord(startedAt: DateTime.now(), walking: false, title: '연인의 길 1바퀴 + 0.7km 더 (아주 긴 코스 이름 확인)', duration: const Duration(hours: 1, minutes: 2, seconds: 3), meters: 12345, targetKm: 5))
            ..add(RunRecord(startedAt: DateTime.now(), walking: true, title: '호반의 길 1.30km', duration: const Duration(minutes: 25))),
        );
        await tester.pumpWidget(OlparkRunApp(state: state));
        await state.load();
        await tester.pump(const Duration(milliseconds: 500));
        check('home');

        // 시작 버튼이 첫 화면 안에 보여야 한다 (스크롤 없이)
        // 기본 글자 크기에서는 시작 버튼이 스크롤 없이 하단 탭 위에 보여야 한다.
        // (작은 폰 + 큰 글씨는 홈이 스크롤되는 것을 허용)
        final navTop = tester.getTopLeft(find.byType(NavigationBar)).dy;
        final startBottom = tester.getBottomLeft(find.text('시작')).dy;
        if (scale == 1.0 && startBottom > navTop) where ??= 'home: 시작 hidden behind nav (${startBottom.round()} > ${navTop.round()})';

        await tester.tap(find.text('산책').last);
        await tester.pump(const Duration(milliseconds: 500));
        check('walk tab');
        await tester.drag(find.byType(ListView).first, const Offset(0, -1500));
        await tester.pump(const Duration(milliseconds: 500));
        check('walk tab scrolled');
        await tester.tap(find.text('기록').last);
        await tester.pump(const Duration(milliseconds: 500));
        check('history tab');
        await tester.tap(find.text('러닝').last);
        await tester.pump(const Duration(milliseconds: 500));

        await tester.tap(find.text('시작'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        check('distance pick');
        await tester.tap(find.text('5km', findRichText: true));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        check('run');

        await tester.tap(find.byIcon(Icons.pause));
        await tester.pump(const Duration(milliseconds: 300));
        check('run paused');

        await tester.tap(find.text('지도'));
        await tester.pump(const Duration(milliseconds: 500));
        check('run map');

        await tester.tap(find.text('끝내기'));
        await tester.pump(const Duration(milliseconds: 500));
        check('finish summary');
      } finally {
        FlutterError.onError = original;
      }
      expect(where, isNull, reason: where);

      // 러닝 화면의 1초 타이머를 정리
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
