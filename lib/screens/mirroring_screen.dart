import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/remote_controller.dart';
import '../theme/remote_theme.dart';

class MirroringScreen extends StatelessWidget {
  final RemoteController controller;
  const MirroringScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final isServing = controller.mediaServer.isRunning;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Column(
          children: [
            const SizedBox(height: 12),

            // Hero Gradient Screen Mirroring Card (matches screenshot 3)
            InkWell(
              onTap: controller.openNativeScreenMirroring,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: double.infinity,
                height: 86,
                padding: const EdgeInsets.symmetric(horizontal: 22),
                decoration: BoxDecoration(
                  gradient: RemoteTheme.heroCardGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFE91E63).withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.8),
                      ),
                      child: const Center(
                        child: Icon(Icons.cast_rounded, color: Colors.white, size: 22),
                      ),
                    ),
                    const SizedBox(width: 18),
                    const Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Screen Mirroring',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Opens Android Cast / Wireless Display',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Photos / Videos / Audio Local Cast Cards
            _MediaCard(
              icon: Icons.photo_library_outlined,
              label: 'Photos',
              onTap: () => controller.pickAndCastLocalMedia('image/*'),
            ),
            const SizedBox(height: 18),
            _MediaCard(
              icon: Icons.videocam_rounded,
              label: 'Videos',
              onTap: () => controller.pickAndCastLocalMedia('video/*'),
            ),
            const SizedBox(height: 18),
            _MediaCard(
              icon: Icons.graphic_eq_rounded,
              label: 'Audio',
              onTap: () => controller.pickAndCastLocalMedia('audio/*'),
            ),

            const Spacer(),

            // Active local HTTP media stream banner (if sharing a file)
            if (isServing && controller.lastMediaUrl != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: RemoteTheme.bgCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.podcasts_rounded, color: Colors.greenAccent, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Serving: ${controller.mediaServer.currentFileName ?? "Media"}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: controller.lastMediaUrl!));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Copied LAN media URL')),
                            );
                          },
                          tooltip: 'Copy LAN URL',
                        ),
                        IconButton(
                          icon: const Icon(Icons.stop_circle_outlined, size: 20, color: Colors.redAccent),
                          onPressed: controller.stopMediaServer,
                          tooltip: 'Stop Sharing',
                        ),
                      ],
                    ),
                    Text(
                      controller.lastMediaUrl!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: RemoteTheme.textSecondary),
                    ),
                  ],
                ),
              )
            else
              Text(
                controller.status,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: RemoteTheme.textSecondary),
              ),
          ],
        ),
      ),
    );
  }
}

class _MediaCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MediaCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        height: 78,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          color: RemoteTheme.surfaceButton,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(icon, color: RemoteTheme.textPrimary, size: 30),
            const SizedBox(width: 22),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: RemoteTheme.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: RemoteTheme.textSecondary, size: 28),
          ],
        ),
      ),
    );
  }
}
