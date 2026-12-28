import 'dart:async';

import 'package:devtools_app_shared/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce_inspector/model/box_data.dart';
import 'package:hive_ce_inspector/model/hive_internal.dart';
import 'package:hive_ce_inspector/service/connect_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:two_dimensional_scrollables/two_dimensional_scrollables.dart';

class BoxView extends StatefulWidget {
  final ConnectClient client;
  final BoxData data;
  final VoidCallback? onRefresh;

  const BoxView({
    super.key,
    required this.client,
    required this.data,
    this.onRefresh,
  });

  @override
  State<StatefulWidget> createState() => _BoxViewState();
}

class _BoxViewState extends State<BoxView> {
  /// Stack of table views
  final List<KeyedObject<List<KeyedObject>>> _stack = [];

  List<KeyedObject<List<KeyedObject>>> get stack => [
    KeyedObject(
      widget.data.name,
      widget.data.frames.values
          .map(
            (e) => KeyedObject(
              e.key,
              e.value,
              load: e.lazy
                  ? () =>
                        unawaited(widget.client.loadValue(widget.data.name, e))
                  : null,
            ),
          )
          .toList()
          .reversed
          .toList(),
    ),
    ..._stack,
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);

    if (!widget.data.loaded) {
      return Center(
        child: Text(widget.data.open ? 'Box is loading...' : 'Box is closed'),
      );
    }
    if (widget.data.frames.isEmpty) {
      return const Center(child: Text('Box is empty'));
    }

    final currentStack = stack;

