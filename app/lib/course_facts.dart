// 코스 비교·추천에 쓰는 계산 규칙. 모든 가중치는 초기 설계값이며 실제 사용으로 조정해야 한다.
//
// 화장실·소음 값은 OpenStreetMap(© OpenStreetMap contributors, ODbL)에서 2026-12-01에 계산한 추정치다.
// - 코스 경로: 경유지(순환 코스는 park_map.dart courseLoopAnchors 기준점)를 OSM 도보 길찾기로 이은 추정선
// - 화장실: 그 선에서 150m 안의 OSM 화장실(amenity=toilets) 수. OSM에 없는 화장실은 세지 못해 실제보다 적을 수 있다.
// - 큰길 소음: 선 위 20m 간격 점 중 큰길(trunk·primary·secondary·tertiary)에서 80m 안에 있는 비율
// 공식 확인 자료가 아니므로 화면에는 항상 'OSM 기준 · 추정'으로 표시한다.
import 'dart:math' as math;

import 'models.dart';

class CourseFacts {
  const CourseFacts({required this.toilets, required this.nearRoadShare, this.bikeRoad = false, this.fortressPath = false});

  /// 공식 안내상 '자전거 순환도로' 코스 (젊음의 길) — 자전거와 같이 다니는 길
  final bool bikeRoad;

  /// 몽촌토성 안 산책로를 지나는 코스. 공식 이용 안내: '토성 내 산책로는 보행자 우선구간으로
  /// 자전거·인라인·탑승식 전동장치 통행 제한'. 경유지(몽촌토성 중심·순환)와 코스 설명 기준.
  final bool fortressPath;

  /// 코스 150m 안 OSM 화장실 수
  final int toilets;

  /// 큰길 80m 안 구간 비율 (0~1)
  final double nearRoadShare;

  String get toiletText => toilets == 0 ? '가까운 화장실 정보 없음' : '코스 근처 화장실 $toilets곳';
  String get noiseText => nearRoadShare >= 0.1 ? '일부 구간 큰길 옆 (차 소리)' : '큰길에서 떨어져 조용한 편';
}

const courseFacts = <String, CourseFacts>{
  'lakeside-road': CourseFacts(toilets: 2, nearRoadShare: 0),
  'earthen-wall-road': CourseFacts(toilets: 3, nearRoadShare: 0, fortressPath: true),
  'memory-road': CourseFacts(toilets: 3, nearRoadShare: 0, fortressPath: true),
  'lovers-road': CourseFacts(toilets: 5, nearRoadShare: 0, fortressPath: true),
  'youth-road': CourseFacts(toilets: 6, nearRoadShare: 0.24, bikeRoad: true),
};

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

/// 경유지가 있는 코스의 경유지 위치 (경도, 위도) — OpenStreetMap에 같은 이름으로 있는 장소의 위치.
/// OSM에 없는 경유지(피크닉장·서울역사편찬원·삼거리매점)는 뺐다. '가장 가까운 길' 거리 계산에만 쓴다.
const _osmPlaces = <String, (double, double)>{
  '평화의광장': (127.115715, 37.518384),
  '곰말다리': (127.117475, 37.521299),
  '소마미술관': (127.118053, 37.516866),
  '몽촌토성': (127.118711, 37.522741),
  '움집터': (127.124509, 37.520367),
  '야생화 체험장': (127.121884, 37.51905),
  '88잔디마당': (127.125, 37.518974),
};

/// 코스가 지나는 점들 (순환 코스는 기준점, 나머지는 OSM에 있는 경유지)
final coursePoints = <String, List<(double, double)>>{
  ...courseLoopAnchors,
  'lakeside-road': [for (final n in ['평화의광장', '곰말다리', '소마미술관']) _osmPlaces[n]!],
  'memory-road': [for (final n in ['곰말다리', '몽촌토성', '움집터', '야생화 체험장']) _osmPlaces[n]!],
  'lovers-road': [for (final n in ['곰말다리', '몽촌토성', '88잔디마당', '소마미술관', '평화의광장']) _osmPlaces[n]!],
};

/// 내 위치에서 코스의 가장 가까운 점까지 직선거리 (m). 코스 점이 없으면 null.
double? metersToCourse(String courseId, double lat, double lng) {
  final pts = coursePoints[courseId];
  if (pts == null || pts.isEmpty) return null;
  const k = 111320.0;
  final kx = k * math.cos(lat * math.pi / 180);
  return pts.map((p) => math.sqrt(math.pow((p.$1 - lng) * kx, 2) + math.pow((p.$2 - lat) * k, 2))).reduce(math.min).toDouble();
}

