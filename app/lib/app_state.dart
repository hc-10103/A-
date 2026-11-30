import 'package:flutter/foundation.dart';

import 'api.dart';
import 'course_facts.dart';
import 'location.dart';
import 'models.dart';

/// 앱 전체 상태: 러닝(지금 바로)·산책(고른 시간대) 추천 결과. 화면들은 이 객체를 듣기만 한다.
class AppState extends ChangeNotifier {
  AppState({ApiClient? api, LocationSource? location})
      : api = api ?? ApiClient(),
        location = location ?? const GeolocatorSource();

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

  /// '가장 가까운 길'에 쓰는 내 위치 (기기 안에서만 씀, 서버로 보내지 않음)
  GeoFix? here;
  LocationAccess? hereAccess;
  bool locating = false;

  Future<void> locate() async {
    if (locating) return;
    locating = true;
    notifyListeners();
    try {
      hereAccess = await location.requestAccess();
      if (hereAccess == LocationAccess.granted) here = await location.currentFix() ?? here;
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

  Future<void> setGoal(Goal next) async {
    goal = next;
    await load();
  }

  Future<void> setDemoMode(bool on) async {
    demoMode = on;
    await load();
  }
}
