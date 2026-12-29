import 'package:flutter/material.dart';

import '../services/game_backend.dart';
import '../services/race_engine.dart';

String describeError(Object e) => switch (e) {
      OfflineException() => 'No connection. Check your network and try again.',
      GameRuleException(:final message) => message,
      AuthFailure(:final message) => message,
      EngineUnavailable() =>
        'This build does not include the 3D game yet. See docs/bridge.md.',
      _ => 'Something went wrong. Try again.',
    };

/// Runs a user action, showing any failure. Returns whether it succeeded.
Future<bool> attempt(BuildContext context, Future<void> Function() run) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await run();
    return true;
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(describeError(e))));
    return false;
  }
}

/// Loads data with progress, error and retry states. Keeps old data while reloading.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext, T data, Future<void> Function() reload)
      builder;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? _data;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final data = await widget.load();
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (_error case final error? when data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(describeError(error), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(
                  onPressed: _reload, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    if (data == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _reload,
      child: widget.builder(context, data, _reload),
    );
  }
}