/// 내 위치에서 선(경로, [경도, 위도] 목록)까지 가장 가까운 거리 (m)
double metersToLine(double lat, double lng, List<List<double>> line) {
  if (line.isEmpty) return double.infinity;
  const k = 111320.0;
  final kx = k * math.cos(lat * math.pi / 180);
  var best = double.infinity;
  for (var i = 0; i < line.length; i++) {
    final ax = (line[i][0] - lng) * kx, ay = (line[i][1] - lat) * k;
    if (i == 0) {
      best = math.min(best, math.sqrt(ax * ax + ay * ay));
      continue;
    }
    final bx = (line[i - 1][0] - lng) * kx, by = (line[i - 1][1] - lat) * k;
    final dx = ax - bx, dy = ay - by;
    final len = dx * dx + dy * dy;
    final t = len == 0 ? 0.0 : (-(bx * dx + by * dy) / len).clamp(0.0, 1.0);
    final px = bx + t * dx, py = by + t * dy;
    best = math.min(best, math.sqrt(px * px + py * py));
  }
  return best;
}

/// 추정 경로에서 이보다 멀어지면 '코스에서 벗어났어요' (초기 설계값, GPS 오차 포함)
const offCourseMeters = 60.0;

String formatMeters(double m) => m < 1000 ? '${(m / 10).round() * 10}m' : '${(m / 1000).toStringAsFixed(1)}km';

/// 걷는 속도 (km/h). 성인 평균 보행 속도로 잡은 초기 설계값.
const walkKmh = 4.0;

int walkMinutes(Course c) => (c.distanceKm / walkKmh * 60).round();

// ───────────────────────── 러닝: 2·3·5km → 어떤 코스를 몇 바퀴 ─────────────────────────

class RunPlan {
  const RunPlan({required this.course, required this.targetKm, this.free = false});
  final Course course;
  final double targetKm;

  /// 공원에서 너무 멀어 코스 없이 거리만 재는 자유 러닝
  final bool free;

  RunPlan asFree() => RunPlan(course: course, targetKm: targetKm, free: true);

  /// 코스 한 바퀴보다 목표가 길면, 같은 코스를 더 달릴 거리
  double get extraKm => (targetKm - course.distanceKm) > 0.05 ? targetKm - course.distanceKm : 0;

  String get label => free
      ? '자유 러닝 · 목표 ${_km(targetKm)} (코스 없음)'
      : extraKm > 0
      ? '${course.name} 1바퀴 + ${extraKm.toStringAsFixed(1)}km 더'
      : '${course.name} ${course.distanceKm.toStringAsFixed(2)}km';

  String get reason => extraKm > 0
      ? '목표 ${_km(targetKm)}에 가장 가까운 공식 코스예요. 한 바퀴 뒤 같은 길을 ${extraKm.toStringAsFixed(1)}km 더 달리면 목표 달성.'
      : '목표 ${_km(targetKm)}에 가장 가까운 공식 코스예요. 목표 거리에 닿으면 알려드려요.';
}

String _km(double v) => v == v.roundToDouble() ? '${v.round()}km' : '${v.toStringAsFixed(1)}km';

/// 목표 거리에 가장 가까운 공식 코스 한 바퀴를 고른다 (초기 설계값).
/// 목표보다 0.5km 넘게 긴 코스는 피하고, 짧으면 같은 코스를 더 달린다.
/// 공원 단위 날씨·혼잡은 모든 코스에 같으므로 코스 선택에는 쓰지 않는다 (위험하면 화면에서 경고만).
RunPlan? planRun(List<Course> courses, double targetKm) {
  if (courses.isEmpty) return null;
  double cost(Course c) {
    final d = c.distanceKm - targetKm;
    return d > 0.5 ? 100 + d : d.abs();
  }

  final best = [...courses]..sort((a, b) => cost(a).compareTo(cost(b)));
  return RunPlan(course: best.first, targetKm: targetKm);
}

// ───────────────────────── 산책: 내 선호에 맞는 코스 추천 ─────────────────────────

/// 산책 탭에서 고르는 선호 (여러 개 가능)
enum WalkPref { nearest, toilets, dog, quiet }

