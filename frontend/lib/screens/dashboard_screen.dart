import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/macro_entry.dart';
import '../services/auth_service.dart';
import '../services/macro_service.dart';
import 'form/form_home_screen.dart';
import 'macros/macros_home_screen.dart';
import 'overview/overview_screen.dart';
import 'workouts/workout_home_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<MacroEntry> _today = [];
  Totals _totals = const Totals();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final entries = await context.read<MacroService>().list();
      final totals = entries.fold(const Totals(), (a, e) => a + e.effectiveTotals);
      if (mounted) {
        setState(() {
          _today = entries;
          _totals = totals;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not load today: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final goals = auth.user?.macroGoals['daily'] as Map<String, dynamic>? ?? {};
    final goalCal = (goals['calories'] as num?)?.toDouble() ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('FitTrack AI'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthService>().logout(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Hi ${auth.user?.name.isNotEmpty == true ? auth.user!.name : auth.user?.email ?? ''}',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            if (_loading)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Today\'s macros', style: Theme.of(context).textTheme.titleMedium),
                          Text('${_today.length} meals'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _macroRow('Calories', _totals.calories, goalCal),
                      _macroRow('Protein', _totals.protein, (goals['protein'] as num?)?.toDouble() ?? 0, suffix: 'g'),
                      _macroRow('Carbs', _totals.carbs, (goals['carbs'] as num?)?.toDouble() ?? 0, suffix: 'g'),
                      _macroRow('Fat', _totals.fat, (goals['fat'] as num?)?.toDouble() ?? 0, suffix: 'g'),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 4),
            _featureCard(Icons.restaurant, 'Macro tracking', 'Photo a meal → AI estimates macros', () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const MacrosHomeScreen()));
            }),
            _featureCard(Icons.fitness_center, 'Workout logging', 'Log exercises, sets, reps & weight', () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkoutHomeScreen()));
            }),
            _featureCard(Icons.self_improvement, 'AI form coach', 'On-device pose + live voice cues', () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const FormHomeScreen()));
            }),
            _featureCard(Icons.insights, 'AI overview', 'Unified daily/weekly insights', () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const OverviewScreen()));
            }),
          ],
        ),
      ),
    );
  }

  Widget _macroRow(String label, double value, double goal, {String suffix = ''}) {
    final pct = goal > 0 ? (value / goal) : 0.0;
    final color = pct > 1.05 ? Colors.orange : (pct >= 0.8 ? Colors.green : Colors.blueGrey);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 80, child: Text(label)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: pct.clamp(0, 1), minHeight: 8, color: color, backgroundColor: color.withValues(alpha: 0.15)),
            ),
          ),
          SizedBox(width: 12),
          Text('${value.round()}$suffix${goal > 0 ? ' / ${goal.round()}' : ''}'),
        ],
      ),
    );
  }

  Widget _featureCard(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Icon(icon)),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
