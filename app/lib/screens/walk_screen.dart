// 산책 탭: 화장실·반려견·조용함 선호를 고르면 나에게 맞는 코스 하나와 코스별 장단점을 보여준다.
// - 지금 공원 조건(날씨·대기질·혼잡도): 백엔드 추천(산책). 혼잡도는 공원 전체 기준.
// - 코스 장단점: 걷는 시간(공식 거리 ÷ 4km/h), 화장실·큰길 소음(OSM 기준 추정),
//   반려견 관련은 공식 이용 안내(보행자 우선 토성 산책로·자전거 순환도로), 공식 코스 설명.
// - 순위 규칙과 가중치는 초기 설계값 (course_facts.dart rankWalks).
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../course_facts.dart';
import '../location.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/cards.dart';
import '../widgets/info_sheet.dart';

class WalkScreen extends StatelessWidget {
  const WalkScreen({super.key, required this.state, required this.onOpenCourse, required this.onWalk});
  final AppState state;
  final void Function(Course course) onOpenCourse;
  final void Function(Course course) onWalk;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) {
      final s = state;
      final data = s.walkData;
      final courses = s.courses.isNotEmpty ? s.courses : [?data?.course];
      final here = s.here;
      final ranked = rankWalks(courses, s.walkPrefs, here: here == null ? null : (here.lat, here.lng));
      final top = s.walkNow;
      final unsafe = top != null && top.unsafe;
      return SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: s.load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              _Header(state: s),
              const SizedBox(height: 4),
              const Text('어떤 산책이 좋아요?', style: TextStyle(fontSize: 15, fontFamily: kBold, fontWeight: FontWeight.w700, color: C.body)),
              const SizedBox(height: 8),
              _PrefPicker(value: s.walkPrefs, onToggle: s.toggleWalkPref),
              if (s.walkPrefs.contains(WalkPref.nearest)) ...[
                const SizedBox(height: 10),
                _HereNote(state: s),
              ],
              if (s.walkPrefs.contains(WalkPref.dog)) ...[
                const SizedBox(height: 10),
                const _Note(icon: Icons.pets, text: dogRules),
              ],
              const SizedBox(height: 16),
              if (ranked.isEmpty) ...[
                const StatusCard(icon: Icons.map_outlined, title: '코스 정보를 불러오지 못했어요', body: '서버 연결을 확인하고 아래로 당겨 새로고침해 주세요.'),
                const SizedBox(height: 16),
                _conditions(context, s, data, top, unsafe),
              ] else ...[
                _BestCard(pick: ranked.first, personal: s.walkPrefs.isNotEmpty, unsafe: unsafe, onOpen: () => onOpenCourse(ranked.first.course), onWalk: () => onWalk(ranked.first.course)),
                const SizedBox(height: 20),
                const Text('지금 공원은', style: TextStyle(fontSize: 15, fontFamily: kBold, fontWeight: FontWeight.w700, color: C.body)),
                const SizedBox(height: 8),
                _conditions(context, s, data, top, unsafe),
                const SizedBox(height: 24),
                const Text('코스 비교', style: TextStyle(fontSize: 20, fontFamily: kBold, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                const Text('누르면 지도와 경로를 볼 수 있어요', style: TextStyle(fontSize: 13, color: C.muted)),
                const SizedBox(height: 10),
                for (final (i, p) in ranked.indexed) ...[
                  _CourseRow(pick: p, rank: i + 1, onTap: () => onOpenCourse(p.course)),
                  const SizedBox(height: 10),
                ],
              ],
              const SizedBox(height: 8),
              Text(
                '추천 순위와 가중치는 초기 설계값이에요. 화장실·소음은 OpenStreetMap(© OpenStreetMap contributors) 기준 추정이라 실제와 다를 수 있어요. '
                '날씨·대기·혼잡도는 공원 전체 기준이라 모든 코스에 같아요. $parkHours',
                style: TextStyle(fontSize: 12, height: 1.45, color: C.muted),
              ),
              if (data != null) SourcesLine(data: data),
            ],
          ),
        ),
      );
    },
  );

  Widget _conditions(BuildContext context, AppState s, RecommendationResponse? data, TimeRecommendation? now, bool unsafe) {
    if (data == null && s.loading) {
      return const StatusCard(icon: Icons.hourglass_top, title: '공원 상황을 보고 있어요', child: LinearProgressIndicator());
    }
    if (data == null) {
      return StatusCard(icon: Icons.wifi_off, title: '공원 상황을 불러오지 못했어요', body: s.error?.hint, child: FilledButton(onPressed: s.load, child: const Text('다시 시도')));
    }
    if (data.unavailable || now == null) {
      return StatusCard(
        icon: Icons.cloud_off,
        title: data.unavailable ? '실시간 데이터를 가져오지 못했어요' : '지금 공원 정보가 없어요',
        body: '데이터가 없을 때는 지어내지 않아요. 코스 비교는 아래에서 그대로 볼 수 있어요.',
        child: s.demoMode ? null : FilledButton(onPressed: () => s.setDemoMode(true), child: const Text('시연 모드로 보기')),
      );
    }
    if (unsafe) return SafetyView(data: data);
    final top = now;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: MediaQuery.textScalerOf(context).scale(184.0 + (shownCautions(top).isEmpty ? 0 : 30)),
        child: RecommendationCard(rec: top, activity: Activity.walk, onTap: () => _showDetail(context, top)),
      ),
      if (data.events.isNotEmpty) ...[
        const SizedBox(height: 10),
        EventsCard(events: data.events, onTap: () => _showEvents(context, data.events)),
      ],
    ]);
  }

  void _showDetail(BuildContext context, TimeRecommendation rec) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => SheetList(
      title: '${rec.timeLabel} · ${rec.rating} ${rec.score}점',
      sections: [('추천 이유', Icons.check_circle_outline, C.goodFg, rec.reasons), ('주의할 점', Icons.warning_amber_rounded, C.warnFg, rec.cautions)],
      footer: '점수와 가중치는 초기 설계값이에요. 혼잡도는 코스별이 아닌 공원 전체 기준이에요.',
    ),
  );

  void _showEvents(BuildContext context, List<ParkEvent> events) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => SheetList(
      title: '오늘 공원 소식 ${events.length}건',
      sections: [
        (
          '행사·공지',
          Icons.event,
          C.warnFg,
          [
            for (final e in events)
              [
                '${e.isSample ? '[샘플] ' : ''}${e.title}',
                [if (e.startTime != null) '${e.startTime}${e.endTime != null ? '~${e.endTime}' : ''}', ?e.location, ?e.note].join(' · '),
              ].where((t) => t.isNotEmpty).join('\n'),
          ],
        ),
      ],
      footer: '행사는 주의 정보예요. 코스가 붐빈다는 뜻은 아니에요.',
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 0, 8),
    child: Row(
      children: [
        Expanded(
          child: Text('산책', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontFamily: kBold, fontWeight: FontWeight.w900, fontSize: 34)),
        ),
        if ((state.walkData?.isDemo ?? state.demoMode) || state.demoLocation)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: C.demo, borderRadius: BorderRadius.circular(99)),
            child: const Text('DEMO', style: TextStyle(color: Colors.white, fontSize: 11, fontFamily: kBold, fontWeight: FontWeight.w700)),
          ),
        IconButton(tooltip: '데이터 출처와 설정', onPressed: () => showInfoSheet(context, state), icon: const Icon(Icons.info_outline)),
      ],
    ),
  );
}

