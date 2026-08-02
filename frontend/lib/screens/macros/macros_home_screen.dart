import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/macro_entry.dart';
import '../../services/macro_service.dart';
import 'add_macro_screen.dart';
import 'macro_confirm_screen.dart';
import 'macro_goals_screen.dart';
import 'manual_macro_screen.dart';

class MacrosHomeScreen extends StatefulWidget {
  const MacrosHomeScreen({super.key});

  @override
  State<MacrosHomeScreen> createState() => _MacrosHomeScreenState();
}

class _MacrosHomeScreenState extends State<MacrosHomeScreen> {
  List<MacroEntry> _entries = [];
  bool _loading = true;
  Totals _total = const Totals();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final entries = await context.read<MacroService>().list();
      if (mounted) {
        setState(() {
          _entries = entries;
          _total = entries.fold(
            const Totals(),
            (a, e) => a + e.effectiveTotals,
          );
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Load failed: $e')));
      }
    }
  }

  Future<void> _add() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Take a photo'),
              subtitle: const Text('AI estimates macros from the picture'),
              onTap: () => Navigator.pop(ctx, 'photo'),
            ),
            ListTile(
              leading: const Icon(Icons.search),
              title: const Text('Search generic foods'),
              subtitle: const Text(
                'Pick foods + portion sizes from the food database',
              ),
              onTap: () => Navigator.pop(ctx, 'search'),
            ),
            ListTile(
              leading: const Icon(Icons.chat),
              title: const Text('Describe your meal'),
              subtitle: const Text(
                'Explain how you cooked it; AI does the math',
              ),
              onTap: () => Navigator.pop(ctx, 'describe'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'photo':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddMacroScreen()),
        );
      case 'search':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ManualMacroScreen()),
        );
      case 'describe':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                const ManualMacroScreen(initialMode: ManualMacroMode.describe),
          ),
        );
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Macro tracking'),
        actions: [
          IconButton(
            icon: const Icon(Icons.track_changes),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MacroGoalsScreen()),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_a_photo),
        label: const Text('Log a meal'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Text(
                            'Today: ${_total.calories.round()} kcal',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          _row('Protein', _total.protein, 'g'),
                          _row('Carbs', _total.carbs, 'g'),
                          _row('Fat', _total.fat, 'g'),
                        ],
                      ),
                    ),
                  ),
                  if (_entries.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('No meals logged today yet')),
                    )
                  else
                    for (final e in _entries)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Text(e.mealType[0].toUpperCase()),
                          ),
                          title: Text(
                            '${e.effectiveTotals.calories.round()} kcal  •  ${e.mealType}',
                          ),
                          subtitle: Text(
                            '${e.effectiveTotals.protein.round()}g P  ${e.effectiveTotals.carbs.round()}g C  ${e.effectiveTotals.fat.round()}g F'
                            '${e.items.isNotEmpty ? '  •  ${e.items.map((i) => i.name).take(3).join(', ')}' : ''}'
                            '${e.correctedTotals != null ? '  •  corrected' : ''}',
                          ),
                          isThreeLine: true,
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MacroConfirmScreen(entry: e),
                              ),
                            );
                            _load();
                          },
                        ),
                      ),
                ],
              ),
            ),
    );
  }

  Widget _row(String label, double v, String suffix) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [Text(label), Text('${v.round()}$suffix')],
    ),
  );
}
