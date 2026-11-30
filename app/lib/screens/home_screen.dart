// 러닝 탭: 내 위치 중심 3D 지도 위에서 시작 → 2·3·5km 중 하나 → 바로 달리기. 추천·설정 없이 가장 단순하게.
// 올림픽공원에서 너무 멀면(공원 가운데에서 3km 넘게, 초기 설계값) 추천할 경로가 없다고 경고하고,
// 코스 없이 거리만 재는 자유 러닝으로 시작한다.
// 거리를 고르면 그 거리에 가장 가까운 공식 코스를 고르고(planRun), 짧으면 같은 코스를 더 달린다.
// 날씨·대기질이 위험할 때만 한 줄 경고를 띄운다 (팀 원칙: 위험 조건이면 쉬어가라고 알림).
import 'package:material_ui/material_ui.dart';

import 'dart:math' as math;

import '../app_state.dart';
import '../course_facts.dart';
import '../location.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/info_sheet.dart';
import '../widgets/park_map.dart';
import '../widgets/run_map_3d.dart';

/// 공원 가운데에서 이보다 멀면 '너무 멀어요' (초기 설계값, 미터)
const tooFarMeters = 3000.0;

double metersToPark(double lat, double lng) {
  const k = 111320.0;
  final dx = (lng - parkCenter.lng) * k * math.cos(lat * math.pi / 180);
  final dy = (lat - parkCenter.lat) * k;
  return math.sqrt(dx * dx + dy * dy);
}

const runDistances = [2.0, 3.0, 5.0];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.state, required this.onRun});

  final AppState state;
  final void Function(RunPlan plan) onRun;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _picking = false;
  double _focusKm = 3;

  @override
  void initState() {
    super.initState();
    // 러닝 탭을 열면 내 위치를 한 번 받아 지도 가운데에 둔다 (권한은 처음 한 번 묻는다)
    final s = widget.state;
    if (s.here == null && !s.locating) WidgetsBinding.instance.addPostFrameCallback((_) => s.locate());
  }

  List<Course> _courses(AppState s) => s.courses.isNotEmpty ? s.courses : [?s.data?.course];

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final courses = _courses(s);
        final plans = {for (final km in runDistances) km: planRun(courses, km)};
        // 배경 지도: 마지막으로 고른(처음엔 3km) 거리의 코스
        final bg = plans[_focusKm]?.course;
        final now = s.runNow;
        final here = s.here;
        final away = here == null ? null : metersToPark(here.lat, here.lng);
        final far = away != null && away > tooFarMeters;
        return Stack(
          children: [
            if (webMapsAvailable)
              Positioned.fill(child: RunMap3D(me: here == null ? null : (here.lat, here.lng), courseId: far ? null : bg?.id))
            else if (bg != null)
              Positioned.fill(top: 160, child: ParkMapBackground(course: bg)),
            // 위·아래는 바탕색으로 덮어 제목과 버튼이 잘 보이게
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, 0.2, 0.55, 0.9],
                      colors: [C.ground, Color(0x00F7F7F4), Color(0x00F7F7F4), Color(0xE6F7F7F4)],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(state: s),
                  Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: _ConditionLine(state: s, now: now)),
                  Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: _HereLine(state: s, away: away)),
                  const Spacer(),
                  if (far) ...[
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _TooFarCard(meters: away)),
                    const SizedBox(height: 14),
                  ],
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a), child: child),
                    ),
                    child: _picking
                        ? Padding(
                            key: const ValueKey('pick'),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              children: [
                                for (final km in runDistances)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 5),
                                      child: _DistanceButton(
                                        km: km,
                                        plan: far ? plans[km]?.asFree() : plans[km],
                                        onTap: plans[km] == null
                                            ? null
                                            : () {
                                                setState(() {
                                                  _picking = false;
                                                  _focusKm = km;
                                                });
                                                widget.onRun(far ? plans[km]!.asFree() : plans[km]!);
                                              },
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : Text(
                            key: const ValueKey('hint'),
                            courses.isEmpty ? '코스 정보를 불러오지 못했어요' : '시작을 누르고 거리를 고르세요',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 15, fontFamily: kBold, fontWeight: FontWeight.w700, color: C.body),
                          ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: _StartButton(
                      picking: _picking,
                      onTap: courses.isEmpty ? null : () => setState(() => _picking = !_picking),
                    ),
                  ),
                  const SizedBox(height: 28),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
    child: Row(
      children: [
        Expanded(
          child: Text('러닝', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontFamily: kBold, fontWeight: FontWeight.w900, fontSize: 34)),
        ),
        if ((state.data?.isDemo ?? state.demoMode) || state.demoLocation) const _DemoBadge(),
        IconButton(tooltip: '데이터 출처와 설정', onPressed: () => showInfoSheet(context, state), icon: const Icon(Icons.info_outline)),
      ],
    ),
  );
}

