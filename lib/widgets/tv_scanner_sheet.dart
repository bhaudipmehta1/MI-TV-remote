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
    final savedTvs = widget.controller.savedTvs;
    final savedIp = savedTvs.isEmpty ? null : savedTvs.first.ip;
    if (savedIp != null && RemoteController.isValidIpv4(savedIp)) {
      _manualIpCtrl.text = savedIp;
    }
  }

  String? _manualIpError;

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

  Future<void> _connectHost(String ip, {String? name, bool allowPairing = true}) async {
    if (!RemoteController.isValidIpv4(ip.trim())) {
      setState(() => _manualIpError = 'Enter a complete IPv4 address (for example, 192.168.1.25).');
      return;
    }
    setState(() => _manualIpError = null);
    final ok = await widget.controller.connectOrPairWifi(
      host: ip,
      tvName: name,
      promptPin: _showPinDialog,
      allowPairing: allowPairing,
    );
    if (ok && mounted) {
      Navigator.pop(context);
    }
  }

  String _shortFingerprint(String fingerprint) {
    return fingerprint.substring(0, fingerprint.length < 12 ? fingerprint.length : 12);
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
                if (ctrl.localWifiIp == null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: RemoteTheme.bgDark,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.45)),
                    ),
                    child: const Text(
                      'Connect phone to TV\'s Wi-Fi for Wi-Fi mode, or use BT HID offline.',
                      style: TextStyle(fontSize: 13, color: RemoteTheme.textSecondary),
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                // Saved TVs section (zero pairing code)
                const Text(
                  'SAVED TVS (NO CODE NEEDED)',
                  style: TextStyle(fontSize: 11, letterSpacing: 1, color: RemoteTheme.textSecondary),
                ),
                const SizedBox(height: 6),
                if (saved.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Paired TVs will appear here for code-free reconnects.',
                      style: TextStyle(fontSize: 13, color: RemoteTheme.textSecondary),
                    ),
                  )
                else ...[
                  for (final tv in saved)
                    Card(
                      color: RemoteTheme.surfaceButton,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.tv_rounded, color: Colors.greenAccent),
                        title: Text(tv.name),
                        subtitle: Text('${tv.ip} • ${tv.model ?? 'Paired'}'),
                        trailing: FilledButton(
                          onPressed: ctrl.isWifiBusy
                              ? null
                              : () => _connectHost(
                                  tv.ip,
                                  name: tv.name,
                                  allowPairing: false,
                                ),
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
                          ? 'Scanning local network with mDNS and certificate-only TV probes...'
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
                          color: ctrl.isFingerprintAlreadyPaired(tv.fingerprint) ||
                                  ctrl.isIpAlreadyPaired(tv.ip)
                              ? Colors.greenAccent
                              : RemoteTheme.navActiveBlue,
                        ),
                        title: Text(tv.name),
                        subtitle: Text(
                          '${tv.ip} • ${tv.model ?? tv.source}'
                          '${tv.fingerprint == null ? '' : ' • ${_shortFingerprint(tv.fingerprint!)}'}'
                          '${ctrl.isFingerprintAlreadyPaired(tv.fingerprint) || ctrl.isIpAlreadyPaired(tv.ip) ? ' • Already Paired' : ''}',
                        ),
                        trailing: FilledButton(
                          onPressed: ctrl.isWifiBusy ||
                                  (tv.fingerprint == null &&
                                      !ctrl.isIpAlreadyPaired(tv.ip))
                              ? null
                              : () => _connectHost(
                                  tv.ip,
                                  name: tv.name,
                                  allowPairing: !ctrl.isFingerprintAlreadyPaired(tv.fingerprint) &&
                                      !ctrl.isIpAlreadyPaired(tv.ip),
                                ),
                          child: Text(
                            tv.fingerprint == null &&
                                    !ctrl.isIpAlreadyPaired(tv.ip)
                                ? 'Inspecting…'
                                : ctrl.isFingerprintAlreadyPaired(tv.fingerprint) ||
                                        ctrl.isIpAlreadyPaired(tv.ip)
                                    ? 'Connect'
                                    : 'Pair',
                          ),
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
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (value) {
                          setState(() {
                            _manualIpError = value.isEmpty || RemoteController.isValidIpv4(value.trim())
                                ? null
                                : 'Enter a complete IPv4 address (four octets, 0-255).';
                          });
                        },
                        decoration: const InputDecoration(
                          hintText: '192.168.1.25',
                          border: OutlineInputBorder(),
                          isDense: true,
                          errorMaxLines: 2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: ctrl.isWifiBusy
                          ? null
                          : () {
                              if (_manualIpCtrl.text.trim().isEmpty) {
                                setState(() => _manualIpError = 'Enter the TV\'s IPv4 address.');
                              } else {
                                _connectHost(_manualIpCtrl.text.trim());
                              }
                            },
                      child: const Text('Go'),
                    ),
                  ],
                ),
                if (_manualIpError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _manualIpError!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
