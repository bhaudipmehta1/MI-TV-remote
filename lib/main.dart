import 'package:androidtv_direct/androidtv_direct.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const MiTvTestApp());

class MiTvTestApp extends StatelessWidget {
  const MiTvTestApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF211E2B),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFE91E63),
          secondary: Color(0xFF3B82F6),
          surface: Color(0xFF3E3B4A),
        ),
      ),
      home: const TestRemotePage(),
    );
  }
}

enum TransportMode { bluetooth, auto, wifi }

enum TestKey {
  power(26, 0x0030),
  home(3, 0x0223),
  back(4, 0x0224),
  up(19, 0x0042),
  down(20, 0x0043),
  left(21, 0x0044),
  right(22, 0x0045),
  ok(23, 0x0041),
  volUp(24, 0x00E9),
  volDown(25, 0x00EA),
  mute(164, 0x00E2);

  final int androidKeyCode;
  final int hidConsumerUsage;
  const TestKey(this.androidKeyCode, this.hidConsumerUsage);
}

class TestRemotePage extends StatefulWidget {
  const TestRemotePage({super.key});

  @override
  State<TestRemotePage> createState() => _TestRemotePageState();
}

class _TestRemotePageState extends State<TestRemotePage> {
  static const _btChannel = MethodChannel('mi_tv_remote/bt_hid');

  final _ipCtrl = TextEditingController(text: '192.168.1.');

  // Default to Bluetooth HID so it works without requiring same Wi-Fi
  TransportMode _mode = TransportMode.bluetooth;
  int _setupTab = 0; // 0 = Bluetooth setup, 1 = Wi-Fi setup

  // Wi-Fi state
  TvClientIdentity? _clientIdentity;
  TvRemote? _wifiRemote;
  String? _savedFingerprint;

  // Bluetooth state
  List<Map<String, String>> _pairedDevices = [];
  String? _selectedBtAddress;
  String _btState = 'DISCONNECTED';

  String _status = 'Ready. Bluetooth HID selected (no Wi-Fi required).';
  bool _busy = false;

  bool get _isWifiConnected => _wifiRemote?.isClosed == false;
  bool get _isBtConnected => _btState == 'CONNECTED';

  @override
  void initState() {
    super.initState();
    _btChannel.setMethodCallHandler((call) async {
      if (call.method == 'onBtState' && mounted) {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final state = args['state']?.toString() ?? 'UNKNOWN';
        final dev = args['device']?.toString();
        setState(() {
          _btState = state;
          _status = 'BT: $state${dev != null ? " ($dev)" : ""}';
        });
      }
    });
    _bootstrapSavedConnections();
  }

  Future<void> _bootstrapSavedConnections() async {
    final prefs = await SharedPreferences.getInstance();

    final savedIp = prefs.getString('tv_ip');
    final savedPem = prefs.getString('client_pem');
    _savedFingerprint = prefs.getString('tv_fingerprint');
    _selectedBtAddress = prefs.getString('bt_address');

    if (savedIp != null && savedIp.isNotEmpty) _ipCtrl.text = savedIp;
    if (savedPem != null) {
      _clientIdentity = TvClientIdentity.fromPem(savedPem);
    } else {
      _clientIdentity = await TvClientIdentity.generate(now: DateTime.now());
      await prefs.setString('client_pem', _clientIdentity!.toPem());
    }

    await _initBtHid(autoConnectSaved: true);

    if (savedIp != null && _savedFingerprint != null) {
      _connectWifi(silent: true);
    }
  }

  // ---------------- BLUETOOTH ACTIONS ----------------

  Future<void> _initBtHid({bool autoConnectSaved = false}) async {
    try {
      final ok = await _btChannel.invokeMethod<bool>('initHid') ?? false;
      final rawList = await _btChannel.invokeMethod<List>('getPairedDevices') ?? [];
      final devices = rawList.map((e) => Map<String, String>.from(e as Map)).toList();

      if (!mounted) return;
      setState(() {
        _pairedDevices = devices;
        final savedStillExists = devices.any((d) => d['address'] == _selectedBtAddress);
        if (!savedStillExists) {
          _selectedBtAddress = devices.isNotEmpty ? devices.first['address'] : null;
        }
        _status = ok
            ? 'BT HID ready. Select Mi TV to connect or tap Make Discoverable to pair.'
            : 'Turn on Bluetooth, then tap Init HID.';
      });

      if (autoConnectSaved && ok && _selectedBtAddress != null) {
        await Future.delayed(const Duration(milliseconds: 600));
        if (mounted && !_isBtConnected) {
          await _connectBt();
        }
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'BT permission needed.');
    }
  }

  Future<void> _makeDiscoverable() async {
    try {
      await _btChannel.invokeMethod('makeDiscoverable');
      setState(() {
        _status = 'Phone visible for 120s. On Mi TV: Settings > Remotes & Accessories > Add accessory.';
      });
    } on PlatformException catch (e) {
      setState(() => _status = e.message ?? 'Could not enable discoverability.');
    }
  }