class _DemoBadge extends StatelessWidget {
  const _DemoBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: C.demo, borderRadius: BorderRadius.circular(99)),
    child: const Text('DEMO', style: TextStyle(color: Colors.white, fontSize: 11, fontFamily: kBold, fontWeight: FontWeight.w700)),
  );
}

/// 위험할 때만 빨간 한 줄. 데이터를 못 받았으면 경고를 못 한다는 사실만 작게.
class _ConditionLine extends StatelessWidget {
  const _ConditionLine({required this.state, required this.now});
  final AppState state;
  final TimeRecommendation? now;

  @override
  Widget build(BuildContext context) {
    final n = now;
    if (n != null && n.unsafe) {
      final why = n.reasons.isEmpty ? '안전 기준에 해당하는 조건이 있어요' : n.reasons.first;
      return Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: C.dangerBg, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            const Icon(Icons.umbrella, color: C.dangerIcon, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '지금은 쉬어가요 · $why',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, height: 1.35, fontFamily: kBold, fontWeight: FontWeight.w700, color: C.dangerFg),
              ),
            ),
          ]),
        ),
      );
    }
    final d = state.data;
    if (!state.loading && (d == null || d.unavailable)) {
      return const Text(
        '날씨·대기 정보를 받지 못해 위험 경고를 할 수 없어요',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: C.muted),
      );
    }
    return const SizedBox.shrink();
  }
}

/// 내 위치 상태 한 줄 (지도 가운데가 어디인지)
class _HereLine extends StatelessWidget {
  const _HereLine({required this.state, required this.away});
  final AppState state;
  final double? away;

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (s.demoLocation) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: C.demo, borderRadius: BorderRadius.circular(99)),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.science_outlined, size: 16, color: Colors.white),
            SizedBox(width: 6),
            Flexible(child: Text('시연 위치 · 올림픽공원 곰말다리 앞', style: TextStyle(fontSize: 13, color: Colors.white))),
          ]),
        ),
      );
    }
    final String text;
    IconData icon = Icons.near_me;
    if (s.locating) {
      text = '내 위치를 찾고 있어요…';
      icon = Icons.my_location;
    } else if (s.here == null) {
      text = '위치를 켜면 내 위치 기준으로 보여드려요';
      icon = Icons.location_off_outlined;
    } else if (away! > tooFarMeters) {
      return const SizedBox.shrink();
    } else {
      text = away! < 900 ? '올림픽공원 안이에요' : '올림픽공원까지 약 ${formatMeters(away!)}';
    }
    final access = s.hereAccess;
    final canFix = s.here == null && !s.locating;
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: canFix
              ? () => (access != null && access != LocationAccess.granted) ? s.location.openSettings(access) : s.locate()
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: C.route),
              const SizedBox(width: 6),
              Flexible(child: Text(text, style: const TextStyle(fontSize: 13, color: C.ink))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TooFarCard extends StatelessWidget {
  const _TooFarCard({required this.meters});
  final double? meters;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(color: C.warnBg, borderRadius: BorderRadius.circular(20)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.wrong_location_outlined, color: C.warnFg, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('올림픽공원과 너무 멀어요!', style: TextStyle(fontSize: 18, fontFamily: kBold, fontWeight: FontWeight.w700, color: C.warnFg)),
            const SizedBox(height: 4),
            Text(
              '지금 위치에서 앱이 추천해 드릴 수 있는 경로가 없어요.${meters == null ? '' : ' (공원까지 약 ${formatMeters(meters!)})'} 시작하면 코스 없이 거리만 재는 자유 러닝이에요.',
              style: const TextStyle(fontSize: 14, height: 1.4, color: C.warnFg),
            ),
          ]),
        ),
      ]),
    ),
  );
}

class _DistanceButton extends StatelessWidget {
  const _DistanceButton({required this.km, required this.plan, required this.onTap});
  final double km;
  final RunPlan? plan;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${km.round()}킬로미터 달리기${plan == null ? '' : ', ${plan!.label}'}',
    child: Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: const Color(0x33111613),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${km.round()}', style: numStyle(36, color: C.ink)),
                TextSpan(text: 'km', style: numStyle(16, color: C.ink)),
              ])),
            ),
            const SizedBox(height: 6),
            Text(
              plan == null ? '코스 없음' : (plan!.free ? '자유 러닝' : (plan!.extraKm > 0 ? '${plan!.course.name}+' : plan!.course.name)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: C.muted),
            ),
          ]),
        ),
      ),
    ),
  );
}

class _StartButton extends StatelessWidget {
  const _StartButton({required this.picking, required this.onTap});
  final bool picking;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: picking ? '거리 고르기 닫기' : '러닝 시작',
    child: Material(
      color: onTap == null ? C.line : (picking ? C.ink : C.lime),
      shape: const CircleBorder(),
      elevation: 6,
      shadowColor: const Color(0x400F3D2A),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 136,
          height: 136,
          child: Center(
            child: picking
                ? const Icon(Icons.close, color: Colors.white, size: 40)
                : Text('시작', style: numStyle(32, color: C.onLime)),
          ),
        ),
      ),
    ),
  );
}
