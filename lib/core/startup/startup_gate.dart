import 'dart:async';

import 'package:flutter/material.dart';

import '../localization/app_language.dart';

/// Paints before platform storage work and keeps failed startup recoverable.
/// A timeout does not cancel a platform call: retries share any pending work.
class StartupGate extends StatefulWidget {
  const StartupGate({
    super.key,
    required this.prepare,
    required this.child,
    this.timeout = const Duration(seconds: 15),
  });

  final Future<void> Function() prepare;
  final Widget child;
  final Duration timeout;

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  Future<void>? _pending;
  bool _ready = false;
  bool _busy = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _prepare();
    });
  }

  Future<void> _prepare() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final pending = _pending ??= Future<void>.sync(
        widget.prepare,
      ).whenComplete(() => _pending = null);
      await pending.timeout(widget.timeout);
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      // Do not expose storage errors, erase credentials or enter the app early.
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return widget.child;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Momiq', style: TextStyle(fontSize: 32)),
                const SizedBox(height: 24),
                if (_busy) const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  context.tr(
                    _failed
                        ? 'Ilovani ochib bo‘lmadi. Qayta urinib ko‘ring. Ma’lumotlaringiz saqlanadi.'
                        : 'Ilova tayyorlanmoqda…',
                  ),
                  textAlign: TextAlign.center,
                ),
                if (_failed)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: FilledButton(
                      onPressed: _busy ? null : _prepare,
                      child: Text(context.tr('Qayta urinish')),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
