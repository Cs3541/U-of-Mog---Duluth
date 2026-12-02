
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/friend_model.dart';
import '../models/event_model.dart';
import '../presenters/friend_presenter.dart';

class AddEventSheet extends StatefulWidget {
  const AddEventSheet({
    super.key,
    required this.initialDate,
  });

  final DateTime initialDate;

  @override
  State<AddEventSheet> createState() => _AddEventSheetState();
}

class _AddEventSheetState extends State<AddEventSheet> {
  final _formKey = GlobalKey<FormState>();

  final _title = TextEditingController();
  final _location = TextEditingController();
  final _description = TextEditingController();
  final _friendsPresenter = FriendsPresenter();
  late final Stream<List<FriendUser>> _friendsStream =
      _friendsPresenter.watchFriends();
  final Set<String> _invitedUids = {};

  late DateTime _date = widget.initialDate;
  TimeOfDay _time = TimeOfDay.now();

  EventCategory _category = EventCategory.run;
  bool _isPublic = true;

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _description.dispose();
    super.dispose();
  }

  // Pick event date
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (picked != null) {
      setState(() => _date = picked);
    }
  }

  // Pick event time
  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
    );

    if (picked != null) {
      setState(() => _time = picked);
    }
  }

  // Save event
  void _save() {
    if (!_formKey.currentState!.validate()) return;

    Navigator.of(context).pop(
      Event(
        id: '',
        title: _title.text.trim(),
        date: DateTime(
          _date.year,
          _date.month,
          _date.day,
          _time.hour,
          _time.minute,
        ),
        category: _category,
        location: _location.text.trim(),
        description: _description.text.trim(),
        isPublic: _isPublic,
        invitedUids: _isPublic ? const [] : _invitedUids.toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'New event',
                style: Theme.of(context).textTheme.titleLarge,
              ),

              const SizedBox(height: 16),

              // Event categories
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final c in EventCategory.values)
                    ChoiceChip(
                      avatar: Icon(c.icon, size: 18),
                      label: Text(c.label),
                      selected: _category == c,
                      onSelected: (_) {
                        setState(() => _category = c);
                      },
                    ),
                ],
              ),

              const SizedBox(height: 16),

              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_isPublic ? 'Public event' : 'Private event'),
                subtitle: Text(
                  _isPublic
                      ? 'Anyone can see this event.'
                      : 'Only you and invited friends can see this event.',
                ),
                value: _isPublic,
                onChanged: (value) => setState(() {
                  _isPublic = value;
                  if (value) _invitedUids.clear();
                }),
              ),

              if (!_isPublic) ...[
                const SizedBox(height: 4),
                Text(
                  'Invite friends',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                StreamBuilder<List<FriendUser>>(
                  stream: _friendsStream,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Could not load your friends.'),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }

                    final friends = snapshot.data!;
                    if (friends.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Add a friend before inviting them.'),
                      );
                    }

                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 180),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final friend in friends)
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(friend.displayName),
                              value: _invitedUids.contains(friend.uid),
                              onChanged: (selected) => setState(() {
                                if (selected == true) {
                                  _invitedUids.add(friend.uid);
                                } else {
                                  _invitedUids.remove(friend.uid);
                                }
                              }),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],

              const SizedBox(height: 12),

              // Event title
              TextFormField(
                controller: _title,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty)
                        ? 'Enter a title'
                        : null,
              ),

              const SizedBox(height: 12),

              // Date and time
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(
                        Icons.calendar_today,
                        size: 18,
                      ),
                      label: Text(DateFormat.yMMMd().format(_date)),
                    ),
                  ),

                  const SizedBox(width: 8),

                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(
                        Icons.schedule,
                        size: 18,
                      ),
                      label: Text(_time.format(context)),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Location
              TextFormField(
                controller: _location,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Location (optional)',
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 12),

              // Description
              TextFormField(
                controller: _description,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 16),

              FilledButton(
                onPressed: _save,
                child: const Text('Save event'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
