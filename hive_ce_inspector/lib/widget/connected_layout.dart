import 'dart:async';

import 'package:devtools_app_shared/ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_inspector/service/connect_client.dart';
import 'package:hive_ce_inspector/model/hive_internal.dart';
import 'package:hive_ce_inspector/model/box_data.dart';
import 'package:hive_ce_inspector/widget/box_view.dart';
import 'package:hive_ce_inspector/widget/hive_ce_logo.dart';

class ConnectedLayout extends StatefulWidget {
  final ConnectClient client;
  final List<String> boxes;

  const ConnectedLayout({super.key, required this.client, required this.boxes});

  @override
  State<StatefulWidget> createState() => _ConnectedLayoutState();
}

class _ConnectedLayoutState extends State<ConnectedLayout> {
  final boxData = <String, BoxData>{};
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

    boxRegisteredSubscription = widget.client.boxRegistered.listen(
      (name) => setState(() {
        boxData[name] = BoxData(name: name);
        filter(searchController.text);
      }),
    );
    boxUnregisteredSubscription = widget.client.boxUnregistered.listen(
      (name) => setState(
        () => boxData.update(name, (value) => value.copyWith(open: false)),
      ),
    );

    boxEventSubscription = widget.client.boxEvent.listen((event) {
      boxData[event.box]?.frames[event.frame.key] = event.frame;

      // Do not call set state for unfocused boxes for performance reasons
      if (selectedBox == event.box) setState(() {});
    });
  }

  @override
  void dispose() {
    searchController.dispose();
    boxRegisteredSubscription.cancel();
    boxUnregisteredSubscription.cancel();
    boxEventSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                          return ListTile(
                            title: Text(box),
                            selected: selectedBox == box,
                            onTap: () {
                              loadBoxData(box);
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
                const HiveCeLogo(size: 56),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Text(
                      'Hive CE Inspector',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      'Select a box to inspect its contents',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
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

  void loadBoxData(String box) async {
    final data = boxData[box];
    if (data == null || data.loaded) return;

    final frames = await widget.client.getBoxFrames(box);
    if (!mounted) return;
    setState(
      () => boxData[box] = BoxData(
        name: box,
        frames: {for (final frame in frames) frame.key: frame},
        loaded: true,
      ),
    );
  }
}
