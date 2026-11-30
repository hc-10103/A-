import 'package:flutter_test/flutter_test.dart';
import 'package:olpark_run/run_history.dart';

RunRecord _r(DateTime at, {double? meters = 3000, int minutes = 18, bool walking = false}) =>
    RunRecord(startedAt: at, walking: walking, title: '연인의 길 4.29km', duration: Duration(minutes: minutes), meters: meters, targetKm: 4.29);

void main() {
  test('pace comes from distance and time; no distance means no pace', () {
    expect(_r(DateTime(2026, 12, 1)).pacePerKm, const Duration(minutes: 6));
    expect(_r(DateTime(2026, 12, 1), meters: null).pacePerKm, isNull);
    expect(_r(DateTime(2026, 12, 1), meters: 30).pacePerKm, isNull); // 50m 미만은 값이 튀어서 계산 안 함
  });

  test('very short sessions are not worth saving', () {
    expect(worthSaving(const Duration(seconds: 20), null), isFalse);
    expect(worthSaving(const Duration(seconds: 20), 10), isFalse);
    expect(worthSaving(const Duration(seconds: 20), 200), isTrue);
    expect(worthSaving(const Duration(minutes: 1), null), isTrue);
  });

  test('row round trip keeps every field, including a missing distance', () {
    final a = _r(DateTime(2026, 12, 1, 19, 5), walking: true);
    final b = RunRecord.fromRow({...a.toRow(), 'id': 7});
    expect(b.id, 7);
    expect(b.startedAt, a.startedAt);
    expect(b.walking, isTrue);
    expect(b.title, a.title);
    expect(b.duration, a.duration);
    expect(b.meters, a.meters);
    expect(b.targetKm, a.targetKm);
    expect(RunRecord.fromRow({..._r(DateTime(2026, 12, 1), meters: null).toRow(), 'id': 1}).meters, isNull);
  });

  test('this week starts on Monday, this month on the 1st', () {
    final now = DateTime(2026, 12, 3, 12); // 목요일
    final all = [
      _r(DateTime(2026, 12, 3, 7)), // 이번 주·이번 달
      _r(DateTime(2026, 11, 30, 6)), // 월요일 → 이번 주, 지난달
      _r(DateTime(2026, 11, 29, 23)), // 지난 일요일 → 둘 다 아님
      _r(DateTime(2026, 12, 1, 8), meters: null), // 이번 주·이번 달, 거리 없음
    ];
    final week = Totals.of(thisWeek(all, now));
    expect(week.count, 3);
    expect(week.km, closeTo(6.0, 1e-9)); // 거리 없는 기록은 거리 합계에서 뺀다
    expect(week.duration, const Duration(minutes: 54));
    final month = Totals.of(thisMonth(all, now));
    expect(month.count, 2);
    expect(month.km, closeTo(3.0, 1e-9));
  });

  test('memory store lists newest first and removes by id', () async {
    final h = MemoryRunHistory();
    final old = await h.add(_r(DateTime(2026, 11, 1)));
    final recent = await h.add(_r(DateTime(2026, 12, 1)));
    expect((await h.all()).map((r) => r.id), [recent.id, old.id]);
    await h.remove(old.id!);
    expect((await h.all()).map((r) => r.id), [recent.id]);
  });
}
