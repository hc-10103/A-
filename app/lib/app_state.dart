import 'package:flutter/foundation.dart';

import 'api.dart';
import 'course_facts.dart';
import 'location.dart';
import 'models.dart';
import 'run_history.dart';

/// 앱 전체 상태: 러닝(지금 바로)·산책(고른 시간대) 추천 결과. 화면들은 이 객체를 듣기만 한다.
class AppState extends ChangeNotifier {
  AppState({ApiClient? api, LocationSource? location, RunHistory? history})
      : api = api ?? ApiClient(),
        location = location ?? const GeolocatorSource(),
        history = history ?? SqliteRunHistory();

  final ApiClient api;

  /// 러닝 중 위치 (테스트에서는 가짜로 바꾼다)
  final LocationSource location;

  /// 러닝 탭: 지금 바로 달리는 경우라 시간대는 '아무 때나' (위험 경고에만 쓴다)
  Goal goal = const Goal(time: TimePreference.any);

  /// 산책 탭에서 고른 선호 (화장실·반려견·조용함)
  Set<WalkPref> walkPrefs = {};
  RecommendationResponse? walkData;

  /// 기본은 실데이터 (서버의 .env API 키로 호출). 시연 모드는 설정에서 켜는 샘플 데이터.
  /// 실데이터를 못 받으면 홈에서 '시연 모드로 보기'를 제안한다 (값을 지어내지 않음).
  bool demoMode = false;

  RecommendationResponse? data;
  bool loading = false;
  ApiException? error;

  List<Course> courses = const [];

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        api.recommendations(goal, demo: demoMode),
        api.recommendations(const Goal(activity: Activity.walk, km: 3, time: TimePreference.any), demo: demoMode),
      ]);
      data = results[0];
      walkData = results[1];
    } on ApiException catch (e) {
      error = e;
    } finally {
      loading = false;
      notifyListeners();
    }
    if (courses.isEmpty) {
      try {
        courses = await api.courses();
        notifyListeners();
      } on ApiException {
        // 코스 목록이 없어도 추천 코스 하나로 계속 쓴다
      }
    }
  }

  void toggleWalkPref(WalkPref p) {
    walkPrefs = {...walkPrefs};
    if (!walkPrefs.remove(p)) walkPrefs.add(p);
    notifyListeners();
    if (p == WalkPref.nearest && walkPrefs.contains(p) && here == null) locate();
  }

  /// 시연용 내 위치: 올림픽공원 곰말다리 앞 (OSM '곰말다리' 근처). 실제 위치가 아님을 화면에 항상 표시한다.
  static final demoHere = GeoFix(lat: 37.52112, lng: 127.11738, accuracyM: 10, time: DateTime(2026));

  /// 켜면 실제 GPS 대신 demoHere 를 내 위치로 쓴다 (지도 가운데·가까운 길·너무 멀다 판단).
  /// 달리는 중 거리는 여전히 실제 GPS로 잰다.
  bool demoLocation = false;

  void setDemoLocation(bool on) {
    demoLocation = on;
    notifyListeners();
    if (!on && _gpsHere == null) locate();
  }

  /// 내 위치 (기기 안에서만 씀, 서버로 보내지 않음). 시연 위치가 켜져 있으면 demoHere.
  GeoFix? get here => demoLocation ? demoHere : _gpsHere;
  GeoFix? _gpsHere;
  LocationAccess? hereAccess;
  bool locating = false;

  Future<void> locate() async {
    if (locating || demoLocation) return;
    locating = true;
    notifyListeners();
    try {
      hereAccess = await location.requestAccess();
      if (hereAccess == LocationAccess.granted) _gpsHere = await location.currentFix() ?? _gpsHere;
    } finally {
      locating = false;
      notifyListeners();
    }
  }

  /// 산책 탭에 보여줄 지금(가장 가까운 시각) 공원 조건
  TimeRecommendation? get walkNow => _earliest(walkData);

  /// 지금(가장 가까운 시각) 러닝 조건이 위험한지 — 러닝 탭은 이때만 한 줄 경고를 띄운다
  TimeRecommendation? get runNow => _earliest(data);

  static TimeRecommendation? _earliest(RecommendationResponse? d) {
    final recs = d?.recommendations ?? const [];
    if (recs.isEmpty) return null;
    return ([...recs]..sort((a, b) => a.timeIso.compareTo(b.timeIso))).first;
  }

  // ---------------------------------------------------------------- 기록 (폰 안에만 저장)
  final RunHistory history;
  List<RunRecord> records = const [];

  /// 기록을 아직 안 읽었으면 null
  bool? historyLoaded;
  bool historyError = false;

  Future<void> loadHistory() async {
    try {
      records = await history.all();
      historyError = false;
    } catch (_) {
      historyError = true;
    }
    historyLoaded = true;
    notifyListeners();
  }

  /// 저장에 성공하면 true. 실패해도 러닝 결과 화면은 그대로 보여준다.
  Future<bool> saveRecord(RunRecord r) async {
    try {
      final saved = await history.add(r);
      records = [saved, ...records]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> deleteRecord(RunRecord r) async {
    final id = r.id;
    if (id == null) return;
    await history.remove(id);
    records = records.where((x) => x.id != id).toList();
    notifyListeners();
  }

  Future<void> setGoal(Goal next) async {
    goal = next;
    await load();
  }

  Future<void> setDemoMode(bool on) async {
    demoMode = on;
    await load();
  }
}
