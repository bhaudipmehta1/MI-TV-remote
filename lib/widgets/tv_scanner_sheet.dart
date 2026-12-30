import 'package:flutter/material.dart';
import '../services/remote_controller.dart';
import '../theme/remote_theme.dart';

Future<void> showTvScannerSheet(BuildContext context, RemoteController controller) async {
  // Start Wi-Fi scan automatically when sheet opens
  controller.scanWifiTvs();

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: RemoteTheme.bgCard,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _TvScannerSheetContent(controller: controller),
  );

  await controller.stopWifiScan();
}

class _TvScannerSheetContent extends StatefulWidget {
  final RemoteController controller;
  const _TvScannerSheetContent({required this.controller});

  @override
  State<_TvScannerSheetContent> createState() => _TvScannerSheetContentState();
}

class _TvScannerSheetContentState extends State<_TvScannerSheetContent> {
  final _manualIpCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.controller.savedTvs.isNotEmpty) {
      _manualIpCtrl.text = widget.controller.savedTvs.first.ip;
    } else if (widget.controller.localWifiIp != null) {
      final parts = widget.controller.localWifiIp!.split('.');
      if (parts.length == 4) {
        _manualIpCtrl.text = '${parts[0]}.${parts[1]}.${parts[2]}.';
      }
    }
  }

  @override
  void dispose() {
    _manualIpCtrl.dispose();
    super.dispose();
  }

  Future<String?> _showPinDialog(String tvName) async {
    final pinCtrl = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: RemoteTheme.bgCard,
        title: Text('One-Time Pair: $tvName'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the 6-character code displayed on your TV. After pairing once, your phone reconnects automatically without asking again.',
              style: TextStyle(fontSize: 13, color: RemoteTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pinCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: '6-character TV code',
                hintText: 'e.g. A1B2C3',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, pinCtrl.text), child: const Text('Pair')),
        ],
      ),
    );
  }

  Future<void> _connectHost(String ip, {String? name}) async {
    final ok = await widget.controller.connectOrPairWifi(
      host: ip,
      tvName: name,
      promptPin: _showPinDialog,
    );
    if (ok && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final discovered = ctrl.discoveredTvs;
        final saved = ctrl.savedTvs;

        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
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
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Connect Mi Pro TV (Wi-Fi)',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      onPressed: ctrl.isScanning ? null : ctrl.scanWifiTvs,
                      icon: ctrl.isScanning
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded),
                      tooltip: 'Rescan Wi-Fi',
                    ),
                  ],
                ),
                Text(
                  ctrl.status,
                  style: const TextStyle(fontSize: 12, color: RemoteTheme.textSecondary),
                ),
                const SizedBox(height: 14),

                // Saved TVs section (zero pairing code)
                if (saved.isNotEmpty) ...[
                  const Text(
                    'SAVED TVS (NO CODE NEEDED)',
                    style: TextStyle(fontSize: 11, letterSpacing: 1, color: RemoteTheme.textSecondary),
                  ),
                  const SizedBox(height: 6),
                  for (final tv in saved)
                    Card(
                      color: RemoteTheme.surfaceButton,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.tv_rounded, color: Colors.greenAccent),
                        title: Text(tv.name),
                        subtitle: Text('${tv.ip} • Paired'),
                        trailing: FilledButton(
                          onPressed: ctrl.isWifiBusy
                              ? null
                              : () => _connectHost(tv.ip, name: tv.name),
                          child: const Text('Connect'),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                ],

                // Discovered TVs on same Wi-Fi
                const Text(
                  'FOUND ON THIS WI-FI',
                  style: TextStyle(fontSize: 11, letterSpacing: 1, color: RemoteTheme.textSecondary),
                ),
                const SizedBox(height: 6),
                if (discovered.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: RemoteTheme.bgDark,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      ctrl.isScanning
                          ? 'Scanning local network (mDNS + LAN port 6466)...'
                          : 'No TVs found automatically. Make sure TV is awake on the same Wi-Fi or enter its IP below.',
                      style: const TextStyle(fontSize: 13, color: RemoteTheme.textSecondary),
                    ),
                  )
                else
                  for (final tv in discovered)
                    Card(
                      color: RemoteTheme.surfaceButton,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(
                          Icons.connected_tv_rounded,
                          color: ctrl.isIpAlreadyPaired(tv.ip) ? Colors.greenAccent : RemoteTheme.navActiveBlue,
                        ),
                        title: Text(tv.name),
                        subtitle: Text(
                          '${tv.ip} • ${tv.source}${ctrl.isIpAlreadyPaired(tv.ip) ? " • Already Paired" : ""}',
                        ),
                        trailing: FilledButton(
                          onPressed: ctrl.isWifiBusy
                              ? null
                              : () => _connectHost(tv.ip, name: tv.name),
                          child: Text(ctrl.isIpAlreadyPaired(tv.ip) ? 'Connect' : 'Pair'),
                        ),
                      ),
                    ),

                const SizedBox(height: 14),
                const Text(
                  'MANUAL IP FALLBACK',
                  style: TextStyle(fontSize: 11, letterSpacing: 1, color: RemoteTheme.textSecondary),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _manualIpCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          hintText: '192.168.1.xx',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: ctrl.isWifiBusy
                          ? null
                          : () => _connectHost(_manualIpCtrl.text.trim()),
                      child: const Text('Go'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
