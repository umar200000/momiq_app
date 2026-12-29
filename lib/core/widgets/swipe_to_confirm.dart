import 'package:flutter/material.dart';

/// A button that is confirmed by dragging its thumb from left to right, so an
/// important step is not triggered by an accidental tap.
class SwipeToConfirm extends StatefulWidget {
  const SwipeToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.enabled = true,
    this.onDisabledTap,
    this.color = const Color(0xFFBD8C43),
  });
  final String label;

  /// Runs the confirmed step. The thumb shows progress until it completes and
  /// then returns to the start, so a failed step can be swiped again.
  final Future<void> Function() onConfirmed;
  final bool enabled;

  /// Called when the disabled button is touched, to say what is missing.
  final VoidCallback? onDisabledTap;
  final Color color;
  @override
  State<SwipeToConfirm> createState() => _SwipeToConfirmState();
}

class _SwipeToConfirmState extends State<SwipeToConfirm> {
  static const _thumb = 52.0, _gap = 4.0;
  double _x = 0;
  bool _dragging = false, _busy = false;

  /// True while the confirmed step is running.
  bool get busy => _busy;

  Future<void> _confirm() async {
    if (!widget.enabled || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.onConfirmed();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _x = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final max = bounds.maxWidth - _thumb - _gap * 2;
      final active = widget.enabled && !_busy;
      final x = _busy ? max : _x.clamp(0.0, max);
      return Semantics(
        button: true,
        enabled: active,
        label: widget.label,
        onTap: active ? _confirm : null,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: widget.enabled ? null : widget.onDisabledTap,
          child: Opacity(
            opacity: widget.enabled ? 1 : .5,
            child: Container(
              height: _thumb + _gap * 2,
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: widget.color.withValues(alpha: .5)),
              ),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // The travelled part fills with colour as the thumb moves.
                  AnimatedContainer(
                    duration: Duration(milliseconds: _dragging ? 0 : 200),
                    width: x + _thumb + _gap * 2,
                    decoration: BoxDecoration(
                      color: widget.color.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(left: _thumb, right: 12),
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF4B2C1C),
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: Duration(milliseconds: _dragging ? 0 : 200),
                    left: _gap + x,
                    child: GestureDetector(
                      key: const ValueKey('swipeThumb'),
                      onHorizontalDragStart: active
                          ? (_) => setState(() => _dragging = true)
                          : null,
                      onHorizontalDragUpdate: active
                          ? (d) => setState(
                              () => _x = (_x + d.delta.dx).clamp(0.0, max),
                            )
                          : null,
                      onHorizontalDragEnd: active
                          ? (_) {
                              final reached = _x >= max * .88;
                              setState(() {
                                _dragging = false;
                                _x = reached ? max : 0;
                              });
                              if (reached) _confirm();
                            }
                          : null,
                      child: Container(
                        width: _thumb,
                        height: _thumb,
                        decoration: BoxDecoration(
                          color: widget.color,
                          shape: BoxShape.circle,
                        ),
                        child: _busy
                            ? const Padding(
                                padding: EdgeInsets.all(15),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.keyboard_double_arrow_right_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
