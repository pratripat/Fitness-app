import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/food_estimate.dart';
import '../../models/macro_entry.dart';
import '../../services/macro_service.dart';

enum ManualMacroMode { search, describe }

class ManualMacroScreen extends StatefulWidget {
  final ManualMacroMode initialMode;
  const ManualMacroScreen({super.key, this.initialMode = ManualMacroMode.search});

  @override
  State<ManualMacroScreen> createState() => _ManualMacroScreenState();
}

class _ManualMacroScreenState extends State<ManualMacroScreen> {
  late ManualMacroMode _mode = widget.initialMode;
  String _mealType = 'lunch';

  // Search mode
  final _searchCtrl = TextEditingController();
  List<FoodSearchResult> _results = [];
  final List<MealSelection> _selected = [];
  bool _searching = false;

  // Describe mode
  final _descCtrl = TextEditingController();
  final _correctionCtrl = TextEditingController();
  FoodEstimate? _estimate;
  bool _estimating = false;
  bool _recalculating = false;
  bool _showCorrection = false;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _descCtrl.dispose();
    _correctionCtrl.dispose();
    super.dispose();
  }

  Totals get _selectionTotals => _selected.fold(const Totals(), (a, s) => a + s.totals);

  Future<void> _search() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await context.read<MacroService>().searchFoods(q);
      if (mounted) setState(() => _results = results);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _addFood(FoodSearchResult food) async {
    final grams = await _promptGrams(food, 100);
    if (grams == null || !mounted) return;
    setState(() => _selected.add(MealSelection(food, grams)));
  }

  Future<int?> _promptGrams(FoodSearchResult food, int initial) async {
    final ctrl = TextEditingController(text: '$initial');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(food.name),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Portion (grams)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text)),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    return v == null ? null : (v > 0 ? v : null);
  }

  Future<void> _estimateMeal() async {
    final desc = _descCtrl.text.trim();
    if (desc.isEmpty) return;
    setState(() {
      _estimating = true;
      _error = null;
    });
    try {
      final service = context.read<MacroService>();
      final est = _recalculating && _estimate != null
          ? await service.estimateFromText(desc, previous: _estimate, correction: _correctionCtrl.text.trim())
          : await service.estimateFromText(desc);
      if (mounted) setState(() => _estimate = est);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _estimating = false);
    }
  }

  Future<void> _save({required List<MacroItem> items, required Totals totals}) async {
    setState(() => _saving = true);
    try {
      await context.read<MacroService>().createManual(items: items, totals: totals, mealType: _mealType);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Meal saved')));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Log meal manually')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              children: [
                SegmentedButton<ManualMacroMode>(
                  segments: const [
                    ButtonSegment(value: ManualMacroMode.search, label: Text('Search foods'), icon: Icon(Icons.search)),
                    ButtonSegment(value: ManualMacroMode.describe, label: Text('Describe meal'), icon: Icon(Icons.chat)),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: DropdownButton<String>(
                    value: _mealType,
                    items: const [
                      DropdownMenuItem(value: 'breakfast', child: Text('Breakfast')),
                      DropdownMenuItem(value: 'lunch', child: Text('Lunch')),
                      DropdownMenuItem(value: 'dinner', child: Text('Dinner')),
                      DropdownMenuItem(value: 'snack', child: Text('Snack')),
                    ],
                    onChanged: (v) => setState(() => _mealType = v!),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          Expanded(
            child: _mode == ManualMacroMode.search ? _buildSearchMode() : _buildDescribeMode(),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchMode() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _searchCtrl,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'e.g. chicken breast, rice, paneer',
              border: const OutlineInputBorder(),
              suffixIcon: _searching
                  ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))
                  : IconButton(icon: const Icon(Icons.search), onPressed: _search),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              if (_results.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Results (per 100g)', style: Theme.of(context).textTheme.labelMedium),
                ),
              for (final r in _results)
                ListTile(
                  dense: true,
                  title: Text(r.name),
                  subtitle: Text('${r.kcalPer100g.round()} kcal  •  ${r.proteinPer100g.round()}g P  ${r.carbsPer100g.round()}g C  ${r.fatPer100g.round()}g F'),
                  trailing: IconButton(
                    tooltip: 'Add ${r.name}',
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: () => _addFood(r),
                  ),
                ),
              if (_selected.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text('Selected', style: Theme.of(context).textTheme.labelMedium),
                ),
                for (var i = 0; i < _selected.length; i++)
                  Card(
                    child: ListTile(
                      dense: true,
                      title: Text(_selected[i].food.name),
                      subtitle: _gramsField(i),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${_selected[i].totals.calories.round()} kcal'),
                          IconButton(
                            tooltip: 'Remove ${_selected[i].food.name}',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => setState(() => _selected.removeAt(i)),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (_selected.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('Total: ${_selectionTotals.calories.round()} kcal',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        _row('Protein', _selectionTotals.protein, 'g'),
                        _row('Carbs', _selectionTotals.carbs, 'g'),
                        _row('Fat', _selectionTotals.fat, 'g'),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_selected.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () => _save(
                        items: _selected.map((s) => MacroItem(name: s.food.name, calories: s.totals.calories, protein: s.totals.protein, carbs: s.totals.carbs, fat: s.totals.fat)).toList(),
                        totals: _selectionTotals,
                      ),
              icon: const Icon(Icons.save),
              label: _saving ? const CircularProgressIndicator(strokeWidth: 2) : const Text('Save meal'),
            ),
          ),
      ],
    );
  }

  Widget _gramsField(int index) {
    return Row(
      children: [
        SizedBox(
          width: 80,
          child: TextField(
            controller: TextEditingController(text: '${_selected[index].grams}'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onSubmitted: (v) {
              final n = int.tryParse(v);
              if (n != null && n > 0) setState(() => _selected[index].grams = n);
            },
          ),
        ),
        const Text(' g'),
      ],
    );
  }

  Widget _buildDescribeMode() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _descCtrl,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'Describe how you made the meal, e.g. "200g chicken breast pan-fried in 1 tbsp olive oil with 1 cup of rice and broccoli"',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _estimating ? null : _estimateMeal,
          icon: const Icon(Icons.calculate),
          label: _estimating
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Estimate macros'),
        ),
        if (_estimate != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Calculations', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final it in _estimate!.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${it.name} — ${it.grams}g',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(it.calculation, style: Theme.of(context).textTheme.bodySmall),
                          Text('${it.macros.calories.round()} kcal • ${it.macros.protein.round()}g P • ${it.macros.carbs.round()}g C • ${it.macros.fat.round()}g F',
                              style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                  if (_estimate!.unknownItems.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('Not in food database (estimated): ${_estimate!.unknownItems.join(', ')}',
                        style: TextStyle(color: Theme.of(context).colorScheme.tertiary)),
                  ],
                  const Divider(height: 24),
                  Text('Total: ${_estimate!.totals.calories.round()} kcal',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  _row('Protein', _estimate!.totals.protein, 'g'),
                  _row('Carbs', _estimate!.totals.carbs, 'g'),
                  _row('Fat', _estimate!.totals.fat, 'g'),
                ],
              ),
            ),
          ),
          if (_showCorrection) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _correctionCtrl,
              decoration: const InputDecoration(
                hintText: 'What should change? e.g. "the rice was 300g, not 180g"',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _estimating
                  ? null
                  : () {
                      _recalculating = true;
                      _estimateMeal();
                    },
              icon: const Icon(Icons.refresh),
              label: const Text('Recalculate'),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            _showCorrection = true;
                            _recalculating = false;
                          }),
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Recalculate with explanation'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _saving
                      ? null
                      : () => _save(
                            items: _estimate!.items
                                .map((it) => MacroItem(name: it.name, calories: it.macros.calories, protein: it.macros.protein, carbs: it.macros.carbs, fat: it.macros.fat))
                                .toList(),
                            totals: _estimate!.totals,
                          ),
                  icon: const Icon(Icons.check),
                  label: _saving ? const CircularProgressIndicator(strokeWidth: 2) : const Text('Agree & save'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _row(String label, double v, String suffix) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label), Text('${v.round()}$suffix')]),
      );
}
