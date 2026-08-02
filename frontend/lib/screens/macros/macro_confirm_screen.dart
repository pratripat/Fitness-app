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
  static const _scaleOptions = <double>[0.5, 1.0, 1.5, 2.0];

  late final Totals _base = widget.entry.effectiveTotals;
  late final _controllers = {
    'calories': TextEditingController(text: _base.calories.round().toString()),
    'protein': TextEditingController(text: _base.protein.round().toString()),
    'carbs': TextEditingController(text: _base.carbs.round().toString()),
    'fat': TextEditingController(text: _base.fat.round().toString()),
  };
  bool _saving = false;
  bool _applying = false;

  /// Currently selected serving-size multiplier, or null once the user edits
  /// a field by hand (custom values).
  double? _multiplier = 1.0;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  double _v(String k) => double.tryParse(_controllers[k]!.text) ?? 0;

  void _applyMultiplier(double m) {
    _applying = true;
    setState(() {
      _multiplier = m;
      final scaled = _base.scaledBy(m);
      _controllers['calories']!.text = scaled.calories.round().toString();
      _controllers['protein']!.text = scaled.protein.round().toString();
      _controllers['carbs']!.text = scaled.carbs.round().toString();
      _controllers['fat']!.text = scaled.fat.round().toString();
    });
    _applying = false;
  }

  void _onFieldEdited(String key) {
    if (_applying) return;
    if (_multiplier != null) {
      setState(() => _multiplier = null);
    }
  }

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
          if (e.confidence.isUncertain)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        e.confidence.level == 'uncertain_portion'
                            ? 'It was hard to judge the portion size from this photo. Use the serving-size buttons below if the amount looks off.'
                            : 'It was not sure what dish this is — please check the items and totals.',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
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
          Text('Serving size', style: Theme.of(context).textTheme.titleMedium),
          Text('Did the photo show more or less than one normal serving?',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final m in _scaleOptions)
                ChoiceChip(
                  label: Text('${_fmt(m)}x'),
                  selected: _multiplier == m,
                  onSelected: (_) => _applyMultiplier(m),
                ),
              ChoiceChip(
                label: const Text('custom'),
                selected: _multiplier == null,
                onSelected: (_) => _applyMultiplier(1.0),
              ),
            ],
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
          onChanged: (_) => _onFieldEdited(key),
          decoration: InputDecoration(labelText: label, isDense: true),
        ),
      );

  static String _fmt(double m) => m == m.roundToDouble() ? m.round().toString() : m.toString();
}
