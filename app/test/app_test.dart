import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:olpark_run/api.dart';
import 'package:olpark_run/app_state.dart';
import 'package:olpark_run/location.dart';
import 'package:olpark_run/course_facts.dart';
import 'package:olpark_run/main.dart';
import 'package:olpark_run/models.dart';
import 'package:olpark_run/run_history.dart';
import 'package:olpark_run/screens/run_screen.dart';

import 'fakes.dart';

Map<String, dynamic> _response({bool unsafeTop = false, bool live = false}) => {
      'generated_at': '2026-11-23T18:00:00+09:00',
      'mode': live ? 'live' : 'demo',
      'data_status': live ? 'live' : 'sample',
      'recommendations': [
        {
          'time_label': '오늘 19:00',
          'time_iso': '2026-11-23T19:00:00+09:00',
          'score': 82,
          'rating': unsafeTop ? '야외운동 비권장' : '좋음',
          'reasons': [unsafeTop ? '강수 예보(비)가 있어 야외운동을 권장하지 않습니다' : '대기질이 양호합니다'],
          'conditions': {'weather': unsafeTop ? '비' : '맑음', 'air_quality': '좋음', 'park_crowding': '여유'},
          'cautions': [
            '혼잡도는 공원 전체 기준이며 코스별 혼잡도를 뜻하지 않습니다',
            if (live) '영하 기온입니다. 보온과 미끄럼에 유의하세요',
            if (live) '심야 시간대입니다. 공원 개방·조명 여부를 공식 안내로 확인하세요',
          ],
        },
        {
          'time_label': '내일 07:00',
          'time_iso': '2026-11-24T07:00:00+09:00',
          'score': 64,
          'rating': '보통',
          'reasons': ['날씨가 흐림입니다'],
          'conditions': {'weather': '흐림', 'air_quality': '보통', 'park_crowding': '여유'},
          'cautions': [],
        },
      ],
      'course': {'id': 'lovers-road', 'name': '연인의 길', 'distance_km': 4.29, 'description': '곰말다리 → 몽촌토성 중심 → 곰말다리. 설명.', 'map_url': null},
      'events': [
        if (live) {'id': 'e1', 'type': 'event', 'title': '[소마미술관] 기획전', 'location': '소마미술관 2관', 'note': '기간 2026-10-09~2027-05-30', 'is_sample': false},
        if (live) {'id': 'e2', 'type': 'event', 'title': '[한성백제박물관] 주말가족교육', 'location': '교육실', 'is_sample': false},
      ],
      'sources': [
        {'name': '샘플 데이터', 'updated_at': '2026-11-23T17:50:00+09:00'},
      ],
      'disclaimer': '혼잡도는 공원 단위입니다.',
    };

AppState _state(http.Client client, {LocationSource? location, RunHistory? history}) => AppState(
      api: ApiClient(client: client, baseUrl: 'http://test'),
      location: location ?? FakeLocation(),
      history: history ?? MemoryRunHistory(),
    );

const _courses = [
  {'id': 'earthen-wall-road', 'name': '토성의 길', 'distance_km': 2.21, 'description': '몽촌토성 순환로 코스입니다. 백제 유적·잔디밭 조망.', 'map_url': null},
  {'id': 'youth-road', 'name': '젊음의 길', 'distance_km': 3.15, 'description': '올림픽공원 외곽의 자전거 순환도로 코스입니다.', 'map_url': null},
  {'id': 'lovers-road', 'name': '연인의 길', 'distance_km': 4.29, 'description': '곰말다리 → 몽촌토성 중심 → 곰말다리. 설명.', 'map_url': null},
];

/// 마지막으로 받은 추천 요청 본문들 (산책 시간대 확인용)
final _requests = <Map<String, dynamic>>[];

