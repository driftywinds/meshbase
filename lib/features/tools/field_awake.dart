import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/strings.dart';

/// Applies a window flag only while the opted-in Field route is visible.
/// No service, wake lock or stored preference is involved.
class FieldAwake extends StatefulWidget {
  const FieldAwake({
    required this.child,
    this.enabled = false,
    this.onError,
    super.key,
  });

  final Widget child;
  final bool enabled;
  final VoidCallback? onError;

  @override
  State<FieldAwake> createState() => _FieldAwakeState();
}

class _FieldAwakeState extends State<FieldAwake> with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.dw.meshbase/field');
  bool _current = false;
  bool _active = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current = ModalRoute.isCurrentOf(context) ?? false;
    _sync();
  }

  @override
  void didUpdateWidget(FieldAwake oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync();

  void _sync() {
    final awake =
        widget.enabled &&
        _current &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (awake == _active) return;
    _active = awake;
    unawaited(_apply(awake, ++_generation));
  }

  Future<void> _apply(bool awake, int generation) async {
    try {
      await _channel.invokeMethod<void>('keepScreenAwake', awake);
    } on Object {
      if (!mounted || generation != _generation) return;
      _active = false;
      if (!_current) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(strings.fieldAwakeCouldnTChangeTheScreenTimeout),
        ),
      );
      widget.onError?.call();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_active) unawaited(_apply(false, ++_generation));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
