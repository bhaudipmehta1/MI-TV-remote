import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/remote_theme.dart';
import 'remote_buttons.dart';

class GradientCloverDpad extends StatelessWidget {
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onLeft;
  final VoidCallback onRight;
  final VoidCallback onOk;
  final VoidCallback onTools;
  final VoidCallback onInfo;
  final VoidCallback onBack;
  final VoidCallback onExit;

  const GradientCloverDpad({
    super.key,
    required this.onUp,
    required this.onDown,
    required this.onLeft,
    required this.onRight,
    required this.onOk,
    required this.onTools,
    required this.onInfo,
    required this.onBack,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = math.min(constraints.maxWidth, 320);
        final double size = width;
        final double cornerBtn = size * 0.21;
        final double dirBtn = size * 0.205;
        final double okBtn = size * 0.235;
        final double armOffset = size * 0.285;

        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Glowing gradient clover outline
              CustomPaint(
                size: Size(size * 0.88, size * 0.88),
                painter: _CloverBorderPainter(),
              ),

              // 4 Corner Buttons (TOOLS, INFO, Back, EXIT)
              Positioned(
                top: size * 0.04,
                left: size * 0.02,
                child: SurfaceRoundButton(
                  size: cornerBtn,
                  onTap: onTools,
                  child: const Text(
                    'TOOLS',
                    style: TextStyle(
                      color: RemoteTheme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: size * 0.04,
                right: size * 0.02,
                child: SurfaceRoundButton(
                  size: cornerBtn,
                  onTap: onInfo,
                  child: const Text(
                    'INFO',
                    style: TextStyle(
                      color: RemoteTheme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: size * 0.04,
                left: size * 0.02,
                child: SurfaceRoundButton(
                  size: cornerBtn,
                  onTap: onBack,
                  child: const Icon(Icons.undo_rounded, color: RemoteTheme.textSecondary, size: 26),
                ),
              ),
              Positioned(
                bottom: size * 0.04,
                right: size * 0.02,
                child: SurfaceRoundButton(
                  size: cornerBtn,
                  onTap: onExit,
                  child: const Text(
                    'EXIT',
                    style: TextStyle(
                      color: RemoteTheme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),

              // Up
              Transform.translate(
                offset: Offset(0, -armOffset),
                child: SurfaceRoundButton(
                  size: dirBtn,
                  repeat: true,
                  onTap: onUp,
                  child: const Icon(Icons.arrow_drop_up_rounded, color: RemoteTheme.textPrimary, size: 36),
                ),
              ),
              // Down
              Transform.translate(
                offset: Offset(0, armOffset),
                child: SurfaceRoundButton(
                  size: dirBtn,
                  repeat: true,
                  onTap: onDown,
                  child: const Icon(Icons.arrow_drop_down_rounded, color: RemoteTheme.textPrimary, size: 36),
                ),
              ),
              // Left
              Transform.translate(
                offset: Offset(-armOffset, 0),
                child: SurfaceRoundButton(
                  size: dirBtn,
                  repeat: true,
                  onTap: onLeft,
                  child: const Icon(Icons.arrow_left_rounded, color: RemoteTheme.textPrimary, size: 36),
                ),
              ),
              // Right
              Transform.translate(
                offset: Offset(armOffset, 0),
                child: SurfaceRoundButton(
                  size: dirBtn,
                  repeat: true,
                  onTap: onRight,
                  child: const Icon(Icons.arrow_right_rounded, color: RemoteTheme.textPrimary, size: 36),
                ),
              ),

              // Center Gradient OK Button
              RepeatableTap(
                onAction: onOk,
                child: Container(
                  width: okBtn,
                  height: okBtn,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RemoteTheme.accentGradient,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFE91E63).withValues(alpha: 0.35),
                        blurRadius: 16,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'OK',
                    style: TextStyle(
                      color: RemoteTheme.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CloverBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    // Smooth rounded cross / clover path using two overlapping rounded rectangles
    final armThickness = w * 0.36;
    final radius = Radius.circular(armThickness * 0.5);

    final verticalRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: armThickness, height: h),
      radius,
    );
    final horizontalRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: w, height: armThickness),
      radius,
    );

    final vPath = Path()..addRRect(verticalRect);
    final hPath = Path()..addRRect(horizontalRect);
    final unionPath = Path.combine(PathOperation.union, vPath, hPath);

    final shader = RemoteTheme.accentGradient.createShader(Rect.fromLTWH(0, 0, w, h));

    // Soft outer glow
    final glowPaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawPath(unionPath, glowPaint);

    // Crisp gradient stroke
    final strokePaint = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawPath(unionPath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
