import 'package:flutter/material.dart';
import '../models/remote_models.dart';
import '../services/remote_controller.dart';
import '../theme/remote_theme.dart';
import '../widgets/tv_scanner_sheet.dart';

class SettingsScreen extends StatelessWidget {
  final RemoteController controller;
  const SettingsScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final ctrl = controller;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          // Top Gradient Connection Hero Card (replaces Unimote's paywall banner!)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: RemoteTheme.heroCardGradient,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.settings_remote_rounded, color: Colors.white, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ctrl.connectedTvLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Wi-Fi: ${ctrl.isWifiConnected ? "Connected" : "Off"}  •  BT HID: ${ctrl.isBtConnected ? "Connected" : "Off"}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  ctrl.status,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 1. Scan & Connect Wi-Fi TV (One-time pairing)
          _SettingsRowCard(
            icon: Icons.wifi_find_rounded,
            title: 'Scan & Connect TV (Wi-Fi)',
            subtitle: ctrl.savedTvs.isNotEmpty
                ? 'Saved pairing active — reconnects without code'
                : 'Auto-discover Mi Pro TV on same Wi-Fi',
            onTap: () => showTvScannerSheet(context, ctrl),
          ),
          const SizedBox(height: 12),

          // 2. Quick Reconnect Saved TV
          _SettingsRowCard(
            icon: Icons.link_rounded,
            title: 'Reconnect to Saved TV',
            subtitle: ctrl.isWifiConnected
                ? 'Connected to ${ctrl.activeWifiTv?.ip ?? "TV"}'
                : 'Auto-heals IP changes without asking for PIN',
            onTap: () => ctrl.reconnectSavedWifi(silent: false, allowDhcpHeal: true),
          ),
          const SizedBox(height: 12),

          // 3. Bluetooth HID Setup (Offline / No Wi-Fi needed)
          _SettingsRowCard(
            icon: Icons.bluetooth_connected_rounded,
            title: 'Bluetooth HID Setup',
            subtitle: ctrl.isBtConnected
                ? 'Connected to ${ctrl.connectedBtName ?? "TV"} (works offline)'
                : 'Use remote without Wi-Fi (Android 9+)',
            onTap: () => _showBluetoothSheet(context, ctrl),
          ),
          const SizedBox(height: 18),

          // Transport Priority Selector
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'TRANSPORT MODE',
              style: TextStyle(fontSize: 11, letterSpacing: 1, color: RemoteTheme.textSecondary),
            ),
          ),
          SegmentedButton<TransportMode>(
            segments: const [
              ButtonSegment(value: TransportMode.auto, label: Text('Auto')),
              ButtonSegment(value: TransportMode.wifi, label: Text('Wi-Fi')),
              ButtonSegment(value: TransportMode.bluetooth, label: Text('BT HID')),
            ],
            selected: {ctrl.mode},
            onSelectionChanged: (s) => ctrl.setTransportMode(s.first),
          ),
          const SizedBox(height: 18),

          // Preferences Toggles
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'PREFERENCES',
              style: TextStyle(fontSize: 11, letterSpacing: 1, color: RemoteTheme.textSecondary),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: RemoteTheme.surfaceButton,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Haptic Feedback'),
                  subtitle: const Text('Vibrate lightly on button presses', style: TextStyle(fontSize: 12)),
                  value: ctrl.hapticsEnabled,
                  onChanged: ctrl.setHapticsEnabled,
                ),
                const Divider(height: 1, color: Colors.white12),
                SwitchListTile(
                  title: const Text('Phone Volume Keys Control TV'),
                  subtitle: const Text('Use physical volume rocker while app is open', style: TextStyle(fontSize: 12)),
                  value: ctrl.hardwareVolEnabled,
                  onChanged: ctrl.setHardwareVolEnabled,
                ),
                const Divider(height: 1, color: Colors.white12),
                SwitchListTile(
                  title: const Text('A/B/C/D as App Shortcuts'),
                  subtitle: const Text('On: YouTube/Netflix/Prime/Hotstar • Off: Color Keys', style: TextStyle(fontSize: 12)),
                  value: ctrl.appShortcutsMode,
                  onChanged: ctrl.setAppShortcutsMode,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Saved Paired TVs Management
          if (ctrl.savedTvs.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'SAVED PAIRED TVS',
                style: TextStyle(fontSize: 11, letterSpacing: 1, color: RemoteTheme.textSecondary),
              ),
            ),
            for (final tv in ctrl.savedTvs)
              Card(
                color: RemoteTheme.surfaceButton,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                child: ListTile(
                  leading: const Icon(Icons.tv_rounded, color: Colors.greenAccent),
                  title: Text(tv.name),
                  subtitle: Text('${tv.ip}${tv.model != null ? " • ${tv.model}" : ""}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                    tooltip: 'Forget TV',
                    onPressed: () => ctrl.forgetSavedTv(tv.fingerprint),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Future<void> _showBluetoothSheet(BuildContext context, RemoteController ctrl) async {
    await ctrl.initBluetoothHid();
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: RemoteTheme.bgCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => AnimatedBuilder(
        animation: ctrl,
        builder: (context, _) {
          final devices = ctrl.pairedBtDevices;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Bluetooth HID Remote (Offline)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  'State: ${ctrl.btState}${ctrl.connectedBtName != null ? " (${ctrl.connectedBtName})" : ""}',
                  style: const TextStyle(fontSize: 12, color: RemoteTheme.textSecondary),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => ctrl.initBluetoothHid(),
                        child: const Text('1. Refresh HID'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: ctrl.makeBluetoothDiscoverable,
                        child: const Text('2. Discoverable'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (devices.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No paired Bluetooth devices found. Tap "2. Discoverable", then on Mi TV open Settings > Remotes & Accessories > Add accessory.',
                      style: TextStyle(fontSize: 13, color: RemoteTheme.textSecondary),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: devices.length,
                      itemBuilder: (_, i) {
                        final dev = devices[i];
                        final addr = dev['address'] ?? '';
                        final name = dev['name'] ?? 'Unknown';
                        final isThisConnected = ctrl.isBtConnected && ctrl.selectedBtAddress == addr;
                        return Card(
                          color: RemoteTheme.surfaceButton,
                          child: ListTile(
                            leading: Icon(
                              Icons.bluetooth_rounded,
                              color: isThisConnected ? Colors.greenAccent : RemoteTheme.textSecondary,
                            ),
                            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(addr, style: const TextStyle(fontSize: 11)),
                            trailing: FilledButton(
                              onPressed: () => isThisConnected
                                  ? ctrl.disconnectBluetooth()
                                  : ctrl.connectBluetooth(addr),
                              child: Text(isThisConnected ? 'Disconnect' : 'Connect'),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SettingsRowCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SettingsRowCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: BoxDecoration(
          color: RemoteTheme.surfaceButton,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(icon, color: RemoteTheme.textPrimary, size: 24),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: RemoteTheme.textSecondary)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: RemoteTheme.textSecondary),
          ],
        ),
      ),
    );
  }
}
