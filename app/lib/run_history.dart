// 러닝·산책 기록: 폰 안의 SQLite 에만 저장한다 (서버로 보내지 않음).
//
// - 저장 항목: 시작 시각, 러닝/산책, 코스(계획) 이름, 거리, 걸린 시간, 목표 거리
// - 지나온 길(위치 좌표)은 저장하지 않는다. 위치정보를 기기에 쌓아 두지 않기 위함이다.
// - 위치 기록이 없으면 거리는 null (지어내지 않음) → 화면에서 '시간만'으로 보여준다.
import 'package:sqflite/sqflite.dart';

class RunRecord {
  const RunRecord({
    this.id,
    required this.startedAt,
    required this.walking,
    required this.title,
    required this.duration,
    this.meters,
    this.targetKm,
  });

  final int? id;
  final DateTime startedAt;
  final bool walking;

  /// '연인의 길 1바퀴 + 0.7km 더' 처럼 무엇을 달렸는지 한 줄
  final String title;
  final Duration duration;

  /// GPS로 잰 거리 (위치 기록이 없으면 null)
  final double? meters;
  final double? targetKm;

  double? get km => meters == null ? null : meters! / 1000;

  /// km당 평균 페이스. 50m 미만이면 값이 튀어서 계산하지 않는다 (RunTracker 와 같은 기준).
  Duration? get pacePerKm {
    final m = meters;
    if (m == null || m < 50) return null;
    return Duration(milliseconds: (duration.inMilliseconds / (m / 1000)).round());
  }

  Map<String, Object?> toRow() => {
        'started_at': startedAt.toIso8601String(),
        'kind': walking ? 'walk' : 'run',
        'title': title,
        'duration_ms': duration.inMilliseconds,
        'meters': meters,
        'target_km': targetKm,
      };

  static RunRecord fromRow(Map<String, Object?> r) => RunRecord(
        id: r['id'] as int?,
        startedAt: DateTime.parse(r['started_at'] as String),
        walking: r['kind'] == 'walk',
        title: r['title'] as String,
        duration: Duration(milliseconds: r['duration_ms'] as int),
        meters: (r['meters'] as num?)?.toDouble(),
        targetKm: (r['target_km'] as num?)?.toDouble(),
      );

  RunRecord withId(int id) =>
      RunRecord(id: id, startedAt: startedAt, walking: walking, title: title, duration: duration, meters: meters, targetKm: targetKm);
}

/// 너무 짧은 기록은 저장하지 않는다: 1분 미만이면서 50m 도 안 움직였으면 잘못 누른 것으로 본다 (초기 설계값).
bool worthSaving(Duration elapsed, double? meters) => elapsed >= const Duration(minutes: 1) || (meters ?? 0) >= 50;

/// 기록 저장소. 앱은 SqliteRunHistory, 테스트는 MemoryRunHistory 를 쓴다.
abstract interface class RunHistory {
  /// 최근 기록이 앞에 오도록
  Future<List<RunRecord>> all();
  Future<RunRecord> add(RunRecord r);
  Future<void> remove(int id);
}

class SqliteRunHistory implements RunHistory {
  Database? _db;

  Future<Database> _open() async => _db ??= await openDatabase(
        '${await getDatabasesPath()}/olpark_run.db',
        version: 1,
        onCreate: (db, _) => db.execute('''
          CREATE TABLE runs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            started_at TEXT NOT NULL,
            kind TEXT NOT NULL,
            title TEXT NOT NULL,
            duration_ms INTEGER NOT NULL,
            meters REAL,
            target_km REAL
          )'''),
      );

  @override
  Future<List<RunRecord>> all() async {
    final rows = await (await _open()).query('runs', orderBy: 'started_at DESC');
    return rows.map(RunRecord.fromRow).toList();
  }

  @override
  Future<RunRecord> add(RunRecord r) async {
    final id = await (await _open()).insert('runs', r.toRow());
    return r.withId(id);
  }

  @override
  Future<void> remove(int id) async {
    await (await _open()).delete('runs', where: 'id = ?', whereArgs: [id]);
  }
}

/// 메모리에만 두는 저장소 (테스트용)
class MemoryRunHistory implements RunHistory {
  final _rows = <RunRecord>[];
  int _next = 1;

  @override
  Future<List<RunRecord>> all() async => [..._rows]..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  @override
  Future<RunRecord> add(RunRecord r) async {
    final saved = r.withId(_next++);
    _rows.add(saved);
    return saved;
  }

  @override
  Future<void> remove(int id) async => _rows.removeWhere((r) => r.id == id);
}

/// 기간 합계 (이번 주·이번 달)
class Totals {
  const Totals(this.count, this.km, this.duration);
  final int count;
  final double km;
  final Duration duration;

  static Totals of(Iterable<RunRecord> records) => Totals(
        records.length,
        records.fold(0.0, (s, r) => s + (r.km ?? 0)),
        records.fold(Duration.zero, (s, r) => s + r.duration),
      );
}

/// 이번 주(월요일 0시부터) 기록
Iterable<RunRecord> thisWeek(List<RunRecord> all, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final monday = today.subtract(Duration(days: today.weekday - DateTime.monday));
  return all.where((r) => !r.startedAt.isBefore(monday));
}

/// 이번 달(1일 0시부터) 기록
Iterable<RunRecord> thisMonth(List<RunRecord> all, DateTime now) {
  final first = DateTime(now.year, now.month);
  return all.where((r) => !r.startedAt.isBefore(first));
}