MockClient _backend({bool unsafeTop = false, bool live = false, int status = 200}) => MockClient((req) async {
      if (status != 200) return http.Response('boom', status);
      if (req.url.path == '/api/courses') return http.Response.bytes(utf8.encode(jsonEncode(_courses)), 200, headers: {'content-type': 'application/json'});
      _requests.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response.bytes(utf8.encode(jsonEncode(_response(unsafeTop: unsafeTop, live: live))), 200, headers: {'content-type': 'application/json'});
    });

Future<void> _pump(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(OlparkRunApp(state: state));
  await state.load();
  await tester.pumpAndSettle();
}

String rankTop(AppState s) => rankWalks(s.courses, s.walkPrefs, here: s.here == null ? null : (s.here!.lat, s.here!.lng)).first.course.name;

Future<void> _openWalk(WidgetTester tester) async {
  await tester.tap(find.text('산책').last);
  await tester.pumpAndSettle();
}

void main() {
  setUp(_requests.clear);

  testWidgets('run tab: start reveals 2·3·5km, each on the closest official course', (tester) async {
    await _pump(tester, _state(_backend()));
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.textContaining('달리기 좋아요'), findsNothing); // 러닝 탭에는 추천 문장이 없다
    expect(find.text('2km', findRichText: true), findsNothing);
    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    expect(find.text('2km', findRichText: true), findsOneWidget);
    expect(find.text('3km', findRichText: true), findsOneWidget);
    expect(find.text('5km', findRichText: true), findsOneWidget);
    expect(find.text('토성의 길'), findsOneWidget); // 2km → 2.21km
    expect(find.text('젊음의 길'), findsOneWidget); // 3km → 3.15km
    expect(find.text('연인의 길+'), findsOneWidget); // 5km → 4.29km + 같은 길 더
    // 러닝은 지금 바로 → 시간대 '아무 때나'로 요청
    expect(_requests.any((r) => r['activity'] == 'run' && r['time_preference'] == 'any'), isTrue);
  });

  testWidgets('run tab: too far from the park warns and blocks start', (tester) async {
    final gps = FakeLocation()..here = GeoFix(lat: 37.4979, lng: 127.0276, accuracyM: 10, time: DateTime(2026, 12, 1, 9)); // 강남역 근처
    final state = _state(_backend(), location: gps);
    await _pump(tester, state);
    expect(find.text('올림픽공원과 너무 멀어요!'), findsOneWidget);
    expect(find.textContaining('추천해 드릴 수 있는 경로가 없어요'), findsOneWidget);
    // 경고는 하되 러닝은 된다: 코스 없이 거리만 재는 자유 러닝
    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    expect(find.text('자유 러닝'), findsNWidgets(3));
    await tester.tap(find.text('3km', findRichText: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('자유 러닝 · 목표 3km (코스 없음)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('run: leaving the course shows an alert and keeps the walked trail', (tester) async {
    final gps = FakeLocation();
    final course = Course(id: 'earthen-wall-road', name: '토성의 길', distanceKm: 2.21, description: '');
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // 코스 선: fix() 기준점(37.52, 127.12)에서 북쪽으로 곧게
    await tester.pumpWidget(MaterialApp(
      home: RunScreen(course: course, location: gps, courseLine: const [[127.12, 37.52], [127.12, 37.53]]),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    gps.controller.add(fix(0, 0));
    gps.controller.add(fix(0.0009, 30));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('코스에서 벗어났어요'), findsNothing); // 코스 위
    // 동쪽으로 약 130m 벗어남
    gps.controller.add(GeoFix(lat: 37.5209, lng: 127.1215, accuracyM: 5, time: DateTime(2026, 11, 23, 19, 1, 10)));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('코스에서 벗어났어요 · 지도에서 걸어온 길 보기'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('demo location puts me at the park and is clearly marked', (tester) async {
    final gps = FakeLocation()..here = GeoFix(lat: 37.4979, lng: 127.0276, accuracyM: 10, time: DateTime(2026, 12, 1, 9)); // 실제로는 강남
    final state = _state(_backend(live: true), location: gps);
    await _pump(tester, state);
    expect(find.text('올림픽공원과 너무 멀어요!'), findsOneWidget);
    expect(find.text('DEMO'), findsNothing);
    state.setDemoLocation(true);
    await tester.pumpAndSettle();
    expect(find.text('올림픽공원과 너무 멀어요!'), findsNothing);
    expect(find.text('시연 위치 · 올림픽공원 곰말다리 앞'), findsOneWidget);
    expect(find.text('DEMO'), findsOneWidget); // 실데이터여도 위치가 시연이면 표시
    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    expect(find.text('토성의 길'), findsOneWidget); // 공원 코스로 추천
    state.setDemoLocation(false);
    await tester.pumpAndSettle();
    expect(find.text('올림픽공원과 너무 멀어요!'), findsOneWidget);
  });

  testWidgets('run tab: inside the park says so', (tester) async {
    final gps = FakeLocation()..here = GeoFix(lat: 37.5207, lng: 127.1214, accuracyM: 10, time: DateTime(2026, 12, 1, 9));
    await _pump(tester, _state(_backend(), location: gps));
    expect(find.text('올림픽공원 안이에요'), findsOneWidget);
    expect(find.text('올림픽공원과 너무 멀어요!'), findsNothing);
  });

  testWidgets('run tab: unsafe now shows a one-line warning but still lets you run', (tester) async {
    await _pump(tester, _state(_backend(unsafeTop: true)));
    expect(find.textContaining('지금은 쉬어가요'), findsOneWidget);
    expect(find.text('시작'), findsOneWidget);
  });

  testWidgets('walk tab: conditions card, best course, comparison; details and events in sheets', (tester) async {
    await _pump(tester, _state(_backend(live: true)));
    await _openWalk(tester);
    expect(find.text('DEMO'), findsNothing);
    await tester.scrollUntilVisible(find.text('오늘 19:00에 걷기 좋아요'), 200);
    expect(find.text('오늘 19:00에 걷기 좋아요'), findsOneWidget);
    // 공원 전체 기준 고지는 카드에서 빼고, 나머지 주의사항은 한 줄로
    expect(find.text('영하 기온입니다. 보온과 미끄럼에 유의하세요 외 1건'), findsOneWidget);
    expect(find.text('가장 추천하는 코스'), findsOneWidget);
    await tester.tap(find.text('오늘 19:00에 걷기 좋아요'));
    await tester.pumpAndSettle();
    expect(find.text('주의할 점'), findsOneWidget);
    expect(find.text('혼잡도는 공원 전체 기준이며 코스별 혼잡도를 뜻하지 않습니다'), findsOneWidget);
    Navigator.of(tester.element(find.text('주의할 점'))).pop();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('[소마미술관] 기획전'), 200);
    await tester.tap(find.textContaining('[소마미술관] 기획전'));
    await tester.pumpAndSettle();
    expect(find.text('오늘 공원 소식 2건'), findsOneWidget);
    Navigator.of(tester.element(find.text('오늘 공원 소식 2건'))).pop();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('코스 비교'), 300);
    expect(find.text('화장실 6곳'), findsOneWidget); // 젊음의 길 (OSM 기준)
    expect(find.text('큰길 옆 구간'), findsOneWidget);
    expect(_requests.any((r) => r['activity'] == 'walk'), isTrue);
  });

  testWidgets('walk tab: preferences re-rank courses; dog shows official rules', (tester) async {
    final state = _state(_backend());
    await _pump(tester, state);
    await _openWalk(tester);
    expect(find.text('언제 걸을까요?'), findsNothing); // 시간대 고르기는 없음
    expect(rankTop(state), '젊음의 길');
    await tester.tap(find.text('반려견과 함께'));
    await tester.pumpAndSettle();
    expect(state.walkPrefs, {WalkPref.dog});
    expect(find.text(dogRules), findsOneWidget);
    expect(find.text('나에게 맞는 코스'), findsOneWidget);
    // 자전거 순환도로(젊음의 길)는 내려가고 보행자 우선 토성 산책로를 지나는 코스가 올라온다
    expect(rankTop(state), '연인의 길');
    await tester.tap(find.text('반려견과 함께'));
    await tester.pumpAndSettle();
    expect(state.walkPrefs, isEmpty);
    expect(find.text('가장 추천하는 코스'), findsOneWidget);
  });

  testWidgets('walk tab: nearest course uses my location on the phone only', (tester) async {
    final gps = FakeLocation()..here = GeoFix(lat: 37.51897, lng: 127.12500, accuracyM: 8, time: DateTime(2026, 12, 1, 9)); // 88잔디마당 앞 (연인의 길 경유지)
    final state = _state(_backend(), location: gps);
    await _pump(tester, state);
    await _openWalk(tester);
    expect(rankTop(state), '젊음의 길');
    await tester.tap(find.text('가장 가까운 길'));
    await tester.pumpAndSettle();
    expect(state.here, isNotNull);
    expect(find.textContaining('보내지 않아요'), findsOneWidget);
    expect(rankTop(state), '연인의 길');
    expect(find.textContaining('내 위치에서 약'), findsWidgets);
    // 위치는 서버로 보내지 않는다
    expect(_requests.every((r) => !r.containsKey('lat') && !r.toString().contains('37.51897')), isTrue);
  });

  testWidgets('walk tab: nearest without permission says so and offers settings', (tester) async {
    final gps = FakeLocation(LocationAccess.denied);
    final state = _state(_backend(), location: gps);
    await _pump(tester, state);
    await _openWalk(tester);
    await tester.tap(find.text('가장 가까운 길'));
    await tester.pumpAndSettle();
    expect(find.text('위치 권한이 없어 가까운 길을 고를 수 없어요.'), findsOneWidget);
    await tester.tap(find.text('위치 켜기'));
    expect(gps.settingsOpened, 1);
  });

  testWidgets('real data off by default; demo mode is opt-in', (tester) async {
    final state = _state(_backend());
    expect(state.demoMode, isFalse);
  });

  testWidgets('walk tab: unsafe time shows the rest-day view', (tester) async {
    await _pump(tester, _state(_backend(unsafeTop: true)));
    await _openWalk(tester);
    expect(find.text('오늘 19:00에는 쉬어가요'), findsOneWidget);
    expect(find.text('내일 07:00'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('그래도 걷기'), 300);
    expect(find.text('그래도 걷기'), findsOneWidget);
  });

  testWidgets('server error shows retry instead of crashing', (tester) async {
    await _pump(tester, _state(_backend(status: 500)));
    expect(find.text('코스 정보를 불러오지 못했어요'), findsOneWidget);
    await _openWalk(tester);
    expect(find.text('공원 상황을 불러오지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
  });
  testWidgets('run with GPS shows kilometres, pace and a finish summary', (tester) async {
    final gps = FakeLocation();
    final history = MemoryRunHistory();
    await _pump(tester, _state(_backend(), location: gps, history: history));
    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5km', findRichText: true));
    await tester.pump();
    // 스톱워치가 0.5초마다 다시 그려서 pumpAndSettle 대신 시간을 정해 진행
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('킬로미터'), findsOneWidget);
    expect(find.text('GPS로 기록 중'), findsOneWidget);
    gps.controller.add(fix(0, 0));
    gps.controller.add(fix(0.0009, 30));
    gps.controller.add(fix(0.0018, 60));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('0.20'), findsOneWidget); // 200m
    expect(find.text('4.80'), findsOneWidget); // 남은 km (목표 5 - 0.20)
    expect(find.text('연인의 길 1바퀴 + 0.7km 더'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('일시정지'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('일시정지됨'), findsOneWidget);
    await tester.tap(find.text('끝내기'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('수고했어요!'), findsOneWidget);
    expect(find.text('0.20 km'), findsOneWidget);
    expect(find.text('기록 탭에 저장했어요'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    expect(find.text('시작'), findsOneWidget);

    // 폰에 저장된 기록: 거리·코스가 그대로 남고, 기록 탭에 보인다
    final saved = await history.all();
    expect(saved, hasLength(1));
    expect(saved.single.walking, isFalse);
    expect(saved.single.meters, closeTo(200, 1));
    expect(saved.single.title, '연인의 길 1바퀴 + 0.7km 더');
    expect(saved.single.targetKm, 5);
    await tester.tap(find.text('기록').last);
    await tester.pumpAndSettle();
    expect(find.text('지난 기록'), findsOneWidget);
    expect(find.text('연인의 길 1바퀴 + 0.7km 더'), findsOneWidget);
    expect(find.text('0.20 km'), findsOneWidget);
  });

  testWidgets('run without location permission falls back to time only', (tester) async {
    final gps = FakeLocation(LocationAccess.denied);
    await _pump(tester, _state(_backend(), location: gps));
    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3km', findRichText: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('달린 시간'), findsOneWidget);
    expect(find.text('위치 권한이 없어 시간만 기록해요'), findsOneWidget);
    expect(find.text('—'), findsWidgets); // 거리·페이스는 지어내지 않음
    await tester.tap(find.text('위치 켜기'));
    expect(gps.settingsOpened, 1);
    await tester.tap(find.bySemanticsLabel('일시정지'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('끝내기'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('위치 기록 없음'), findsOneWidget);
    // 1분도 안 되고 거리도 없으면 잘못 누른 것으로 보고 남기지 않는다
    expect(find.text('1분이 안 돼서 기록에 남기지 않았어요'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('기록').last);
    await tester.pumpAndSettle();
    expect(find.text('아직 기록이 없어요'), findsOneWidget);
  });

  testWidgets('history tab: weekly and monthly totals, details, delete', (tester) async {
    final history = MemoryRunHistory();
    final now = DateTime.now();
    await history.add(RunRecord(startedAt: now, walking: false, title: '젊음의 길 3.15km', duration: const Duration(minutes: 18), meters: 3000, targetKm: 3.15));
    await history.add(RunRecord(startedAt: now, walking: true, title: '호반의 길 1.30km', duration: const Duration(minutes: 25)));
    await _pump(tester, _state(_backend(), history: history));
    await tester.tap(find.text('기록').last);
    await tester.pumpAndSettle();
    expect(find.text('이번 주'), findsOneWidget);
    expect(find.text('이번 달'), findsOneWidget);
    expect(find.text('3.0 km'), findsNWidgets(2)); // 거리 없는 산책은 거리 합계에서 빠진다
    expect(find.text('2회 · 43:00'), findsNWidgets(2));
    expect(find.text('3.00 km'), findsOneWidget);
    expect(find.text('18:00 · 6\'00"'), findsOneWidget);
    expect(find.text('시간만'), findsOneWidget); // 위치 없는 기록은 거리를 지어내지 않음

    await tester.tap(find.text('호반의 길 1.30km'));
    await tester.pumpAndSettle();
    expect(find.text('위치 기록 없음'), findsOneWidget);
    await tester.tap(find.text('이 기록 지우기'));
    await tester.pumpAndSettle();
    expect(find.text('기록을 지웠어요'), findsOneWidget);
    expect(find.text('호반의 길 1.30km'), findsNothing);
    expect(await history.all(), hasLength(1));
  });

  testWidgets('history tab: a broken store says so instead of crashing', (tester) async {
    await _pump(tester, _state(_backend(), history: _BrokenHistory()));
    await tester.tap(find.text('기록').last);
    await tester.pumpAndSettle();
    expect(find.text('기록을 불러오지 못했어요'), findsOneWidget);
  });
}

class _BrokenHistory implements RunHistory {
  @override
  Future<List<RunRecord>> all() => Future.error(StateError('db'));
  @override
  Future<RunRecord> add(RunRecord r) => Future.error(StateError('db'));
  @override
  Future<void> remove(int id) => Future.error(StateError('db'));
}
