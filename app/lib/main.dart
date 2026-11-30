import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'course_facts.dart';
import 'models.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/route_screen.dart';
import 'screens/run_screen.dart';
import 'screens/walk_screen.dart';
import 'theme.dart';

void main() => runApp(OlparkRunApp(state: AppState()..load()));

class OlparkRunApp extends StatelessWidget {
  const OlparkRunApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'OLPARK RUN',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: AppShell(state: state),
      );
}

/// 하단 탭: 러닝(바로 달리기) / 산책(코스 비교·추천) / 기록
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.state});
  final AppState state;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;

  void _run(RunPlan plan) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => RunScreen(course: plan.course, location: widget.state.location, targetKm: plan.targetKm, planLabel: plan.label, free: plan.free, onSave: widget.state.saveRecord),
    ),
  );

  void _walk(Course course) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => RunScreen(course: course, location: widget.state.location, walking: true, onSave: widget.state.saveRecord)));

  void _openCourse(Course course) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(body: RouteScreen(state: widget.state, initialCourseId: course.id, walking: true, onStart: _walk)),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _tab, children: [
          HomeScreen(state: widget.state, onRun: _run),
          WalkScreen(state: widget.state, onOpenCourse: _openCourse, onWalk: _walk),
          HistoryScreen(state: widget.state),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.directions_run_outlined), selectedIcon: Icon(Icons.directions_run), label: '러닝'),
            NavigationDestination(icon: Icon(Icons.directions_walk_outlined), selectedIcon: Icon(Icons.directions_walk), label: '산책'),
            NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: '기록'),
          ],
        ),
      );
}