  Future<void> _connectBt() async {
    if (_selectedBtAddress == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('bt_address', _selectedBtAddress!);
      final ok = await _btChannel.invokeMethod<bool>('connect', {'address': _selectedBtAddress});
      if (mounted) {
        setState(() => _status = ok == true
            ? 'BT connecting to $_selectedBtAddress...'
            : 'BT connect failed. Ensure Mi TV is paired & awake.');
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'Bluetooth permission needed.');
    }
  }

  Future<void> _disconnectBt() async {
    try {
      await _btChannel.invokeMethod('disconnect');
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'Bluetooth permission needed.');
    }
  }

  // ---------------- WI-FI ACTIONS ----------------

  Future<void> _pairWifi() async {
    final host = _ipCtrl.text.trim();
    if (host.isEmpty || _clientIdentity == null) return;
    setState(() {
      _busy = true;
      _status = 'Starting Wi-Fi pairing with $host...';
    });

    try {
      final pairing = await TvPairing.start(
        host,
        identity: _clientIdentity!,
        clientName: 'MiProRemoteTest',
      );
      if (!mounted) return;
      final pin = await _promptPinDialog(pairing.tv.model ?? host);
      if (pin == null || pin.trim().isEmpty) {
        await pairing.cancel();
        setState(() => _status = 'Wi-Fi pairing cancelled.');
        return;
      }

      final result = await pairing.finish(pin.trim());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tv_ip', host);
      await prefs.setString('tv_fingerprint', result.fingerprint);
      _savedFingerprint = result.fingerprint;

      setState(() => _status = 'Wi-Fi paired! Connecting...');
      await _connectWifi();
    } catch (e) {
      setState(() => _status = 'Wi-Fi pair error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connectWifi({bool silent = false}) async {
    final host = _ipCtrl.text.trim();
    if (_clientIdentity == null || _savedFingerprint == null) {
      if (!silent) setState(() => _status = 'Tap Pair (6-char PIN) once first.');
      return;
    }
    if (!silent) {
      setState(() {
        _busy = true;
        _status = 'Connecting over Wi-Fi to $host...';
      });
    }

    try {
      await _wifiRemote?.close();
      _wifiRemote = await TvRemote.connect(
        host,
        identity: _clientIdentity!,
        fingerprint: _savedFingerprint!,
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tv_ip', host);
      if (mounted) setState(() => _status = 'Wi-Fi connected ($host)');
    } catch (e) {
      if (!silent && mounted) setState(() => _status = 'Wi-Fi connect error: $e');
    } finally {
      if (!silent && mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnectWifi() async {
    await _wifiRemote?.close();
    setState(() {
      _wifiRemote = null;
      _status = 'Wi-Fi disconnected';
    });
  }

  // ---------------- UNIFIED KEY ROUTER ----------------

  Future<void> _sendKey(TestKey key) async {
    HapticFeedback.lightImpact();

    final useWifi = switch (_mode) {
      TransportMode.wifi => true,
      TransportMode.bluetooth => false,
      TransportMode.auto => _isWifiConnected,
    };

    if (useWifi) {
      if (!_isWifiConnected) {
        if (_mode == TransportMode.auto) {
          await _sendBluetoothKey(key, fallback: true);
          return;
        }
        setState(() => _status = 'Wi-Fi not connected. Switch to BT HID or connect Wi-Fi.');
        return;
      }
      try {
        _wifiRemote!.sendKeyCode(key.androidKeyCode);
        setState(() => _status = '[Wi-Fi] Sent ${key.name}');
      } catch (e) {
        if (_mode == TransportMode.auto) {
          await _sendBluetoothKey(key, fallback: true);
        } else {
          setState(() => _status = 'Wi-Fi send error: $e');
        }
      }
    } else {
      await _sendBluetoothKey(key);
    }
  }

  Future<void> _sendBluetoothKey(TestKey key, {bool fallback = false}) async {
    try {
      final ok = await _btChannel.invokeMethod<bool>(
        'sendKey',
        {'usage': key.hidConsumerUsage},
      );
      if (!mounted) return;
      setState(() => _status = ok == true
          ? '${fallback ? '[Auto → BT HID]' : '[BT HID]'} Sent ${key.name}'
          : 'BT HID not connected. Connect under Bluetooth Setup.');
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = e.message ?? 'Bluetooth permission needed.');
    }
  }

  Future<String?> _promptPinDialog(String tvName) async {
    final pinCtrl = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF2D293B),
        title: Text('Pair with $tvName'),
        content: TextField(
          controller: pinCtrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: '6-character code on TV',
            hintText: 'e.g. A1B2C3',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, pinCtrl.text), child: const Text('Pair')),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _wifiRemote?.close();
    _ipCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF211E2B),
        title: const Text('Mi Pro TV — Dual Test'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _badge('BT HID', _isBtConnected, Icons.bluetooth),
                  const SizedBox(width: 10),
                  _badge('Wi-Fi v2', _isWifiConnected, Icons.wifi),
                ],
              ),
              const SizedBox(height: 12),

              SegmentedButton<TransportMode>(
                segments: const [
                  ButtonSegment(value: TransportMode.bluetooth, label: Text('BT HID')),
                  ButtonSegment(value: TransportMode.auto, label: Text('Auto')),
                  ButtonSegment(value: TransportMode.wifi, label: Text('Wi-Fi')),
                ],
                selected: {_mode},
                onSelectionChanged: (s) {
                  final next = s.first;
                  setState(() {
                    _mode = next;
                    if (next == TransportMode.bluetooth) _setupTab = 0;
                    if (next == TransportMode.wifi) _setupTab = 1;
                  });
                },
              ),
              const SizedBox(height: 12),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2D293B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (_isBtConnected || _isWifiConnected) ? Colors.greenAccent : Colors.white24,
                  ),
                ),
                child: Text(_status, style: const TextStyle(fontSize: 13)),
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Bluetooth Setup')),
                      selected: _setupTab == 0,
                      onSelected: (_) => setState(() => _setupTab = 0),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Wi-Fi Setup')),
                      selected: _setupTab == 1,
                      onSelected: (_) => setState(() => _setupTab = 1),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (_setupTab == 0) _buildBtPanel() else _buildWifiPanel(),

              const SizedBox(height: 20),
              const Divider(color: Colors.white12),
              const SizedBox(height: 14),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _btn(Icons.power_settings_new, 'Power', TestKey.power, accent: true),
                  _btn(Icons.home, 'Home', TestKey.home),
                  _btn(Icons.arrow_back, 'Back', TestKey.back),
                ],
              ),
              const SizedBox(height: 18),
              _btn(Icons.keyboard_arrow_up, 'Up', TestKey.up),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _btn(Icons.keyboard_arrow_left, 'Left', TestKey.left),
                  const SizedBox(width: 14),
                  _btn(Icons.check_circle_outline, 'OK', TestKey.ok, accent: true),
                  const SizedBox(width: 14),
                  _btn(Icons.keyboard_arrow_right, 'Right', TestKey.right),
                ],
              ),
              const SizedBox(height: 10),
              _btn(Icons.keyboard_arrow_down, 'Down', TestKey.down),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _btn(Icons.volume_down, 'Vol -', TestKey.volDown),
                  _btn(Icons.volume_off, 'Mute', TestKey.mute),
                  _btn(Icons.volume_up, 'Vol +', TestKey.volUp),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(String label, bool connected, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: connected ? Colors.green.withValues(alpha: 0.2) : const Color(0xFF2D293B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: connected ? Colors.greenAccent : Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: connected ? Colors.greenAccent : Colors.white54),
          const SizedBox(width: 5),
          Text(
            '$label: ${connected ? "ON" : "OFF"}',
            style: TextStyle(fontSize: 12, color: connected ? Colors.greenAccent : Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _buildBtPanel() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _initBtHid(),
                child: const Text('1. Init HID'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _makeDiscoverable,
                child: const Text('2. Discoverable'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_pairedDevices.isNotEmpty)
          DropdownButtonFormField<String>(
            value: _selectedBtAddress,
            isExpanded: true,
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
            items: _pairedDevices
                .map((d) => DropdownMenuItem(
                      value: d['address'],
                      child: Text('${d['name']} (${d['address']})', overflow: TextOverflow.ellipsis),
                    ))
                .toList(),
            onChanged: (v) => setState(() => _selectedBtAddress = v),
          ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _selectedBtAddress == null ? null : (_isBtConnected ? _disconnectBt : _connectBt),
            child: Text(_isBtConnected ? 'Disconnect Bluetooth' : '3. Connect Selected TV'),
          ),
        ),
      ],
    );
  }

  Widget _buildWifiPanel() {
    return Column(
      children: [
        TextField(
          controller: _ipCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Mi TV IP (Settings -> Network -> IP)',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : _pairWifi,
                child: const Text('Pair (6-char PIN)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: _busy ? null : (_isWifiConnected ? _disconnectWifi : _connectWifi),
                child: Text(_isWifiConnected ? 'Disconnect Wi-Fi' : 'Connect Wi-Fi'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _btn(IconData icon, String label, TestKey key, {bool accent = false}) {
    return InkWell(
      onTap: () => _sendKey(key),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 78,
        height: 62,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: accent ? null : const Color(0xFF3E3B4A),
          gradient: accent
              ? const LinearGradient(colors: [Color(0xFFFF6A00), Color(0xFFE91E63), Color(0xFF7B2FF7)])
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 22),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70)),
          ],
        ),
      ),
    );
  }
}
