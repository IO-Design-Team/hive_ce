import 'dart:async';

import 'package:devtools_app_shared/ui.dart';
import 'package:hive_ce_inspector/model/box_data.dart';
import 'package:hive_ce_inspector/model/hive_internal.dart';
import 'package:hive_ce_inspector/service/connect_client.dart';
import 'package:hive_ce_inspector/widget/box_view.dart';
import 'package:material_ui/material_ui.dart';

class ConnectedLayout extends StatefulWidget {
  final ConnectClient client;
  final List<String> boxes;

  const ConnectedLayout({super.key, required this.client, required this.boxes});

  @override
  State<StatefulWidget> createState() => _ConnectedLayoutState();
}

class _ConnectedLayoutState extends State<ConnectedLayout> {
  final boxData = <String, BoxData>{};
  final _loadingBoxes = <String>{};
  final _pendingEvents = <String, List<InspectorFrame>>{};
  final searchController = TextEditingController();

  late final StreamSubscription<String> boxRegisteredSubscription;
  late final StreamSubscription<String> boxUnregisteredSubscription;
  late final StreamSubscription<BoxEventPayload> boxEventSubscription;

  late List<String> filteredBoxes = boxData.keys.toList();
  String? selectedBox;

  @override
  void initState() {
    super.initState();

    for (final box in widget.boxes) {
      boxData[box] = BoxData(name: box);
    }

    boxRegisteredSubscription = widget.client.boxRegistered.listen((name) {
      setState(() {
        boxData[name] = BoxData(name: name);
        filter(searchController.text);
      });
      if (selectedBox == name) {
        unawaited(loadBoxData(name, force: true));
      }
    });
    boxUnregisteredSubscription = widget.client.boxUnregistered.listen((name) {
      if (!boxData.containsKey(name)) return;
      setState(
        () => boxData.update(name, (value) => value.copyWith(open: false)),
      );
    });

    boxEventSubscription = widget.client.boxEvent.listen((event) {
      if (_loadingBoxes.contains(event.box)) {
        _pendingEvents.putIfAbsent(event.box, () => []).add(event.frame);
        return;
      }

      final frames = boxData[event.box]?.frames;
      if (frames == null) return;
      if (event.frame.deleted) {
        frames.remove(event.frame.key);
      } else {
        frames[event.frame.key] = event.frame;
      }

      // Do not call set state for unfocused boxes for performance reasons
      if (selectedBox == event.box) setState(() {});
    });
  }

  @override
  void dispose() {
    searchController.dispose();
    unawaited(boxRegisteredSubscription.cancel());
    unawaited(boxUnregisteredSubscription.cancel());
    unawaited(boxEventSubscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final colorScheme = ColorScheme.of(context);
    final selectedBox = this.selectedBox;
    final selectedBoxData = boxData[selectedBox];

    return SplitPane(
      axis: Axis.horizontal,
      initialFractions: const [0.2, 0.8],
      children: [
        DevToolsAreaPane(
          header: const AreaPaneHeader(title: Text('Boxes')),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: DevToolsClearableTextField(
                  controller: searchController,
                  hintText: 'Search',
                  prefixIcon: const Icon(Icons.search),
                  onChanged: filter,
                ),
              ),
              Expanded(
                child: filteredBoxes.isEmpty
                    ? const Center(child: Text('No boxes to display'))
                    : ListView.builder(
                        itemBuilder: (context, index) {
                          final box = filteredBoxes[index];
                          final data = boxData[box];
                          final isOpen = data?.open ?? false;
                          return ListTile(
                            title: Text(
                              box,
                              style: isOpen
                                  ? null
                                  : TextStyle(
                                      color: colorScheme.onSurfaceVariant,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                            ),
                            subtitle: !isOpen
                                ? const Text('closed')
                                : data != null && data.loaded
                                ? Text('${data.frames.length} entries')
                                : null,
                            selected: selectedBox == box,
                            onTap: () {
                              unawaited(loadBoxData(box));
                              setState(() => this.selectedBox = box);
                            },
                          );
                        },
                        itemCount: filteredBoxes.length,
                      ),
              ),
            ],
          ),
        ),
        if (selectedBox == null)
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                Image.asset('web/icons/Icon-192.png', width: 56, height: 56),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Text('Hive CE Inspector', style: textTheme.titleMedium),
                    Text(
                      'Select a box to inspect its contents',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        else if (selectedBoxData == null)
          const Center(child: CircularProgressIndicator())
        else
          BoxView(
            key: ValueKey(selectedBox),
            client: widget.client,
            data: selectedBoxData,
            onRefresh: () => loadBoxData(selectedBox, force: true),
          ),
      ],
    );
  }

  void filter(String query) {
    final List<String> newBoxes;
    if (query.isEmpty) {
      newBoxes = boxData.keys.toList();
    } else {
      newBoxes = boxData.keys
          .where((e) => e.toLowerCase().contains(query.toLowerCase()))
          .toList();
    }

    setState(() => filteredBoxes = newBoxes);
  }

  Future<void> loadBoxData(String box, {bool force = false}) async {
    final data = boxData[box];
    if (data == null || (!force && data.loaded) || !data.open) return;
    if (!_loadingBoxes.add(box)) return;

    try {
      final frames = await widget.client.getBoxFrames(box);
      if (!mounted) return;
      final frameMap = {for (final frame in frames) frame.key: frame};
      final pending = _pendingEvents.remove(box);
      if (pending != null) {
        for (final frame in pending) {
          if (frame.deleted) {
            frameMap.remove(frame.key);
          } else {
            frameMap[frame.key] = frame;
          }
        }
      }
      setState(
        () => boxData[box] = BoxData(
          name: box,
          frames: frameMap,
          open: boxData[box]?.open ?? true,
          loaded: true,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to load box "$box": $e')),
      );
    } finally {
      _loadingBoxes.remove(box);
      _pendingEvents.remove(box);
    }
  }
}