class _PrefPicker extends StatelessWidget {
  const _PrefPicker({required this.value, required this.onToggle});
  final Set<WalkPref> value;
  final ValueChanged<WalkPref> onToggle;

  static const _icons = {WalkPref.nearest: Icons.near_me_outlined, WalkPref.toilets: Icons.wc, WalkPref.dog: Icons.pets, WalkPref.quiet: Icons.volume_off_outlined};

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final p in WalkPref.values)
        FilterChip(
          selected: value.contains(p),
          showCheckmark: false,
          onSelected: (_) => onToggle(p),
          shape: const StadiumBorder(),
          side: BorderSide(color: value.contains(p) ? C.ink : C.chipLine),
          selectedColor: C.ink,
          backgroundColor: Colors.white,
          avatar: Icon(_icons[p], size: 18, color: value.contains(p) ? Colors.white : C.ink),
          labelStyle: TextStyle(fontSize: 15, fontFamily: kBold, fontWeight: FontWeight.w700, color: value.contains(p) ? Colors.white : C.ink),
          label: Text(p.label),
        ),
    ],
  );
}

/// '가장 가까운 길'을 골랐을 때 위치 상태
class _HereNote extends StatelessWidget {
  const _HereNote({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (s.locating) return const _Note(icon: Icons.my_location, text: '내 위치를 확인하고 있어요…');
    final access = s.hereAccess;
    if (s.here == null) {
      final noPermission = access != null && access != LocationAccess.granted;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Note(
          icon: Icons.location_off_outlined,
          text: noPermission ? '위치 권한이 없어 가까운 길을 고를 수 없어요.' : '내 위치를 받지 못해 가까운 길을 고를 수 없어요.',
        ),
        TextButton.icon(
          onPressed: noPermission ? () => s.location.openSettings(access) : s.locate,
          icon: const Icon(Icons.my_location),
          label: Text(noPermission ? '위치 켜기' : '다시 찾기'),
        ),
      ]);
    }
    if (s.demoLocation) return const _Note(icon: Icons.science_outlined, text: '시연 위치(올림픽공원 곰말다리 앞)에서 코스까지 직선거리로 골라요. 실제 위치가 아니에요.');
    return const _Note(icon: Icons.near_me, text: '내 위치에서 코스까지 직선거리로 골라요. 위치는 휴대폰 안에서만 쓰고 보내지 않아요.');
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: C.infoBg, borderRadius: BorderRadius.circular(14)),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 18, color: C.infoFg),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.4, color: C.infoFg))),
    ]),
  );
}

