import 'package:flutter/material.dart';
import '../models/broadcast_model.dart';
import '../presenters/broadcast_presenter.dart';
import 'broadcast_history_screen.dart';

class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({super.key});

  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  final BroadcastPresenter _presenter = BroadcastPresenter();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();
  bool _sending = false;
  bool _inactiveOnly = false;
  int _inactiveDays = BroadcastRules.inactiveDayChoices[1];

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmAndSend() async {
    final invalid = _presenter.validate(
      _titleController.text,
      _messageController.text,
    );
    if (invalid != null) {
      _showMessage(invalid);
      return;
    }

    setState(() => _sending = true);

    List<String> targets = const [];
    if (_inactiveOnly) {
      try {
        targets = await _presenter.findInactiveUids(_inactiveDays);
      } catch (_) {
        if (!mounted) return;
        setState(() => _sending = false);
        _showMessage('Could not look up inactive users.');
        return;
      }
      if (!mounted) return;
      if (targets.isEmpty) {
        setState(() => _sending = false);
        _showMessage('No users have been inactive for $_inactiveDays+ days.');
        return;
      }
    }

    final count = targets.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_inactiveOnly
            ? 'Send to $count inactive user${count == 1 ? '' : 's'}?'
            : 'Send to all users?'),
        content: Text(_inactiveOnly
            ? 'Only users who haven\'t opened the app in $_inactiveDays+ days will see this.'
            : 'Every user will see this notification.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (ok != true) {
      if (mounted) setState(() => _sending = false);
      return;
    }

    final error = await _presenter.send(
      _titleController.text,
      _messageController.text,
      inactiveDays: _inactiveOnly ? _inactiveDays : null,
      targetUids: targets,
    );
    if (!mounted) return;
    setState(() => _sending = false);

    _showMessage(error ??
        (_inactiveOnly
            ? 'Broadcast sent to $count inactive user${count == 1 ? '' : 's'}.'
            : 'Broadcast sent to all users.'));
    if (error == null) {
      _titleController.clear();
      _messageController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Send Broadcast'),
        actions: [
          IconButton(
            tooltip: 'Broadcast history',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const BroadcastHistoryScreen()),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Write a tip or motivational message.'),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.groups),
                label: Text('Everyone'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.bedtime),
                label: Text('Inactive users'),
              ),
            ],
            selected: {_inactiveOnly},
            onSelectionChanged: _sending
                ? null
                : (value) => setState(() => _inactiveOnly = value.first),
          ),
          if (_inactiveOnly) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Haven\'t opened the app in'),
                const SizedBox(width: 12),
                DropdownButton<int>(
                  value: _inactiveDays,
                  items: [
                    for (final d in BroadcastRules.inactiveDayChoices)
                      DropdownMenuItem(value: d, child: Text('$d+ days')),
                  ],
                  onChanged: _sending
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() => _inactiveDays = value);
                          }
                        },
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _titleController,
            maxLength: BroadcastRules.maxTitleLength,
            decoration: const InputDecoration(
              labelText: 'Title',
              hintText: 'We miss you!',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _messageController,
            maxLength: BroadcastRules.maxMessageLength,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Message',
              hintText: 'Even a 10 minute workout keeps your streak alive!',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _sending ? null : _confirmAndSend,
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            label: Text(_inactiveOnly ? 'Send to inactive users' : 'Send to everyone'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
          ),
        ],
      ),
    );
  }
}