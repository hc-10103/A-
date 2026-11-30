// 추천·행사·상태 카드 (산책 탭에서 쓴다). 혼잡도는 항상 공원 전체 기준, 점수는 초기 설계값.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import 'info_sheet.dart';

BoxDecoration cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(20),
  boxShadow: const [BoxShadow(color: Color(0x14111613), blurRadius: 12, offset: Offset(0, 2))],
);

/// 카드에 한 줄로 보여 줄 주의사항. '혼잡도는 공원 전체 기준' 고지는 조건 칩('공원 전체 …')과
/// 추천 기준 카드에 이미 있으니 빼고, 나머지(영하·심야·공연 등)만 보인다. 상세 시트에는 전부 나온다.
List<String> shownCautions(TimeRecommendation rec) => rec.cautions.where((c) => !c.startsWith('혼잡도는 공원 전체 기준')).toList();

class RecommendationCard extends StatelessWidget {
  const RecommendationCard({super.key, required this.rec, required this.activity, required this.onTap});
  final TimeRecommendation rec;
  final Activity activity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final verb = activity == Activity.run ? '달리기' : '걷기';
    final sentence = switch (rec.rating) {
      '좋음' => '${rec.timeLabel}에 $verb 좋아요',
      '보통' => '${rec.timeLabel}, 괜찮아요',
      _ => '${rec.timeLabel}, 조심해서 다녀오세요',
    };
    final rc = ratingColors(rec.rating);
    final c = rec.conditions;
    final cautions = shownCautions(rec);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('오늘의 추천', style: TextStyle(fontSize: 14, color: C.muted)),
              Text(
                sentence,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 22, height: 1.3, fontFamily: kBold, fontWeight: FontWeight.w900),
              ),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: rc.bg, borderRadius: BorderRadius.circular(99)),
                    child: Text(
                      '${rec.rating} · ${rec.score}점',
                      style: TextStyle(fontSize: 13, fontFamily: kBold, fontWeight: FontWeight.w700, color: rc.fg),
                    ),
                  ),
                  CondChip(Icons.wb_sunny_outlined, c.weather ?? '날씨 정보 없음'),
                  CondChip(Icons.air, c.airQuality == null ? '대기 정보 없음' : '대기 ${c.airQuality}'),
                  CondChip(Icons.groups_outlined, c.parkCrowding == null ? '혼잡 정보 없음' : '공원 전체 ${c.parkCrowding}'),
                ],
              ),
              if (cautions.isNotEmpty)
                Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 18, color: C.warnFg),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        cautions.length > 1 ? '${cautions.first} 외 ${cautions.length - 1}건' : cautions.first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: C.warnFg),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class CondChip extends StatelessWidget {
  const CondChip(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18),
      const SizedBox(width: 4),
      Text(text, style: const TextStyle(fontSize: 14)),
    ],
  );
}

class EventsCard extends StatelessWidget {
  const EventsCard({super.key, required this.events, required this.onTap});
  final List<ParkEvent> events;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final e = events.isEmpty ? null : events.first;
    final when = e == null ? '' : [e.startTime, if (e.endTime != null) '~${e.endTime}'].whereType<String>().join();
    return IconCard(
      icon: Icons.event,
      bg: C.warnBg,
      fg: C.warnFg,
      label: e == null ? '오늘 공원 소식' : '오늘 공원 소식${e.isSample ? ' (샘플)' : ''}${events.length > 1 ? ' · ${events.length}건' : ''}',
      title: e == null ? '등록된 행사·공지가 없어요' : '${when.isEmpty ? '' : '$when '}${e.title}',
      body: e == null ? null : (events.length > 1 ? '눌러서 ${events.length}건 모두 보기 · 주의 정보예요' : '행사는 주의 정보예요. 코스가 붐빈다는 뜻은 아니에요.'),
      onTap: onTap,
    );
  }
}

class IconCard extends StatelessWidget {
  const IconCard({super.key, required this.icon, required this.bg, required this.fg, required this.label, required this.title, this.body, this.onTap});
  final IconData icon;
  final Color bg;
  final Color fg;
  final String label;
  final String title;
  final String? body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        padding: const EdgeInsets.all(18),
        decoration: cardDecoration(),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
              child: Icon(icon, color: fg, size: 30),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 13, color: C.muted)),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, height: 1.35, fontFamily: kBold, fontWeight: FontWeight.w900),
                  ),
                  if (body != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      body!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, height: 1.4, color: C.body),
                    ),
                  ],
                ],
              ),
            ),
            if (onTap != null) const Icon(Icons.chevron_right, color: C.muted),
          ],
        ),
      ),
    ),
  );
}

