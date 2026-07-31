import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/workout.dart';
import '../../services/workout_service.dart';
import 'workout_edit_screen.dart';

class WorkoutHomeScreen extends StatefulWidget {
  const WorkoutHomeScreen({super.key});

  @override
  State<WorkoutHomeScreen> createState() => _WorkoutHomeScreenState();
}

class _WorkoutHomeScreenState extends State<WorkoutHomeScreen> {
  List<WorkoutSession> _sessions = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final sessions = await context.read<WorkoutService>().list();
      if (mounted) {
        setState(() {
          _sessions = sessions;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Load failed: $e')));
      }
    }
  }

  Future<void> _add() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => WorkoutEditScreen(existing: null)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Workout logging')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Log workout'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _sessions.isEmpty
                  ? ListView(children: const [Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No workouts logged yet')))])
                  : ListView(
                      children: [
                        for (final s in _sessions)
                          Card(
                            child: ListTile(
                              leading: const CircleAvatar(child: Icon(Icons.fitness_center)),
                              title: Text('${s.exercises.length} exercises  •  ${s.exercises.fold<int>(0, (a, e) => a + e.sets.length)} sets'),
                              subtitle: Text(
                                s.exercises.map((e) => e.name).join(', '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () async {
                                await Navigator.push(context, MaterialPageRoute(builder: (_) => WorkoutEditScreen(existing: s)));
                                _load();
                              },
                            ),
                          ),
                      ],
                    ),
            ),
    );
  }
}
