import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';

/// Daily/weekly macro goal setup. Goals are stored on the user document.
class MacroGoalsScreen extends StatefulWidget {
  const MacroGoalsScreen({super.key});

  @override
  State<MacroGoalsScreen> createState() => _MacroGoalsScreenState();
}

class _MacroGoalsScreenState extends State<MacroGoalsScreen> {
  late final Map<String, TextEditingController> _daily;
  late final Map<String, TextEditingController> _weekly;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthService>().user;
    _daily = _goalControllers(user?.macroGoals['daily']);
    _weekly = _goalControllers(user?.macroGoals['weekly']);
  }

  Map<String, TextEditingController> _goalControllers(dynamic raw) {
    final m = (raw as Map?)?.cast<String, dynamic>() ?? {};
    return {
      'calories': TextEditingController(text: '${(m['calories'] as num?)?.round() ?? 0}'),
      'protein': TextEditingController(text: '${(m['protein'] as num?)?.round() ?? 0}'),
      'carbs': TextEditingController(text: '${(m['carbs'] as num?)?.round() ?? 0}'),
      'fat': TextEditingController(text: '${(m['fat'] as num?)?.round() ?? 0}'),
    };
  }

  double _v(Map<String, TextEditingController> c, String k) => double.tryParse(c[k]!.text) ?? 0;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context.read<AuthService>().updateProfile({
        'macroGoals': {
          'daily': {'calories': _v(_daily, 'calories'), 'protein': _v(_daily, 'protein'), 'carbs': _v(_daily, 'carbs'), 'fat': _v(_daily, 'fat')},
          'weekly': {'calories': _v(_weekly, 'calories'), 'protein': _v(_weekly, 'protein'), 'carbs': _v(_weekly, 'carbs'), 'fat': _v(_weekly, 'fat')},
        },
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Goals saved')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    }
  }

  @override
  void dispose() {
    for (final c in _daily.values) {
      c.dispose();
    }
    for (final c in _weekly.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Macro goals')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Daily targets', style: Theme.of(context).textTheme.titleMedium),
          ..._fields(_daily),
          const Divider(height: 32),
          Text('Weekly targets', style: Theme.of(context).textTheme.titleMedium),
          ..._fields(_weekly),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save),
            label: _saving ? const CircularProgressIndicator(strokeWidth: 2) : const Text('Save goals'),
          ),
        ],
      ),
    );
  }

  List<Widget> _fields(Map<String, TextEditingController> c) => [
        _field(c, 'calories', 'Calories / day (kcal)'),
        _field(c, 'protein', 'Protein (g)'),
        _field(c, 'carbs', 'Carbs (g)'),
        _field(c, 'fat', 'Fat (g)'),
      ];

  Widget _field(Map<String, TextEditingController> c, String key, String label) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: TextField(controller: c[key], keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label)),
      );
}