    return DevToolsAreaPane(
      header: AreaPaneHeader(
        title: Row(
          children: [
            DevToolsButton(
              outlined: false,
              label: widget.data.name,
              onPressed: () => setState(_stack.clear),
            ),
            ..._stack.expand(
              (e) => [
                const Text('/'),
                DevToolsButton(
                  outlined: false,
                  label: e.key.toString(),
                  onPressed: () => setState(
                    () => _stack.removeRange(
                      _stack.indexOf(e) + 1,
                      _stack.length,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          if (widget.onRefresh != null && widget.data.open)
            DevToolsButton(
              icon: Icons.refresh,
              label: 'Refresh',
              outlined: false,
              onPressed: widget.onRefresh,
            ),
        ],
      ),
      child: DefaultTextStyle(
        style:
            textTheme.bodyMedium?.copyWith(overflow: TextOverflow.ellipsis) ??
            const TextStyle(),
        child: DataTableView(
          key: ValueKey('${widget.data.name}/${_stack.length}'),
          data: currentStack.last.value,
          onStack: (key, value) =>
              setState(() => _stack.add(KeyedObject(key, value))),
        ),
      ),
    );
  }
}

@immutable
class KeyedObject<T extends Object?> {
  final Object key;
  final T value;

  // Load the value if it is lazy
  final VoidCallback? load;

  bool get lazy => load != null;

  const KeyedObject(this.key, this.value, {this.load});
}

class DataTableView extends StatefulWidget {
  final List<KeyedObject> data;
  final void Function(Object key, List<KeyedObject> value) onStack;

  const DataTableView({super.key, required this.data, required this.onStack});

  @override
  State<StatefulWidget> createState() => _DataTableViewState();
}

class _DataTableViewState extends State<DataTableView> {
  final searchController = TextEditingController();

  late List<KeyedObject> filteredData = widget.data;

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DataTableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      filter(searchController.text);
    }
  }

  /// Derives field columns when all loaded non-null rows share a single
  /// [RawObject] type. Returns `null` for heterogeneous or primitive boxes.
  List<String>? _deriveRawObjectColumns() {
    String? typeName;
    final columns = <String>{};
    for (final entry in widget.data) {
      if (entry.lazy) continue;
      final value = entry.value;
      if (value == null) continue;
      if (value is! RawObject) return null;
      if (typeName == null) {
        typeName = value.name;
      } else if (typeName != value.name) {
        return null;
      }
      for (final field in value.fields) {
        columns.add(field.name);
      }
    }
    return typeName == null || columns.isEmpty ? null : columns.toList();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.data.isEmpty) {
      return const Center(child: Text('No data to display'));
    }

    final rawObjectColumns = _deriveRawObjectColumns();
    final columnCount = rawObjectColumns != null
        ? 1 + rawObjectColumns.length
        : 2;

    final largeDataset = widget.data.length > 100000;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 300,
                child: DevToolsClearableTextField(
                  controller: searchController,
                  hintText: 'Search',
                  prefixIcon: const Icon(Icons.search),
                  onChanged: !largeDataset ? filter : null,
                  onSubmitted: largeDataset ? filter : null,
                ),
              ),
              if (largeDataset) const Text('Submit to search'),
            ],
          ),
        ),
        filteredData.isEmpty
            ? const Expanded(child: Center(child: Text('No data to display')))
            : Expanded(
                child: TableView.builder(
                  rowCount: filteredData.length + 1,
                  columnCount: columnCount,
                  pinnedRowCount: 1,
                  pinnedColumnCount: 1,
                  rowBuilder: (index) => const TableSpan(
                    extent: FixedSpanExtent(20),
                    padding: SpanPadding.all(4),
                  ),
                  columnBuilder: (index) => const TableSpan(
                    extent: FixedSpanExtent(120),
                    padding: SpanPadding.all(8),
                  ),
                  cellBuilder: (context, vicinity) {
                    final TableVicinity(:row, :column) = vicinity;
                    final rowIndex = row - 1;
                    final columnIndex = column - 1;

                    if (row == 0 && column == 0) {
                      return const TableViewCell(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Text('key'),
                        ),
                      );
                    }

                    final fieldName = rawObjectColumns != null && column > 0
                        ? rawObjectColumns[columnIndex]
                        : 'value';

                    if (row == 0) {
                      return TableViewCell(
                        child: DataCellContent(
                          tooltip: fieldName,
                          child: Text(fieldName),
                        ),
                      );
                    }

                    final object = filteredData[rowIndex];
                    final lowerQuery = searchController.text.toLowerCase();

                    if (column == 0) {
                      final keyString = object.key.toString();
                      return TableViewCell(
                        child: DataCellContent(
                          tooltip: keyString,
                          highlighted:
                              lowerQuery.isNotEmpty &&
                              keyString.toLowerCase().contains(lowerQuery),
                          child: CopyableItem(
                            item: object.key,
                            child: Text(keyString),
                          ),
                        ),
                      );
                    }

                    final objectValue = object.value;
                    final Object? fieldValue;
                    if (rawObjectColumns != null && objectValue is RawObject) {
                      Object? matched;
                      for (final field in objectValue.fields) {
                        if (field.name == fieldName) {
                          matched = field.value;
                          break;
                        }
                      }
                      fieldValue = matched;
                    } else {
                      fieldValue = objectValue;
                    }

                    final String cellText;
                    final Widget cellContent;
                    final stackKey = '${object.key}.$fieldName';
                    if (object.lazy) {
                      cellText = '[Loading...]';
                      cellContent = const Text('[Loading...]');
                    } else if (fieldValue is Uint8List) {
                      cellText = 'Uint8List(${fieldValue.length} bytes)';
                      cellContent = CopyableItem(
                        item: fieldValue,
                        child: Text('[Bytes (${fieldValue.length})]'),
                      );
                    } else if (fieldValue is Map) {
                      final map = fieldValue;
                      if (map.isEmpty) {
                        cellText = '{}';
                        cellContent = const Text('[Empty Map]');
                      } else {
                        cellText = 'Map(${map.length} entries)';
                        cellContent = InkWell(
                          child: Text('[Map (${map.length})]'),
                          onTap: () => widget.onStack(stackKey, [
                            for (final entry in map.entries)
                              KeyedObject(entry.key ?? 'null', entry.value),
                          ]),
                        );
                      }
                    } else if (fieldValue is Iterable) {
                      final list = fieldValue.toList();
                      if (list.isEmpty) {
                        cellText = '[Empty]';
                        cellContent = Text(cellText);
                      } else {
                        cellText = 'Iterable(${list.length} items)';
                        cellContent = InkWell(
                          child: Text('[Iterable (${list.length})]'),
                          onTap: () => widget.onStack(stackKey, [
                            for (var i = 0; i < list.length; i++)
                              KeyedObject(i, list[i]),
                          ]),
                        );
                      }
                    } else if (fieldValue is RawObject) {
                      cellText = '{${fieldValue.name}}';
                      cellContent = InkWell(
                        child: Text(cellText),
                        onTap: () => widget.onStack(stackKey, [
                          KeyedObject(0, fieldValue),
                        ]),
                      );
                    } else if (fieldValue is RawEnum) {
                      cellText = '${fieldValue.name}.${fieldValue.value}';
                      cellContent = CopyableItem(
                        item: fieldValue,
                        child: Text(cellText),
                      );
                    } else {
                      cellText = fieldValue.toString();
                      cellContent = CopyableItem(
                        item: fieldValue,
                        child: Text(cellText),
                      );
                    }

                    final cell = DataCellContent(
                      tooltip: cellText,
                      highlighted:
                          lowerQuery.isNotEmpty &&
                          _matchesQuery(fieldValue, lowerQuery),
                      child: cellContent,
                    );

                    return TableViewCell(
                      child: column == 1 && object.lazy
                          ? FrameLoader(
                              key: ValueKey(object.key),
                              object: object,
                              child: cell,
                            )
                          : cell,
                    );
                  },
                ),
              ),
      ],
    );
  }

  void filter(String query) {
    final List<KeyedObject> newData;
    if (query.isEmpty) {
      newData = widget.data;
    } else {
      final lowerQuery = query.toLowerCase();
      newData = widget.data
          .where(
            (e) =>
                e.key.toString().toLowerCase().contains(lowerQuery) ||
                _matchesQuery(e.value, lowerQuery),
          )
          .toList();
    }

    setState(() => filteredData = newData);
  }
}

