// 기록 탭: 폰에 저장한 러닝·산책 기록 (시간·거리·페이스). 지나온 길은 저장하지 않는다.
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../run_history.dart';
import '../run_tracker.dart';
import '../theme.dart';
import '../widgets/cards.dart';

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

String formatRecordDate(DateTime t) =>
    '${t.month}월 ${t.day}일 (${_weekdays[t.weekday - 1]}) ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.state, this.now});
  final AppState state;

  /// 이번 주·이번 달 기준 시각 (테스트용). 없으면 지금.
  final DateTime Function()? now;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.state.historyLoaded == null) widget.state.loadHistory();
  }

  Future<void> _open(RunRecord r) async {
    final delete = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(r.title, style: const TextStyle(fontSize: 20, fontFamily: kBold, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('${r.walking ? '산책' : '러닝'} · ${formatRecordDate(r.startedAt)}', style: const TextStyle(fontSize: 14, color: C.muted)),
          const SizedBox(height: 16),
          _Line('거리', r.km == null ? '위치 기록 없음' : '${r.km!.toStringAsFixed(2)} km'),
          _Line('시간', formatDuration(r.duration)),
          _Line('평균 페이스', r.pacePerKm == null ? '—' : '${formatPace(r.pacePerKm)} /km'),
          if (r.targetKm != null) _Line('목표', '${r.targetKm!.toStringAsFixed(2)} km'),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: C.dangerIcon, minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
            onPressed: () => Navigator.pop(c, true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('이 기록 지우기', style: TextStyle(fontFamily: kBold, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
    if (delete == true && mounted) {
      await widget.state.deleteRecord(r);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('기록을 지웠어요')));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.state,
        builder: (context, _) {
          final s = widget.state;
          final now = (widget.now ?? DateTime.now)();
          return SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 0, 12),
                  child: Text('기록', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontFamily: kBold, fontWeight: FontWeight.w900, fontSize: 34)),
                ),
                if (s.historyError)
                  const StatusCard(icon: Icons.error_outline, title: '기록을 불러오지 못했어요', body: '앱을 다시 열어 주세요.')
                else if (s.historyLoaded == null)
                  const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                else if (s.records.isEmpty)
                  const StatusCard(
                    icon: Icons.directions_run,
                    title: '아직 기록이 없어요',
                    body: '러닝이나 산책을 끝내면 시간·거리·페이스가 여기에 쌓여요. 기록은 이 폰에만 저장돼요.',
                  )
                else ...[
                  Row(children: [
                    Expanded(child: _TotalCard(label: '이번 주', totals: Totals.of(thisWeek(s.records, now)))),
                    const SizedBox(width: 12),
                    Expanded(child: _TotalCard(label: '이번 달', totals: Totals.of(thisMonth(s.records, now)))),
                  ]),
                  const SizedBox(height: 24),
                  const Text('지난 기록', style: TextStyle(fontSize: 20, fontFamily: kBold, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  const Text('누르면 자세히 보거나 지울 수 있어요', style: TextStyle(fontSize: 13, color: C.muted)),
                  const SizedBox(height: 12),
                  for (final r in s.records) ...[_RecordTile(record: r, onTap: () => _open(r)), const SizedBox(height: 8)],
                ],
              ],
            ),
          );
        },
      );
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.label, required this.totals});
  final String label;
  final Totals totals;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: cardDecoration(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 14, fontFamily: kBold, fontWeight: FontWeight.w700, color: C.body)),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text('${totals.km.toStringAsFixed(1)} km', style: numStyle(30, color: C.ink)),
          ),
          const SizedBox(height: 6),
          Text('${totals.count}회 · ${formatDuration(totals.duration)}', style: const TextStyle(fontSize: 13, color: C.muted)),
        ]),
      );
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record, required this.onTap});
  final RunRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = record;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: C.goodBg,
              child: Icon(r.walking ? Icons.directions_walk : Icons.directions_run, color: C.goodFg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontFamily: kBold, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(formatRecordDate(r.startedAt), style: const TextStyle(fontSize: 13, color: C.muted)),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(r.km == null ? '시간만' : '${r.km!.toStringAsFixed(2)} km', style: numStyle(18, color: C.ink)),
              const SizedBox(height: 4),
              Text(
                r.pacePerKm == null ? formatDuration(r.duration) : '${formatDuration(r.duration)} · ${formatPace(r.pacePerKm)}',
                style: const TextStyle(fontSize: 12, color: C.muted),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 96, child: Text(label, style: const TextStyle(color: C.muted))),
          Expanded(child: Text(value, style: const TextStyle(fontFamily: kBold, fontWeight: FontWeight.w700))),
        ]),
      );
}
