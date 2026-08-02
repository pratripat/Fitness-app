import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/macro_entry.dart';
import '../../services/macro_service.dart';
import 'macro_confirm_screen.dart';

/// Photo capture -> upload -> async vision LLM -> editable confirmation.
/// Polls the pending entry until the photo worker has filled in the estimate.
class AddMacroScreen extends StatefulWidget {
  const AddMacroScreen({super.key});

  @override
  State<AddMacroScreen> createState() => _AddMacroScreenState();
}

class _AddMacroScreenState extends State<AddMacroScreen> {
  final _picker = ImagePicker();
  File? _photo;
  String? _mealType = 'breakfast';
  bool _uploading = false;
  String _status = '';
  bool _tipVisible = false;

  static const _tipShownCountKey = 'ref_scale_tip_shown_count';
  static const _tipDismissedKey = 'ref_scale_tip_dismissed';
  static const _tipMaxShows = 2;

  @override
  void initState() {
    super.initState();
    _maybeShowTip();
  }

  /// Shows the reference-scale tip until the user dismisses it or has seen it
  /// [_tipMaxShows] times, so it stops nagging once it is familiar.
  Future<void> _maybeShowTip() async {
    final prefs = await SharedPreferences.getInstance();
    final dismissed = prefs.getBool(_tipDismissedKey) ?? false;
    final shown = prefs.getInt(_tipShownCountKey) ?? 0;
    if (dismissed || shown >= _tipMaxShows) return;
    await prefs.setInt(_tipShownCountKey, shown + 1);
    if (mounted) setState(() => _tipVisible = true);
  }

  Future<void> _dismissTip() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_tipDismissedKey, true);
    if (mounted) setState(() => _tipVisible = false);
  }

  Future<void> _pick(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 85);
    if (picked != null) setState(() => _photo = File(picked.path));
  }

  Future<void> _submit() async {
    if (_photo == null) return;
    setState(() {
      _uploading = true;
      _status = 'Uploading photo…';
    });
    try {
      final service = context.read<MacroService>();
      final pending = await service.create(_photo!, mealType: _mealType ?? 'snack');
      setState(() => _status = 'Running vision AI…');

      MacroEntry entry = pending;
      for (var i = 0; i < 60; i++) {
        await Future.delayed(const Duration(seconds: 1));
        entry = await service.get(pending.id);
        if (entry.totals.calories > 0 || entry.items.isNotEmpty) break;
      }

      if (!mounted) return;
      setState(() => _uploading = false);
      await Navigator.push(context, MaterialPageRoute(builder: (_) => MacroConfirmScreen(entry: entry)));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _uploading = false;
          _status = 'Failed: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Log a meal')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_tipVisible)
            Card(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.straighten),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'For the best portion estimate, shoot from above and include something for scale '
                        '(your hand, a fork, or the plate rim).',
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Don’t show again',
                      onPressed: _dismissTip,
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (_photo == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Icon(Icons.restaurant, size: 64),
                    const SizedBox(height: 8),
                    const Text('Take or pick a photo of your meal'),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.photo_camera),
                            label: const Text('Camera'),
                            onPressed: _uploading ? null : () => _pick(ImageSource.camera),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.photo_library),
                            label: const Text('Gallery'),
                            onPressed: _uploading ? null : () => _pick(ImageSource.gallery),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                    child: Image.file(_photo!, height: 260, fit: BoxFit.cover),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        TextButton.icon(icon: const Icon(Icons.refresh), label: const Text('Retake'), onPressed: _uploading ? null : () => setState(() => _photo = null)),
                        const Spacer(),
                        DropdownButton<String>(
                          value: _mealType,
                          items: const [
                            DropdownMenuItem(value: 'breakfast', child: Text('Breakfast')),
                            DropdownMenuItem(value: 'lunch', child: Text('Lunch')),
                            DropdownMenuItem(value: 'dinner', child: Text('Dinner')),
                            DropdownMenuItem(value: 'snack', child: Text('Snack')),
                          ],
                          onChanged: _uploading ? null : (v) => setState(() => _mealType = v),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: 16),
            Center(
              child: _uploading
                  ? Column(children: [const CircularProgressIndicator(), const SizedBox(height: 8), Text(_status)])
                  : Text(_status, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ],
          if (_photo != null && !_uploading) ...[
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: _submit, icon: const Icon(Icons.auto_awesome), label: const Text('Estimate macros')),
          ],
        ],
      ),
    );
  }
}