class _BestCard extends StatelessWidget {
  const _BestCard({required this.pick, required this.personal, required this.unsafe, required this.onOpen, required this.onWalk});
  final WalkPick pick;

  /// 선호를 하나라도 골랐는지 ('나에게 맞는 코스')
  final bool personal;
  final bool unsafe;
  final VoidCallback onOpen;
  final VoidCallback onWalk;

  @override
  Widget build(BuildContext context) {
    final c = pick.course;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(color: C.brand, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(personal ? '나에게 맞는 코스' : '가장 추천하는 코스', style: const TextStyle(fontSize: 14, color: C.brandSub)),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
          Text(c.name, style: const TextStyle(fontSize: 30, fontFamily: kBold, fontWeight: FontWeight.w900, color: Colors.white)),
          Text('${c.distanceKm.toStringAsFixed(2)}km · 약 ${walkMinutes(c)}분', style: const TextStyle(fontSize: 16, fontFamily: kBold, fontWeight: FontWeight.w700, color: C.lime)),
        ]),
        const SizedBox(height: 10),
        for (final p in pick.pros) _Bullet(text: p, icon: Icons.check_circle, color: C.lime, textColor: Colors.white),
        for (final p in pick.cons) _Bullet(text: p, icon: Icons.remove_circle_outline, color: C.brandSub, textColor: C.brandSub),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: C.brandSub), minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
              onPressed: onOpen,
              child: const Text('지도 보기', style: TextStyle(fontFamily: kBold, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.onLime, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
              onPressed: onWalk,
              child: Text(unsafe ? '그래도 걷기' : '산책 시작', style: const TextStyle(fontFamily: kBold, fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _CourseRow extends StatelessWidget {
  const _CourseRow({required this.pick, required this.rank, required this.onTap});
  final WalkPick pick;
  final int rank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = pick.course;
    final f = courseFacts[c.id];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          decoration: cardDecoration(),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: rank == 1 ? C.lime : C.soft, shape: BoxShape.circle),
              child: Text('$rank', style: const TextStyle(fontFamily: kBold, fontWeight: FontWeight.w700, color: C.ink)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: const TextStyle(fontSize: 18, fontFamily: kBold, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('${c.distanceKm.toStringAsFixed(2)}km · 걸어서 약 ${walkMinutes(c)}분', style: const TextStyle(fontSize: 13, color: C.body)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  _Fact(icon: Icons.wc, text: f == null ? '화장실 정보 없음' : '화장실 ${f.toilets}곳'),
                  _Fact(icon: Icons.volume_down, text: f == null ? '소음 정보 없음' : (f.nearRoadShare >= 0.1 ? '큰길 옆 구간' : '조용한 편')),
                ]),
                if (c.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _scenery(c.description),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, height: 1.4, color: C.body),
                  ),
                ],
                const SizedBox(height: 6),
                for (final p in pick.pros) _Bullet(text: p, icon: Icons.add_circle_outline, color: C.goodFg),
                for (final p in pick.cons) _Bullet(text: p, icon: Icons.remove_circle_outline, color: C.warnFg),
              ]),
            ),
            const Icon(Icons.chevron_right, color: C.muted),
          ]),
        ),
      ),
    );
  }
}

/// 공식 설명에서 경유지 나열(→)을 빼고 볼거리 문장만
String _scenery(String description) {
  final parts = description.split(RegExp(r'\.\s')).where((p) => !p.contains('→')).toList();
  final text = parts.join('. ').trim();
  return text.isEmpty ? description : (text.endsWith('.') ? text : '$text.');
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: C.soft, borderRadius: BorderRadius.circular(99)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: C.body),
      const SizedBox(width: 4),
      Text(text, style: const TextStyle(fontSize: 12, color: C.body)),
    ]),
  );
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.text, required this.icon, required this.color, this.textColor = C.body});
  final String text;
  final IconData icon;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 16, color: color),
      const SizedBox(width: 6),
      Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.35, color: textColor))),
    ]),
  );
}
