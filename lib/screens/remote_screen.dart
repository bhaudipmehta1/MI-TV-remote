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

  Future<void> _showAddShortcutDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: RemoteTheme.bgCard,
        title: const Text('Add Shortcut'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Label (e.g. YouTube)')),
            const SizedBox(height: 8),
            TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'App URL / Deep Link')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              controller.addShortcut(nameCtrl.text, urlCtrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = controller.isAnyConnected;
    final statusLabel = controller.isWifiConnected
        ? 'Connected (Wi-Fi)'
        : (controller.isBtConnected ? 'Connected (Bluetooth)' : controller.btState);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          children: [
            // TV Name + Status + Inline Connect Button
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: RemoteTheme.bgCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: isConnected ? Colors.greenAccent.withValues(alpha: 0.6) : Colors.white12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.tv_rounded,
                    color: isConnected ? Colors.greenAccent : Colors.orangeAccent,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          controller.connectedTvLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          controller.btError ?? statusLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: isConnected ? Colors.greenAccent : RemoteTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isConnected)
                    FilledButton.tonal(
                      onPressed: () => showTvScannerSheet(context, controller),
                      child: const Text('Connect'),
                    )
                  else
                    IconButton(
                      onPressed: onOpenSettings,
                      icon: const Icon(Icons.tune_rounded, size: 20),
                      tooltip: 'Connection Settings',
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Customizable Shortcuts Strip (Add / Remove)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final s in controller.shortcuts)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InputChip(
                        label: Text(s.label, style: const TextStyle(fontSize: 12)),
                        backgroundColor: RemoteTheme.surfaceButton,
                        onPressed: () => controller.openAppLink(s),
                        onDeleted: () => controller.removeShortcut(s.id),
                        deleteIconColor: Colors.white54,
                      ),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add', style: TextStyle(fontSize: 12)),
                    backgroundColor: RemoteTheme.bgCard,
                    onPressed: () => _showAddShortcutDialog(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Top Row: Power | Voice Search | Home
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedPillButton(
                  width: 72,
                  height: 44,
                  onTap: () => controller.sendKey(RemoteKey.power),
                  child: const Icon(Icons.power_settings_new_rounded, color: RemoteTheme.textSecondary, size: 22),
                ),
                OutlinedPillButton(
                  width: 120,
                  height: 44,
                  borderColor: RemoteTheme.navActiveBlue,
                  onTap: () => controller.startVoiceInput(prompt: 'Voice search on TV'),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.mic_rounded, color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Text('Voice', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
                OutlinedPillButton(
                  width: 72,
                  height: 44,
                  onTap: () => controller.sendKey(RemoteKey.home),
                  child: const Icon(Icons.home_rounded, color: RemoteTheme.textSecondary, size: 22),
                ),
              ],
            ),

            // Center Clover D-Pad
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

            // Slider-Based Volume Control
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: RemoteTheme.surfaceButton,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.volume_off_rounded, size: 20),
                    onPressed: () => controller.sendKey(RemoteKey.mute),
                    tooltip: 'Mute',
                  ),
                  Expanded(
                    child: Slider(
                      value: controller.virtualVolume,
                      min: 0,
                      max: 100,
                      divisions: 20,
                      activeColor: RemoteTheme.navActiveBlue,
                      onChanged: (v) => controller.setVolumeFromSlider(v),
                    ),
                  ),
                  Text('${controller.virtualVolume.round()}%', style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Secondary Row: Menu | Source | CH- | CH+
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedPillButton(
                  width: 72,
                  height: 40,
                  onTap: () => controller.sendKey(RemoteKey.menu),
                  child: const Text('MENU', style: TextStyle(fontSize: 12, color: RemoteTheme.textSecondary)),
                ),
                OutlinedPillButton(
                  width: 72,
                  height: 40,
                  onTap: () => controller.sendKey(RemoteKey.input),
                  child: const Icon(Icons.input_rounded, size: 20, color: RemoteTheme.textSecondary),
                ),
                OutlinedPillButton(
                  width: 72,
                  height: 40,
                  onTap: () => controller.sendKey(RemoteKey.chDown),
                  child: const Text('CH −', style: TextStyle(fontSize: 12, color: RemoteTheme.textSecondary)),
                ),
                OutlinedPillButton(
                  width: 72,
                  height: 40,
                  onTap: () => controller.sendKey(RemoteKey.chUp),
                  child: const Text('CH +', style: TextStyle(fontSize: 12, color: RemoteTheme.textSecondary)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