bool _matchesQuery(Object? value, String lowerQuery) => switch (value) {
  Uint8List() => false,
  RawObject(:final name, :final fields) =>
    name.toLowerCase().contains(lowerQuery) ||
        fields.any((f) => _matchesQuery(f.value, lowerQuery)),
  Map(:final entries) => entries.any(
    (e) =>
        _matchesQuery(e.key, lowerQuery) || _matchesQuery(e.value, lowerQuery),
  ),
  Iterable() => value.any((e) => _matchesQuery(e, lowerQuery)),
  _ => value.toString().toLowerCase().contains(lowerQuery),
};

/// Defers lazy frame loading for scrolling performance
class FrameLoader extends StatefulWidget {
  final KeyedObject object;
  final Widget child;

  const FrameLoader({super.key, required this.object, required this.child});

  @override
  State<StatefulWidget> createState() => _FrameLoaderState();
}

class _FrameLoaderState extends State<FrameLoader> {
  @override
  void initState() {
    super.initState();

    unawaited(load());
  }

  Future<void> load() async {
    final load = widget.object.load;
    if (load == null) return;

    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;

    load();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

class CopyableItem extends StatelessWidget {
  final Object? item;
  final Widget child;

  const CopyableItem({super.key, required this.item, required this.child});

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);

    return InkWell(
      onTap: () {
        unawaited(Clipboard.setData(ClipboardData(text: item.toString())));
        messenger.showSnackBar(
          const SnackBar(content: Text('Copied to clipboard')),
        );
      },
      child: child,
    );
  }
}

class DataCellContent extends StatelessWidget {
  final Widget child;
  final String tooltip;
  final bool highlighted;

  const DataCellContent({
    super.key,
    required this.child,
    required this.tooltip,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget widget = DevToolsTooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: child,
      ),
    );

    if (highlighted) {
      widget = ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: ColoredBox(
          color: const Color(0xFFF59E0B).withAlpha(65),
          child: widget,
        ),
      );
    }

    return widget;
  }
}
