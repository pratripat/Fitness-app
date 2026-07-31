import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/form_service.dart';
import '../../services/pose/rule_engine.dart';
import '../../models/form_session.dart';
import 'live_form_screen.dart';

const kExerciseIcons = <String, IconData>{
  'squat': Icons.airline_seat_legroom_extra,
  'deadlift': Icons.straighten,
  'bench_press': Icons.sports_gymnastics,
  'overhead_press': Icons.waving_hand,
  'barbell_row': Icons.directions_boat,
  'bicep_curl': Icons.fitness_center,
};

class FormHomeScreen extends StatefulWidget {
  const FormHomeScreen({super.key});

  @override
  State<FormHomeScreen> createState() => _FormHomeScreenState();
}

class _FormHomeScreenState extends State<FormHomeScreen> {
  List<FormSession> _past = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final sessions = await context.read<FormService>().list();
      if (mounted) {
        setState(() {
          _past = sessions;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI Form Coach')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Pick a lift. Point the camera at your full body — pose detection runs '
                'entirely on-device and gives real-time voice feedback.'),
          ),
          for (final ex in kExercises)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Icon(kExerciseIcons[ex])),
                title: Text(_titleCase(ex)),
                subtitle: Text('Live pose analysis + coaching cues'),
                trailing: const Icon(Icons.videocam),
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => LiveFormScreen(exercise: ex)));
                  _load();
                },
              ),
            ),
          const Divider(height: 32),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text('Recent sessions', style: Theme.of(context).textTheme.titleMedium),
          ),
          if (_loading)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else if (_past.isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No form sessions yet')))
          else
            for (final s in _past)
              Card(
                child: ListTile(
                  leading: Icon(kExerciseIcons[s.exerciseType]),
                  title: Text('${_titleCase(s.exerciseType)} — ${s.repCount} reps'),
                  subtitle: Text(
                    '${s.durationSec}s  •  ${s.repSummaries.where((r) => r.rating == 'bad').length} bad / ${s.repSummaries.where((r) => r.rating == 'warning').length} warn'
                    '${s.llmCoachingNotes.isNotEmpty ? '  •  "${s.llmCoachingNotes}"' : ''}',
                  ),
                ),
              ),
        ],
      ),
    );
  }

  String _titleCase(String s) => s.split('_').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
}
