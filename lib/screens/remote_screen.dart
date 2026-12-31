import 'package:flutter/material.dart';
import '../models/remote_models.dart';
import '../services/remote_controller.dart';
import '../theme/remote_theme.dart';
import '../widgets/gradient_dpad.dart';
import '../widgets/remote_buttons.dart';
import '../widgets/tv_scanner_sheet.dart';

class RemoteScreen extends StatelessWidget {
  final RemoteController controller;
  final VoidCallback onOpenSettings;

  const RemoteScreen({
    super.key,
    required this.controller,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        child: Column(
          children: [
            // Compact live connection status pill (tap to scan/connect)
            _ConnectionBar(
              controller: controller,
              onTapWifi: () => showTvScannerSheet(context, controller),
              onTapBt: onOpenSettings,
            ),
            if (controller.isWifiConnected && controller.wifiLiveSummary != null) ...[
              const SizedBox(height: 5),
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    controller.wifiLiveSummary!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: RemoteTheme.textSecondary),
                  ),
                ),
              ),
            ],
            if (!controller.hasSavedTvs) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: RemoteTheme.bgCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tap to Scan Wi-Fi TV or Set Up Bluetooth',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: () => showTvScannerSheet(context, controller),
                          icon: const Icon(Icons.wifi_find_rounded, size: 17),
                          label: const Text('Scan Wi-Fi TV'),
                        ),
                        TextButton.icon(
                          onPressed: onOpenSettings,
                          icon: const Icon(Icons.bluetooth_rounded, size: 17),
                          label: const Text('Set Up Bluetooth'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),

            // Top Row: Power & Home (matching reference screenshot 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedPillButton(
                  width: 78,
                  height: 44,
                  onTap: () => controller.sendKey(RemoteKey.power),
                  child: const Icon(Icons.power_settings_new_rounded, color: RemoteTheme.textSecondary, size: 22),
                ),
                OutlinedPillButton(
                  width: 78,
                  height: 44,
                  onTap: () => controller.sendKey(RemoteKey.home),
                  child: const Icon(Icons.home_rounded, color: RemoteTheme.textSecondary, size: 22),
                ),
              ],
            ),

            // Center Clover D-Pad + Corner Buttons
            Expanded(
              child: Center(
                child: GradientCloverDpad(
                  onUp: () => controller.sendKey(RemoteKey.up),
                  onDown: () => controller.sendKey(RemoteKey.down),
                  onLeft: () => controller.sendKey(RemoteKey.left),
                  onRight: () => controller.sendKey(RemoteKey.right),
                  onOk: () => controller.sendKey(RemoteKey.ok),
                  onTools: () => controller.sendKey(RemoteKey.tools),
                  onInfo: () => controller.sendKey(RemoteKey.info),
                  onBack: () => controller.sendKey(RemoteKey.back),
                  onExit: () => controller.sendKey(RemoteKey.exit),
                ),
              ),
            ),

            // Bottom Row: VOL rocker | MENU / MUTE / SOURCE | CH rocker
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                RockerPill(
                  label: 'VOL',
                  onPlus: () => controller.sendKey(RemoteKey.volUp),
                  onMinus: () => controller.sendKey(RemoteKey.volDown),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedPillButton(
                      width: 80,
                      height: 42,
                      onTap: () => controller.sendKey(RemoteKey.menu),
                      child: const Text(
                        'MENU',
                        style: TextStyle(color: RemoteTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                    ),
                    const SizedBox(height: 18),
                    OutlinedPillButton(
                      width: 80,
                      height: 42,
                      onTap: () => controller.sendKey(RemoteKey.mute),
                      child: const Icon(Icons.volume_off_rounded, color: RemoteTheme.textSecondary, size: 22),
                    ),
                    const SizedBox(height: 18),
                    OutlinedPillButton(
                      width: 80,
                      height: 42,
                      onTap: () => controller.sendKey(RemoteKey.input),
                      child: const Icon(Icons.input_rounded, color: RemoteTheme.textSecondary, size: 22),
                    ),
                  ],
                ),
                RockerPill(
                  label: 'CH',
                  onPlus: () => controller.sendKey(RemoteKey.chUp),
                  onMinus: () => controller.sendKey(RemoteKey.chDown),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

class _ConnectionBar extends StatelessWidget {
  final RemoteController controller;
  final VoidCallback onTapWifi;
  final VoidCallback onTapBt;

  const _ConnectionBar({
    required this.controller,
    required this.onTapWifi,
    required this.onTapBt,
  });

  @override
  Widget build(BuildContext context) {
    final wifiOn = controller.isWifiConnected;
    final btOn = controller.isBtConnected;

    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: onTapWifi,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: RemoteTheme.bgCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: controller.isAnyConnected ? Colors.greenAccent.withValues(alpha: 0.6) : Colors.white12,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: controller.isAnyConnected ? Colors.greenAccent : Colors.orangeAccent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      controller.connectedTvLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _MiniModeChip(
          icon: Icons.wifi_rounded,
          active: wifiOn,
          onTap: onTapWifi,
        ),
        const SizedBox(width: 6),
        _MiniModeChip(
          icon: Icons.bluetooth_rounded,
          active: btOn,
          onTap: onTapBt,
        ),
      ],
    );
  }
}

class _MiniModeChip extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _MiniModeChip({
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: active ? Colors.green.withValues(alpha: 0.22) : RemoteTheme.bgCard,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: active ? Colors.greenAccent : Colors.white12),
        ),
        child: Icon(
          icon,
          size: 16,
          color: active ? Colors.greenAccent : RemoteTheme.textSecondary,
        ),
      ),
    );
  }
}
