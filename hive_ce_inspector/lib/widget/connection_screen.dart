import 'dart:async';

import 'package:devtools_extensions/devtools_extensions.dart';
import 'package:hive_ce_inspector/service/connect_client.dart';
import 'package:hive_ce_inspector/widget/connected_layout.dart';
import 'package:material_ui/material_ui.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionPageState();
}

class _ConnectionPageState extends State<ConnectionScreen> {
  ConnectClient? _client;
  Object? _error;
  var _connecting = false;
  var _connectedWithDtd = false;
  var _connectionGeneration = 0;

  @override
  void initState() {
    super.initState();
    serviceManager.connectedState.addListener(_handleConnectionChanged);
    serviceManager.isolateManager.mainIsolate.addListener(
      _handleConnectionChanged,
    );
    dtdManager.connection.addListener(_handleConnectionChanged);
    if (serviceManager.connectedState.value.connected) {
      unawaited(_connect(notify: false));
    }
  }

  @override
  void dispose() {
    serviceManager.connectedState.removeListener(_handleConnectionChanged);
    serviceManager.isolateManager.mainIsolate.removeListener(
      _handleConnectionChanged,
    );
    dtdManager.connection.removeListener(_handleConnectionChanged);
    _client?.dispose();
    super.dispose();
  }

  void _handleConnectionChanged() {
    if (!serviceManager.connectedState.value.connected) {
      _connectionGeneration++;
      _client?.dispose();
      _connectedWithDtd = false;
      if (_client != null || _error != null || _connecting) {
        setState(() {
          _client = null;
          _error = null;
          _connecting = false;
        });
      }
      return;
    }

    final currentIsolateId =
        serviceManager.isolateManager.mainIsolate.value?.id;
    final hasDtd = dtdManager.connection.value != null;
    final client = _client;
    if (client != null &&
        currentIsolateId != null &&
        client.isolateId == currentIsolateId &&
        _connectedWithDtd == hasDtd) {
      return;
    }

    unawaited(_connect());
  }

  Future<void> _connect({bool notify = true}) async {
    final generation = ++_connectionGeneration;
    final hasDtd = dtdManager.connection.value != null;
    _client?.dispose();
    _client = null;
    _error = null;
    _connecting = true;
    _connectedWithDtd = false;
    if (notify && mounted) {
      setState(() {});
    }

    try {
      final client = await ConnectClient.connect();
      if (!mounted || generation != _connectionGeneration) {
        client.dispose();
        return;
      }
      setState(() {
        _client = client;
        _connectedWithDtd = hasDtd;
        _connecting = false;
      });
    } catch (e) {
      if (!mounted || generation != _connectionGeneration) return;
      setState(() {
        _error = e;
        _connecting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;
    if (client != null) {
      return _BoxesLoader(key: ValueKey(client), client: client);
    }

    final error = _error;
    if (error != null && !_connecting) {
      return _ErrorState(
        message: 'Failed to connect to Hive CE: $error',
        onRetry: _connect,
      );
    }

    return const _LoadingState(message: 'Connecting to Hive CE...');
  }
}

class _BoxesLoader extends StatefulWidget {
  const _BoxesLoader({super.key, required this.client});

  final ConnectClient client;

  @override
  State<_BoxesLoader> createState() => _BoxesLoaderState();
}

class _BoxesLoaderState extends State<_BoxesLoader> {
  List<String>? _boxes;
  StreamSubscription<String>? _registeredSubscription;

  @override
  void initState() {
    super.initState();
    _registeredSubscription = widget.client.boxRegistered.listen((name) {
      if (!mounted || _boxes != null) return;
      setState(() => _boxes = [name]);
    });
    unawaited(_loadBoxes());
  }

  @override
  void dispose() {
    unawaited(_registeredSubscription?.cancel());
    super.dispose();
  }

  Future<void> _loadBoxes() async {
    try {
      final boxes = await widget.client.listBoxes();
      if (!mounted) return;
      setState(() => _boxes = boxes);
    } catch (_) {
      // Wait and try again until HiveConnect extension is registered
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted || _boxes != null) return;
      unawaited(_loadBoxes());
    }
  }

  @override
  Widget build(BuildContext context) {
    final boxes = _boxes;
    if (boxes == null) {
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
          Image.asset('web/icons/Icon-192.png', width: 56, height: 56),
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

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final colorScheme = ColorScheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Image.asset('web/icons/Icon-192.png', width: 56, height: 56),
            Text(
              message,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: colorScheme.error),
            ),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
