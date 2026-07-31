import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/overview.dart';
import '../../services/overview_service.dart';

class OverviewScreen extends StatefulWidget {
  const OverviewScreen({super.key});

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  String _type = 'daily';
  String _scope = 'combined';
  AIOverview? _overview;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final o = await context.read<OverviewService>().get(type: _type, scope: _scope, force: force);
      if (mounted) {
        setState(() {
          _overview = o;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI overview'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: () => _load(force: true)),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in ['daily', 'weekly'])
                  ChoiceChip(label: Text(t), selected: _type == t, onSelected: (_) {
                    setState(() => _type = t);
                    _load();
                  }),
                const SizedBox(width: 4),
                for (final s in ['combined', 'macro', 'workout', 'form'])
                  ChoiceChip(label: Text(s), selected: _scope == s, onSelected: (_) {
                    setState(() => _scope = s);
                    _load();
                  }),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!, textAlign: TextAlign.center),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_overview!.generatedText),
                                  const SizedBox(height: 12),
                                  if (_overview!.model.isNotEmpty)
                                    Text('Model: ${_overview!.model}', style: Theme.of(context).textTheme.bodySmall),
                                  if (_overview!.generatedAt != null)
                                    Text('Generated: ${_overview!.generatedAt!.toLocal()}', style: Theme.of(context).textTheme.bodySmall),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}
