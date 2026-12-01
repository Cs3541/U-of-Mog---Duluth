import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:draw_graph/draw_graph.dart';
import 'package:draw_graph/models/feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../models/friend_model.dart';
import '../presenters/progress_presenter.dart';

enum _ProgressGraphType { line, area }

enum _ProgressCustomization { type, color, axes, legendName }

enum _ProgressShareAction { screenshot, friends }

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => ProgressScreenState();
}

class ProgressScreenState extends State<ProgressScreen> {
  final ProgressPresenter _presenter = ProgressPresenter();
  late final Stream<ProgressChartData> _chart = _presenter.watchChart();
  _ProgressGraphType _graphType = _ProgressGraphType.area;
  Color _chartColor = Colors.blue;
  String _xAxisName = 'Weeks';
  String _yAxisName = 'Volume (lbs)';
  String _legendName = 'Progress';
  final GlobalKey _chartScreenshotKey = GlobalKey();

  Future<void> _showShareOptions(ProgressChartData chart) async {
    final action = await showDialog<_ProgressShareAction>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Share your progress'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('Screenshot graph'),
              onTap: () =>
                  Navigator.pop(context, _ProgressShareAction.screenshot),
            ),
            ListTile(
              leading: const Icon(Icons.people_outline),
              title: const Text('Share to friends'),
              onTap: () => Navigator.pop(context, _ProgressShareAction.friends),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;

    if (action == _ProgressShareAction.screenshot) {
      await _shareGraphScreenshot();
    } else {
      await _shareProgressToFriends(chart);
    }
  }

