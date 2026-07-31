import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/workout.dart';
import '../../services/workout_service.dart';

class WorkoutEditScreen extends StatefulWidget {
  final WorkoutSession? existing;
  const WorkoutEditScreen({super.key, this.existing});

  @override
  State<WorkoutEditScreen> createState() => _WorkoutEditScreenState();
}

class _WorkoutEditScreenState extends State<WorkoutEditScreen> {
  late final List<ExerciseEntry> _exercises;
  final _notes = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _exercises = widget.existing != null
        ? widget.existing!.exercises.map((e) => e).toList()
        : [ExerciseEntry(name: 'Squat', sets: [SetEntry(weight: 60, reps: 8, restSeconds: 90)])];
    _notes.text = widget.existing?.notes ?? '';
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final service = context.read<WorkoutService>();
      final clean = _exercises.where((e) => e.name.trim().isNotEmpty).map((e) {
        final ce = ExerciseEntry(name: e.name.trim(), category: e.category, notes: e.notes, sets: e.sets.map((s) => s.copy()).toList());
        return ce;
      }).toList();
      if (widget.existing == null) {
        await service.create(notes: _notes.text, exercises: clean);
      } else {
        await service.update(widget.existing!.id, notes: _notes.text, exercises: clean);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Workout saved')));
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
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? 'New workout' : 'Edit workout')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(controller: _notes, decoration: const InputDecoration(labelText: 'Notes (optional)', border: OutlineInputBorder())),
          ),
          for (var i = 0; i < _exercises.length; i++) _exerciseCard(i),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => setState(() => _exercises.add(ExerciseEntry(name: '', sets: [SetEntry(weight: 20, reps: 10, restSeconds: 60)]))),
            icon: const Icon(Icons.add),
            label: const Text('Add exercise'),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save),
            label: _saving ? const CircularProgressIndicator(strokeWidth: 2) : const Text('Save workout'),
          ),
        ],
      ),
    );
  }

  Widget _exerciseCard(int i) {
    final ex = _exercises[i];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: TextEditingController(text: ex.name),
                    decoration: const InputDecoration(labelText: 'Exercise name', isDense: true),
                    onChanged: (v) => ex.name = v,
                  ),
                ),
                IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => _exercises.removeAt(i))),
              ],
            ),
            const SizedBox(height: 8),
            for (var s = 0; s < ex.sets.length; s++)
              Row(
                children: [
                  Text('Set ${s + 1}', style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(width: 12),
                  Expanded(child: _numField(ex.sets[s], 'weight', 'kg')),
                  const SizedBox(width: 8),
                  Expanded(child: _numField(ex.sets[s], 'reps', 'reps')),
                  const SizedBox(width: 8),
                  Expanded(child: _numField(ex.sets[s], 'rest', 'rest s')),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: ex.sets.length > 1 ? () => setState(() => ex.sets.removeAt(s)) : null,
                  ),
                ],
              ),
            TextButton.icon(
              onPressed: () => setState(() => ex.sets.add(SetEntry(weight: ex.sets.isEmpty ? 20 : ex.sets.last.weight, reps: 8, restSeconds: 60))),
              icon: const Icon(Icons.add),
              label: const Text('Add set'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _numField(SetEntry set, String key, String hint) {
    final c = TextEditingController(
      text: key == 'weight' ? set.weight.toStringAsFixed(set.weight == set.weight.roundToDouble() ? 0 : 1) : key == 'reps' ? '${set.reps}' : '${set.restSeconds}',
    );
    return TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: hint, isDense: true),
      onChanged: (v) {
        final n = double.tryParse(v);
        if (n == null) return;
        if (key == 'weight') set.weight = n;
        if (key == 'reps') set.reps = n.round();
        if (key == 'rest') set.restSeconds = n.round();
      },
    );
  }
}