/// 카드를 누르면 뜨는 상세 목록 (추천 이유·주의사항, 행사 목록)
class SheetList extends StatelessWidget {
  const SheetList({super.key, required this.title, required this.sections, required this.footer});
  final String title;
  final List<(String, IconData, Color, List<String>)> sections;
  final String footer;

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.6,
    maxChildSize: 0.92,
    builder: (c, scroll) => ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        Text(
          title,
          style: const TextStyle(fontFamily: kBold, fontSize: 22, fontWeight: FontWeight.w700),
        ),
        for (final (label, icon, color, items) in sections)
          if (items.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              label,
              style: const TextStyle(fontFamily: kBold, fontSize: 14, fontWeight: FontWeight.w700, color: C.muted),
            ),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 20, color: color),
                    const SizedBox(width: 10),
                    Expanded(child: Text(item, style: const TextStyle(fontSize: 15, height: 1.45))),
                  ],
                ),
              ),
          ],
        const SizedBox(height: 24),
        Text(footer, style: const TextStyle(fontSize: 13, height: 1.4, color: C.muted)),
      ],
    ),
  );
}

class SourcesLine extends StatelessWidget {
  const SourcesLine({super.key, required this.data});
  final RecommendationResponse data;

  @override
  Widget build(BuildContext context) {
    final src = data.sources.isEmpty ? '출처 없음' : data.sources.first.name;
    final t = DateTime.tryParse(data.generatedAt)?.toLocal();
    final time = t == null ? '' : ' · ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} 기준';
    final status = switch (data.dataStatus) {
      'sample' => '샘플 데이터',
      'partial' => '일부 데이터만',
      'unavailable' => '데이터 없음',
      _ => '실시간',
    };
    return Center(
      child: TextButton.icon(
        onPressed: () => showInfoSheet(context, null, data: data),
        icon: const Icon(Icons.info_outline, size: 16, color: C.muted),
        // 샘플 모드는 출처 이름이 이미 '샘플 데이터'라 상태를 다시 붙이지 않는다
        label: Text(
          '${data.dataStatus == 'sample' ? '' : '$status · '}$src$time',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: C.muted),
        ),
      ),
    );
  }
}

class StatusCard extends StatelessWidget {
  const StatusCard({super.key, required this.icon, required this.title, this.body, this.child});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: C.muted, size: 32),
        const SizedBox(height: 12),
        Text(
          title,
          style: const TextStyle(fontSize: 20, fontFamily: kBold, fontWeight: FontWeight.w900),
        ),
        if (body != null) ...[const SizedBox(height: 6), Text(body!, style: const TextStyle(fontSize: 15, height: 1.5, color: C.body))],
        if (child != null) ...[const SizedBox(height: 16), child!],
      ],
    ),
  );
}

/// 맨 앞 추천이 '야외운동 비권장'일 때: 점수보다 안전 안내가 먼저.
class SafetyView extends StatelessWidget {
  const SafetyView({super.key, required this.data, this.onOpenGoal});
  final RecommendationResponse data;
  final VoidCallback? onOpenGoal;

  @override
  Widget build(BuildContext context) {
    final top = data.top!;
    final alt = data.safeAlternative;
    final reason = top.reasons.isEmpty ? '안전 기준에 해당하는 조건이 있어요.' : top.reasons.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            decoration: BoxDecoration(color: C.dangerBg, borderRadius: BorderRadius.circular(24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                  child: const Icon(Icons.umbrella, color: C.dangerIcon, size: 30),
                ),
                const SizedBox(height: 14),
                Text(
                  '${top.timeLabel}에는 쉬어가요',
                  style: const TextStyle(fontSize: 26, height: 1.3, fontFamily: kBold, fontWeight: FontWeight.w900, color: C.dangerFg),
                ),
                const SizedBox(height: 6),
                Text('$reason 점수와 상관없이 안전을 먼저 봐요.', style: const TextStyle(fontSize: 16, height: 1.5, color: C.dangerFg)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (alt != null)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('대신 이때는 어때요?', style: TextStyle(fontSize: 14, color: C.muted)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        alt.timeLabel,
                        style: const TextStyle(fontSize: 24, fontFamily: kBold, fontWeight: FontWeight.w900),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: ratingColors(alt.rating).bg, borderRadius: BorderRadius.circular(99)),
                      child: Text(
                        '${alt.rating} · ${alt.score}점',
                        style: TextStyle(fontSize: 13, fontFamily: kBold, fontWeight: FontWeight.w700, color: ratingColors(alt.rating).fg),
                      ),
                    ),
                  ],
                ),
                if (alt.reasons.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(alt.reasons.take(2).join(' · '), style: const TextStyle(fontSize: 15, color: C.body)),
                ],
              ],
            ),
          )
        else
          const StatusCard(icon: Icons.home_outlined, title: '확인한 모든 시간대가 비권장이에요', body: '오늘은 실내 운동을 고려해 주세요.'),
        const SizedBox(height: 24),
        if (onOpenGoal != null)
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: C.ink, minimumSize: const Size.fromHeight(60), shape: const StadiumBorder()),
          onPressed: onOpenGoal,
          icon: const Icon(Icons.schedule),
          label: const Text(
            '다른 시간 고르기',
            style: TextStyle(fontSize: 17, fontFamily: kBold, fontWeight: FontWeight.w700),
          ),
        ),
        SourcesLine(data: data),
        const SizedBox(height: 24),
      ],
    );
  }
}
