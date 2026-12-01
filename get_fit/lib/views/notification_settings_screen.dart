import 'package:flutter/material.dart';
import '../models/notification_settings_model.dart';
import '../presenters/notification_settings_presenter.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  final NotificationSettingsPresenter _presenter =
      NotificationSettingsPresenter();
  late final Stream<NotificationSettings> _settings =
      _presenter.watchSettings();

  Future<void> _save(Future<String?> Function() action) async {
    final error = await action();
    if (!mounted || error == null) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notification Settings')),
      body: StreamBuilder<NotificationSettings>(
        stream: _settings,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load settings.'));
          }
          final s = snapshot.data;
          if (s == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Choose which alerts show up on your Home screen.'),
              ),
              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.campaign),
                  title: const Text('Tips & motivation'),
                  subtitle: const Text('Messages from the Get Fit team'),
                  value: s.broadcasts,
                  onChanged: (on) => _save(() => _presenter.setBroadcasts(on)),
                ),
              ),
              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.people),
                  title: const Text('Friend alerts'),
                  subtitle: const Text('Friend requests and new friends'),
                  value: s.friends,
                  onChanged: (on) => _save(() => _presenter.setFriends(on)),
                ),
              ),
              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.emoji_events),
                  title: const Text('Activity updates'),
                  subtitle: const Text(
                      'EXP, level ups, badges and streak reminders'),
                  value: s.activity,
                  onChanged: (on) => _save(() => _presenter.setActivity(on)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}