  Future<void> _shareGraphScreenshot() async {
    try {
      final bytes = await _captureGraphScreenshot();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'image/png')],
          fileNameOverrides: const ['progress_graph.png'],
          subject: 'My workout progress',
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('ProgressScreen: failed to share graph screenshot: $error');
      debugPrintStack(stackTrace: stackTrace);
      _showShareError('Could not share the graph screenshot.');
    }
  }

  Future<Uint8List> _captureGraphScreenshot() async {
    await WidgetsBinding.instance.endOfFrame;
    final renderObject = _chartScreenshotKey.currentContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      throw StateError('The progress graph is not ready to capture.');
    }

    final image = await renderObject.toImage(pixelRatio: 3);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw StateError('Could not encode the progress graph.');
      }
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    } finally {
      image.dispose();
    }
  }

  Future<void> _shareProgressToFriends(ProgressChartData chart) async {
    final selectedUids = await _selectFriendsToShareWith();
    if (!mounted || selectedUids == null) return;

    late final Uint8List graphImage;
    try {
      graphImage = await _captureGraphScreenshot();
    } catch (error, stackTrace) {
      debugPrint('ProgressScreen: failed to capture graph preview: $error');
      debugPrintStack(stackTrace: stackTrace);
      _showShareError('Could not prepare the graph preview.');
      return;
    }
    if (!mounted) return;

    final note = await _composeProgressMessage(selectedUids, graphImage);
    if (!mounted || note == null) return;

    final error = await _presenter.shareWithFriends(
      chart,
      selectedUids,
      message: note,
      graphImage: graphImage,
    );
    if (!mounted) return;
    final message =
        error ??
        'Progress shared with ${selectedUids.length} '
            '${selectedUids.length == 1 ? 'friend' : 'friends'}.';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<String?> _composeProgressMessage(
    Set<String> selectedUids,
    Uint8List graphImage,
  ) => showDialog<String>(
    context: context,
    builder: (_) => _ProgressMessageDialog(
      selectedFriendCount: selectedUids.length,
      graphImage: graphImage,
    ),
  );

  Future<Set<String>?> _selectFriendsToShareWith() {
    final friends = _presenter.watchFriends();
    final selectedUids = <String>{};

    return showDialog<Set<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Share with friends'),
          content: SizedBox(
            width: 360,
            height: 320,
            child: StreamBuilder<List<FriendUser>>(
              stream: friends,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(child: Text('Could not load friends.'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final friendList = snapshot.data!;
                if (friendList.isEmpty) {
                  return const Center(
                    child: Text(
                      'Add friends to share your progress with them.',
                    ),
                  );
                }

                return ListView(
                  children: [
                    for (final friend in friendList)
                      CheckboxListTile(
                        value: selectedUids.contains(friend.uid),
                        secondary: CircleAvatar(
                          backgroundImage: friend.photo == null
                              ? null
                              : MemoryImage(friend.photo!),
                          child: friend.photo == null
                              ? Text(
                                  friend.displayName.isEmpty
                                      ? '?'
                                      : friend.displayName[0].toUpperCase(),
                                )
                              : null,
                        ),
                        title: Text(friend.displayName),
                        onChanged: (selected) {
                          setDialogState(() {
                            if (selected == true) {
                              selectedUids.add(friend.uid);
                            } else {
                              selectedUids.remove(friend.uid);
                            }
                          });
                        },
                      ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selectedUids.isEmpty
                  ? null
                  : () => Navigator.pop(context, Set<String>.of(selectedUids)),
              child: const Text('Share'),
            ),
          ],
        ),
      ),
    );
  }

  void _showShareError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _promptGraphAnalysis(ProgressChartData chart) async {
    final shouldAnalyze = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Analyze your graph?'),
        content: const Text('Would you like to run an analysis of your graph?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    if (shouldAnalyze != true || !mounted) return;

    final analysis = chart.analyze();
    final content = analysis.hasData
        ? 'You\'re ${analysis.trend.toLowerCase()}'
              '${analysis.trend == 'Stable' ? ' for now' : ' by about ${_formatVolume(analysis.weeklyChange.abs())} lbs each week'}.\n\n'
              'Next week, your workout volume could reach about ${_formatVolume(analysis.nextWeekVolume)} lbs.\n\n'
              'This is an estimate based on your last ${chart.weeklyVolumes.length} weeks. Actual results can vary.'
        : 'We don\'t have enough workout data from the last five weeks yet to spot a trend or make a next-week estimate. Keep logging workouts and check back soon!';
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Graph analysis'),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _formatVolume(double volume) => volume == volume.roundToDouble()
      ? volume.toInt().toString()
      : volume.toStringAsFixed(1);

  Future<void> _customizeGraph() async {
    final customization = await showDialog<_ProgressCustomization>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Customize graph'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Change type'),
              onTap: () => Navigator.pop(context, _ProgressCustomization.type),
            ),
            ListTile(
              title: const Text('Change color'),
              onTap: () => Navigator.pop(context, _ProgressCustomization.color),
            ),
            ListTile(
              title: const Text('Change axis names'),
              onTap: () => Navigator.pop(context, _ProgressCustomization.axes),
            ),
            ListTile(
              title: const Text('Change legend name'),
              onTap: () =>
                  Navigator.pop(context, _ProgressCustomization.legendName),
            ),
          ],
        ),
      ),
    );

    if (!mounted || customization == null) return;
    if (customization == _ProgressCustomization.type) {
      await _selectGraphType();
    } else if (customization == _ProgressCustomization.color) {
      await _selectGraphColor();
    } else if (customization == _ProgressCustomization.axes) {
      await _selectAxisNames();
    } else {
      await _selectLegendName();
    }
  }

  Future<void> _selectLegendName() async {
    final controller = TextEditingController(text: _legendName);
    final formKey = GlobalKey<FormState>();
    final selectedName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change legend name'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'Legend name'),
            maxLength: 30,
            validator: _validateLegendLabel,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!(formKey.currentState?.validate() ?? false)) return;
              Navigator.pop(context, controller.text.trim());
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (!mounted || selectedName == null) return;
    setState(() => _legendName = selectedName);
  }

  Future<void> _selectAxisNames() async {
    final xAxisController = TextEditingController(text: _xAxisName);
    final yAxisController = TextEditingController(text: _yAxisName);
    final formKey = GlobalKey<FormState>();
    final selectedNames = await showDialog<(String, String)>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change axis names'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: xAxisController,
                decoration: const InputDecoration(labelText: 'Horizontal axis'),
                maxLength: 30,
                validator: _validateLabel,
              ),
              TextFormField(
                controller: yAxisController,
                decoration: const InputDecoration(labelText: 'Vertical axis'),
                maxLength: 30,
                validator: _validateLabel,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!(formKey.currentState?.validate() ?? false)) return;
              Navigator.pop(context, (
                xAxisController.text.trim(),
                yAxisController.text.trim(),
              ));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    xAxisController.dispose();
    yAxisController.dispose();

    if (!mounted || selectedNames == null) return;
    setState(() {
      _xAxisName = selectedNames.$1;
      _yAxisName = selectedNames.$2;
    });
  }

  String? _validateLabel(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter an axis name.';
    }
    return null;
  }

  String? _validateLegendLabel(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter a legend name.';
    }
    return null;
  }

  Future<void> _selectGraphType() async {
    final selectedType = await showDialog<_ProgressGraphType>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose graph type'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Line'),
              trailing: _graphType == _ProgressGraphType.line
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.pop(context, _ProgressGraphType.line),
            ),
            ListTile(
              title: const Text('Area'),
              trailing: _graphType == _ProgressGraphType.area
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.pop(context, _ProgressGraphType.area),
            ),
          ],
        ),
      ),
    );

    if (!mounted || selectedType == null) return;
    setState(() => _graphType = selectedType);
  }

  Future<void> _selectGraphColor() async {
    const colors = [
      Colors.blue,
      Colors.red,
      Colors.green,
      Colors.orange,
      Colors.purple,
    ];
    const colorNames = ['Blue', 'Red', 'Green', 'Orange', 'Purple'];
    final selectedColor = await showDialog<Color>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose graph color'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < colors.length; index++)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: colors[index],
                  radius: 10,
                ),
                title: Text(colorNames[index]),
                trailing: _chartColor == colors[index]
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, colors[index]),
              ),
          ],
        ),
      ),
    );

    if (!mounted || selectedColor == null) return;
    setState(() => _chartColor = selectedColor);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Progress')),
      body: StreamBuilder<ProgressChartData>(
        stream: _chart,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Unable to load progress data.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final chart = snapshot.data!;
          final feature = Feature(
            title: _legendName,
            color: _chartColor,
            data: chart.volumeLabels
                .map((label) => double.tryParse(label) ?? 0)
                .toList(),
          );

          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(
                  key: _chartScreenshotKey,
                  child: Container(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 8, right: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 42,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 140),
                                  child: RotatedBox(
                                    quarterTurns: 3,
                                    child: Text(
                                      _yAxisName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: LineGraph(
                                  features: [feature],
                                  size: Size(
                                    MediaQuery.sizeOf(context).width - 80,
                                    300,
                                  ),
                                  labelX: chart.weekLabels,
                                  labelY: chart.volumeLabels,
                                  graphOpacity:
                                      _graphType == _ProgressGraphType.area
                                      ? 0.3
                                      : 0,
                                  showDescription: false,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _xAxisName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        if (!chart.hasWorkouts)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text(
                              'No workout data for the last 5 weeks.',
                            ),
                          ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: feature.color,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              feature.title,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton(
                      onPressed: _customizeGraph,
                      child: const Text('Customize'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: () => _promptGraphAnalysis(chart),
                      child: const Text('Analysis'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: () => _showShareOptions(chart),
                      child: const Text('Share'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProgressMessageDialog extends StatefulWidget {
  const _ProgressMessageDialog({
    required this.selectedFriendCount,
    required this.graphImage,
  });

  final int selectedFriendCount;
  final Uint8List graphImage;

  @override
  State<_ProgressMessageDialog> createState() => _ProgressMessageDialogState();
}

class _ProgressMessageDialogState extends State<_ProgressMessageDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add a message'),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sharing with ${widget.selectedFriendCount} '
              '${widget.selectedFriendCount == 1 ? 'friend' : 'friends'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                widget.graphImage,
                height: 180,
                fit: BoxFit.contain,
                semanticLabel: 'Preview of your workout progress graph',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Message',
                hintText: 'Add a note about your progress',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('Share'),
      ),
    ],
  );
}
