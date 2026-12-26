import 'package:devtools_extensions/devtools_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_inspector/service/connect_client.dart';
import 'package:hive_ce_inspector/widget/connected_layout.dart';
import 'package:hive_ce_inspector/widget/hive_ce_logo.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionPageState();
}

class _ConnectionPageState extends State<ConnectionScreen> {
  @override
  Widget build(BuildContext context) {
    const loading = _LoadingState(message: 'Connecting to Hive CE...');

    return ValueListenableBuilder(
      valueListenable: serviceManager.connectedState,
      builder: (context, serviceConnection, child) => ValueListenableBuilder(
        valueListenable: dtdManager.connection,
        builder: (context, dtdConnection, child) {
          if (serviceConnection.connected && dtdConnection != null) {
            return FutureBuilder(
              future: ConnectClient.connect(),
              builder: (context, snapshot) {
                final data = snapshot.data;
                if (data != null) {
                  return _BoxesLoader(client: data);
                } else {
                  return loading;
                }
              },
            );
          } else {
            return loading;
          }
        },
      ),
    );
  }
}

class _BoxesLoader extends StatefulWidget {
  const _BoxesLoader({required this.client});

  final ConnectClient client;

  @override
  State<_BoxesLoader> createState() => _BoxesLoaderState();
}

class _BoxesLoaderState extends State<_BoxesLoader> {
  final boxes = <String>[];

  @override
  void initState() {
    _initState();
    super.initState();
  }

  void _initState() async {
    try {
      final boxes = await widget.client.listBoxes();
      if (!mounted) return;
      setState(() => this.boxes.addAll(boxes));
    } catch (_) {
      // Wait and try again
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      _initState();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (boxes.isEmpty) {
      return const _LoadingState(message: 'Waiting for open Hive CE boxes...');
    }

    return ConnectedLayout(client: widget.client, boxes: boxes);
  }
}

class _LoadingState extends StatelessWidget {
  final String message;

  const _LoadingState({required this.message});

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final colorScheme = ColorScheme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          const HiveCeLogo(size: 56),
          const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          Text(
            message,
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
