import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/macro_entry.dart';
import '../../services/macro_service.dart';

/// Editable confirmation screen: shows the LLM's itemized estimate and lets
/// the user correct the totals before saving to the unified daily log.
class MacroConfirmScreen extends StatefulWidget {
  final MacroEntry entry;
  const MacroConfirmScreen({super.key, required this.entry});

  @override
  State<MacroConfirmScreen> createState() => _MacroConfirmScreenState();
}

class _MacroConfirmScreenState extends State<MacroConfirmScreen> {
  late final _controllers = {
    'calories': TextEditingController(text: widget.entry.totals.calories.round().toString()),
    'protein': TextEditingController(text: widget.entry.totals.protein.round().toString()),
    'carbs': TextEditingController(text: widget.entry.totals.carbs.round().toString()),
    'fat': TextEditingController(text: widget.entry.totals.fat.round().toString()),
  };
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  double _v(String k) => double.tryParse(_controllers[k]!.text) ?? 0;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context.read<MacroService>().update(
            widget.entry.id,
            correctedTotals: Totals(calories: _v('calories'), protein: _v('protein'), carbs: _v('carbs'), fat: _v('fat')),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm macros')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('AI estimate (${e.items.length} items)', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (e.items.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No items detected — enter values manually.')))
          else
            Card(
              child: Column(
                children: [
                  for (final item in e.items)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.fastfood, size: 20),
                      title: Text(item.name),
                      subtitle: Text('${item.calories.round()} kcal  ${item.protein.round()}g P  ${item.carbs.round()}g C  ${item.fat.round()}g F'),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Text('Corrected totals (if the estimate is off)', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _field('Calories (kcal)', 'calories'),
                  _field('Protein (g)', 'protein'),
                  _field('Carbs (g)', 'carbs'),
                  _field('Fat (g)', 'fat'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check),
            label: _saving ? const CircularProgressIndicator(strokeWidth: 2) : const Text('Save to daily log'),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, String key) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TextField(
          controller: _controllers[key],
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: label, isDense: true),
        ),
      );
}