extension WalkPrefX on WalkPref {
  String get label => const {WalkPref.nearest: '가장 가까운 길', WalkPref.toilets: '화장실 가까이', WalkPref.dog: '반려견과 함께', WalkPref.quiet: '조용한 길'}[this]!;
}

/// 공식 이용 안내(KSPO 공원이용정보)에서 옮긴 반려견 규칙
const dogRules = '반려견은 목줄(맹견은 입마개)과 배변봉투를 꼭 챙기고, 잔디밭에는 들어갈 수 없어요. (올림픽공원 공식 이용 안내)';

/// 공식 이용 안내의 이용시간
const parkHours = '공원 이용 05:00~22:00 · 몽촌토성 구역은 이용시간 외 출입 금지 (공식 이용 안내)';

class WalkPick {
  const WalkPick({required this.course, required this.score, required this.pros, required this.cons});
  final Course course;
  final double score;
  final List<String> pros;
  final List<String> cons;
}

/// 코스마다 장단점과 점수 (높을수록 추천). 점수 규칙은 초기 설계값.
/// - 걷는 시간 30~60분이면 40점, 벗어난 1분마다 -1
/// - 화장실: 1곳당 5점(최대 25) · '화장실 가까이'를 고르면 1곳당 10점(최대 50)
/// - 큰길 소음: 조용한 만큼 15점 · '조용한 길'을 고르면 40점
/// - '반려견과 함께': 자전거 순환도로 -25, 보행자 우선(토성 안) 산책로 +15
/// - '가장 가까운 길': 내 위치에서 코스까지 직선거리가 가까울수록 최대 60점 (1.5km 넘으면 0점).
///   위치는 기기 안에서만 계산하고 서버로 보내지 않는다.
/// 날씨·대기질·혼잡도는 공원 전체 값이라 모든 코스에 같게 적용되므로 코스 순위에는 넣지 않는다.
List<WalkPick> rankWalks(List<Course> courses, Set<WalkPref> prefs, {(double, double)? here}) {
  const lo = 30, hi = 60;
  final picks = <WalkPick>[];
  for (final c in courses) {
    final m = walkMinutes(c);
    final f = courseFacts[c.id];
    final pros = <String>[];
    final cons = <String>[];
    final off = m < lo ? lo - m : (m > hi ? m - hi : 0);
    var score = (40 - off).clamp(0, 40).toDouble();
    if (off == 0) {
      pros.add('걸어서 약 $m분 · 산책하기 알맞은 길이');
    } else {
      cons.add(m < lo ? '약 $m분이라 짧아요' : '약 $m분이라 길어요');
    }
    final h = here;
    final dist = h == null ? null : metersToCourse(c.id, h.$1, h.$2);
    if (dist != null && prefs.contains(WalkPref.nearest)) {
      score += 60 * (1 - dist / 1500).clamp(0, 1);
      (dist <= 500 ? pros : cons).add('내 위치에서 약 ${formatMeters(dist)} (직선거리)');
    }
    if (f != null) {
      final wantToilets = prefs.contains(WalkPref.toilets);
      score += wantToilets ? (f.toilets * 10).clamp(0, 50) : (f.toilets * 5).clamp(0, 25);
      if (f.toilets >= 4) {
        pros.add('${f.toiletText} (OSM 기준)');
      } else if (f.toilets <= 2 || wantToilets) {
        cons.add('화장실이 ${f.toilets <= 2 ? '적은 편' : '보통'} (OSM 기준 ${f.toilets}곳)');
      }
      score += (prefs.contains(WalkPref.quiet) ? 40 : 15) * (1 - f.nearRoadShare);
      if (f.nearRoadShare >= 0.1) {
        cons.add('${f.noiseText} · 추정');
      } else {
        pros.add('${f.noiseText} · 추정');
      }
      if (prefs.contains(WalkPref.dog)) {
        if (f.bikeRoad) {
          score -= 25;
          cons.add('자전거 순환도로라 반려견 목줄을 짧게 (공식 코스 안내)');
        } else if (f.fortressPath) {
          score += 15;
          pros.add('토성 안 산책로는 보행자 우선 · 자전거 통행 제한 (공식 이용 안내)');
        }
      }
    }
    picks.add(WalkPick(course: c, score: score, pros: pros, cons: cons));
  }
  picks.sort((a, b) => b.score.compareTo(a.score));
  return picks;
}
