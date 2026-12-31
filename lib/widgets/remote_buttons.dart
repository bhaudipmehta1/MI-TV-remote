import 'dart:async';

import 'package:flutter/material.dart';
import '../theme/remote_theme.dart';

/// Press-and-hold wrapper supporting optional auto-repeat (for D-pad, Vol, Ch).
class RepeatableTap extends StatefulWidget {
  final Widget child;
  final VoidCallback onAction;
  final bool repeat;
  final BorderRadius? borderRadius;

  const RepeatableTap({
    super.key,
    required this.child,
    required this.onAction,
    this.repeat = false,
    this.borderRadius,
  });

  @override
  State<RepeatableTap> createState() => _RepeatableTapState();
}

class _RepeatableTapState extends State<RepeatableTap> {
  Timer? _initialDelay;
  Timer? _repeatTimer;
  bool _pressed = false;

  void _startHold() {
    setState(() => _pressed = true);
    widget.onAction();
    if (!widget.repeat) return;
    _initialDelay?.cancel();
    _repeatTimer?.cancel();
    _initialDelay = Timer(const Duration(milliseconds: 360), () {
      _repeatTimer = Timer.periodic(const Duration(milliseconds: 115), (_) {
        widget.onAction();
      });
    });
  }

  void _stopHold() {
    _initialDelay?.cancel();
    _repeatTimer?.cancel();
    if (mounted && _pressed) {
      setState(() => _pressed = false);
    }
  }

  @override
  void dispose() {
    _initialDelay?.cancel();
    _repeatTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _startHold(),
      onTapUp: (_) => _stopHold(),
      onTapCancel: _stopHold,
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 70),
        child: widget.child,
      ),
    );
  }
}

class OutlinedPillButton extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  final double width;
  final double height;
  final Color? borderColor;

  const OutlinedPillButton({
    super.key,
    required this.child,
    required this.onTap,
    this.width = 76,
    this.height = 44,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return RepeatableTap(
      onAction: onTap,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: RemoteTheme.bgDark.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: borderColor ?? RemoteTheme.borderMuted,
            width: borderColor != null ? 1.6 : 1.1,
          ),
        ),
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

class SurfaceRoundButton extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  final double size;
  final bool repeat;

  const SurfaceRoundButton({
    super.key,
    required this.child,
    required this.onTap,
    this.size = 66,
    this.repeat = false,
  });

  @override
  Widget build(BuildContext context) {
    return RepeatableTap(
      onAction: onTap,
      repeat: repeat,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: RemoteTheme.surfaceButton,
          borderRadius: BorderRadius.circular(size * 0.44),
        ),
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

class RockerPill extends StatelessWidget {
  final String label;
  final VoidCallback onPlus;
  final VoidCallback onMinus;

  const RockerPill({
    super.key,
    required this.label,
    required this.onPlus,
    required this.onMinus,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 174,
      decoration: BoxDecoration(
        color: RemoteTheme.surfaceButton,
        borderRadius: BorderRadius.circular(36),
      ),
      child: Column(
        children: [
          Expanded(
            child: RepeatableTap(
              onAction: onPlus,
              repeat: true,
              child: const Center(
                child: Icon(Icons.add, color: RemoteTheme.textPrimary, size: 24),
              ),
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: RemoteTheme.textSecondary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.8,
            ),
          ),
          Expanded(
            child: RepeatableTap(
              onAction: onMinus,
              repeat: true,
              child: const Center(
                child: Icon(Icons.remove, color: RemoteTheme.textPrimary, size: 24),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
