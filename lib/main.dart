import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:androidtv_direct/androidtv_direct.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const MiTvRemoteApp());

class MiTvRemoteApp extends StatelessWidget {
  const MiTvRemoteApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: const Color(0xFF211E2B),
          colorScheme: const ColorScheme.dark(primary: Color(0xFFE91E63)),
        ),
        home: const RemoteHome(),
      );
}

enum TransportMode { bluetooth, auto, wifi }

class AppShortcut {
  const AppShortcut(this.name, this.link);
  final String name;
  final String link;

  Map<String, String> toJson() => {'name': name, 'link': link};

  static AppShortcut? fromJson(Object? value) {
    if (value is! Map) return null;
    final name = value['name']?.toString();
    final link = value['link']?.toString();
    if (name == null || name.trim().isEmpty || link == null || link.trim().isEmpty) {
      return null;
    }
    return AppShortcut(name, link);
  }
}

class RemoteHome extends StatefulWidget {
  const RemoteHome({super.key});

  @override
  State<RemoteHome> createState() => _RemoteHomeState();
}

class _RemoteHomeState extends State<RemoteHome> {
  static const _bt = MethodChannel('mi_tv_remote/bt_hid');
  static const _micAudio = EventChannel('mi_tv_remote/mic_audio');
  static const _pink = Color(0xFFE91E63);

  final _ip = TextEditingController();
  final _query = TextEditingController();
  final _presets = const <AppShortcut>[
    AppShortcut('PatchWall', 'https://www.youtube.com'),
    AppShortcut('YouTube', 'https://www.youtube.com'),
    AppShortcut('Netflix', 'https://www.netflix.com'),
    AppShortcut('Prime Video', 'https://app.primevideo.com'),
    AppShortcut('JioHotstar', 'https://www.hotstar.com'),
    AppShortcut('SonyLIV', 'https://www.sonyliv.com'),
    AppShortcut('Zee5', 'https://www.zee5.com'),
    AppShortcut('Spotify', 'https://open.spotify.com'),
    AppShortcut('Kodi', 'https://kodi.tv'),
    AppShortcut('Play Store', 'market://details?id=com.android.vending'),
  ];
  List<AppShortcut> _shortcuts = [
    AppShortcut('YouTube', 'https://www.youtube.com'),
    AppShortcut('Netflix', 'https://www.netflix.com'),
    AppShortcut('Prime', 'https://app.primevideo.com'),
    AppShortcut('Hotstar', 'https://www.hotstar.com'),
  ];
  List<String> _recentQueries = [];
  List<Map<String, String>> _pairedDevices = [];
  TvClientIdentity? _identity;
  TvRemote? _remote;
  StreamSubscription<TvState>? _stateSubscription;
  StreamSubscription<dynamic>? _micSubscription;
  TvVoiceSession? _voiceSession;
  String? _fingerprint;
  String? _selectedAddress;
  String _tvName = 'Mi Pro TV';
  String _btState = 'DISCONNECTED';
  String? _error;
  int _tab = 0;
  int _controlMode = 0;
  int _volume = 50;
  int _sentVolume = 50;
  int _maximumVolume = 100;
  bool _muted = false;
  bool _busy = false;
  bool _listening = false;
  bool _editShortcuts = false;
  StateSetter? _refreshConnectionSheet;
  TransportMode _transport = TransportMode.auto;

  bool get _wifiConnected => _remote?.isClosed == false;
  bool get _btConnected => _btState == 'CONNECTED';
  bool get _connected => _wifiConnected || _btConnected;
  bool get _useWifi => switch (_transport) {
        TransportMode.wifi => true,
        TransportMode.bluetooth => false,
        TransportMode.auto => _wifiConnected,
      };

  @override
  void initState() {
    super.initState();
    _bt.setMethodCallHandler(_onNativeCall);
    _loadSavedState();
  }

  Future<void> _onNativeCall(MethodCall call) async {
    if (!mounted) return;
    if (call.method == 'onBtState') {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final state = args['state']?.toString() ?? 'UNKNOWN';
      final device = args['device']?.toString();
      setState(() {
        _btState = state;
        if (state == 'BLUETOOTH_OFF') _error = 'Bluetooth is off. Enable it to connect by Bluetooth.';
        if (state == 'BLUETOOTH_ON' && _error?.contains('Bluetooth is off') == true) {
          _error = null;
        }
        if (state.startsWith('DEVICE_FOUND:')) {
          final address = state.substring('DEVICE_FOUND:'.length);
          if (address.isNotEmpty && !_pairedDevices.any((item) => item['address'] == address)) {
            _pairedDevices.add({'address': address, 'name': device ?? 'Bluetooth device'});
          }
        }
        if (state == 'CONNECTED' && device != null) _tvName = device;
        if (state == 'PAIRING_FAILED') {
          _error = 'Bluetooth pairing failed. Ensure the TV is awake and try again.';
        }
        if (state == 'HID_UNAVAILABLE') {
          _error = 'Bluetooth HID could not be registered on this phone.';
        }
      });
      _refreshConnectionSheet?.call(() {});
    } else if (call.method == 'onBtError') {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      setState(() => _error = args['message']?.toString() ?? 'Bluetooth operation failed.');
    }
  }

  Future<void> _loadSavedState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedIp = prefs.getString('tv_ip');
    _ip.text = savedIp ?? '';
    _fingerprint = prefs.getString('tv_fingerprint');
    if (savedIp == null || _fingerprint == null) {
      final savedTvs = prefs.getString('saved_tvs_json');
      if (savedTvs != null) {
        try {
          final decoded = jsonDecode(savedTvs);
          if (decoded is List) {
            final matches = decoded
                .whereType<Map>()
                .where((tv) =>
                    (savedIp == null || tv['ip'] == savedIp) &&
                    tv['fingerprint'] is String)
                .toList();
            if (matches.isNotEmpty) {
              final selected = matches.last;
              _ip.text = savedIp ?? selected['ip']?.toString() ?? '';
              _fingerprint ??= selected['fingerprint']?.toString();
              _tvName = selected['name']?.toString() ?? _tvName;
            }
          }
        } on FormatException {
          _error = 'Saved TV credentials could not be read.';
        }
      }
    }
    _selectedAddress = prefs.getString('bt_address');
    final savedPem = prefs.getString('client_pem');
    _identity = savedPem == null
        ? await TvClientIdentity.generate(now: DateTime.now())
        : TvClientIdentity.fromPem(savedPem);
    if (savedPem == null) await prefs.setString('client_pem', _identity!.toPem());
    final shortcuts = prefs.getString('app_shortcuts_json');
    if (shortcuts != null) {
      try {
        final decoded = jsonDecode(shortcuts);
        if (decoded is List) {
          _shortcuts = decoded.map(AppShortcut.fromJson).whereType<AppShortcut>().toList();
        } else {
          _error = 'Saved app shortcuts could not be read.';
        }
      } on FormatException {
        setState(() => _error = 'Saved app shortcuts could not be read.');
      }
    }
    _recentQueries = prefs.getStringList('recent_queries') ?? [];
    if (mounted) setState(() {});
    await _refreshBluetooth();
    if (_fingerprint != null && _ip.text.trim().isNotEmpty) {
      await _connectWifi(silent: true);
    }
  }

  Future<void> _refreshBluetooth() async {
    try {
      await _bt.invokeMethod<bool>('initHid');
      final list = await _bt.invokeMethod<List<dynamic>>('getPairedDevices') ?? [];
      if (!mounted) return;
      setState(() {
        _pairedDevices = list.map((item) => Map<String, String>.from(item as Map)).toList();
        if (_selectedAddress == null ||
            !_pairedDevices.any((item) => item['address'] == _selectedAddress)) {
          _selectedAddress = _pairedDevices.isEmpty ? null : _pairedDevices.first['address'];
        }
      });
      if (_selectedAddress != null) {
        await _bt.invokeMethod<bool>('pairDevice', {'address': _selectedAddress});
      }
    } on PlatformException catch (e) {
      _showError(e);
    }
  }

  void _showError(PlatformException error) {
    if (!mounted) return;
    setState(() {
      _error = switch (error.code) {
        'BLUETOOTH_DISABLED' => 'Bluetooth is off. Enable it and try again.',
        'PERMISSION_DENIED' || 'MIC_PERMISSION_DENIED' =>
          error.message ?? 'Permission denied. Enable the requested permission in Settings.',
        'HID_UNAVAILABLE' => 'Bluetooth HID is not supported or registered on this phone.',
        'PAIRING_FAILED' || 'HID_CONNECT_FAILED' =>
          error.message ?? 'The TV may be asleep or unreachable.',
        'SPEECH_UNAVAILABLE' => 'No speech recognition service is installed.',
        _ => error.message ?? 'Operation failed (${error.code}).',
      };
    });
  }

  Future<void> _scanBluetooth() async {
    try {
      await _bt.invokeMethod<bool>('startScan');
    } on PlatformException catch (e) {
      _showError(e);
    }
  }

  Future<void> _pairBluetooth(String address) async {
    try {
      await _bt.invokeMethod<bool>('pairDevice', {'address': address});
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('bt_address', address);
      if (mounted) setState(() => _selectedAddress = address);
    } on PlatformException catch (e) {
      _showError(e);
    }
  }

  Future<void> _connectWifi({bool silent = false, bool allowDiscovery = true}) async {
    final host = _ip.text.trim();
    final identity = _identity;
    if (host.isEmpty || identity == null || _fingerprint == null) {
      if (!silent) {
        setState(() => _error = 'Enter the TV IP and pair once with its 6-character code.');
      }
      return;
    }
    if (!silent) setState(() => _busy = true);
    try {
      await _remote?.close();
      _remote = await TvRemote.connect(
        host,
        identity: identity,
        fingerprint: _fingerprint!,
        features: {
          ...TvFeature.defaults,
          TvFeature.ime,
          TvFeature.voice,
          TvFeature.volume,
          TvFeature.appLink,
        },
      );
      _tvName = _remote!.device.model ?? 'Mi Pro TV';
      final initialVolume = _remote!.state.volume;
      if (initialVolume != null) {
        _volume = initialVolume.level;
        _sentVolume = initialVolume.level;
        _maximumVolume = initialVolume.maximum;
        _muted = initialVolume.muted;
      }
      _stateSubscription?.cancel();
      _stateSubscription = _remote!.changes.listen((state) {
        if (!mounted) return;
        final volume = state.volume;
        setState(() {
          if (volume != null) {
            _volume = volume.level;
            _sentVolume = volume.level;
            _maximumVolume = volume.maximum;
            _muted = volume.muted;
          }
        });
      }, onError: (Object error) {
        if (mounted) setState(() => _error = 'TV connection lost: $error');
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tv_ip', host);
      await _rememberTv(prefs, host, _fingerprint!);
      if (mounted) setState(() {});
    } catch (error) {
      if (silent && allowDiscovery && _fingerprint != null) {
        try {
          final recoveredHost = await _discoverSavedTv(host);
          if (recoveredHost != null && recoveredHost != host) {
            _ip.text = recoveredHost;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('tv_ip', recoveredHost);
            await _connectWifi(silent: true, allowDiscovery: false);
            return;
          }
        } catch (discoveryError) {
          if (mounted) {
            setState(() => _error = 'TV discovery failed while recovering its saved connection: $discoveryError');
          }
        }
      }
      if (mounted) {
        setState(() => _error = 'TV unreachable or asleep: $error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _discoverSavedTv(String previousHost) async {
    final identity = _identity;
    final fingerprint = _fingerprint;
    if (identity == null || fingerprint == null) return null;
    final result = Completer<String?>();
    StreamSubscription<TvServiceEvent>? subscription;
    final probing = <String>{};
    try {
      await _bt.invokeMethod('wifiMulticastLock', {'acquire': true});
      final browser = TvMdnsBrowser(maxQueryInterval: const Duration(seconds: 2));
      subscription = browser.browse([TvServiceType.v2]).listen((event) async {
        final address = event.service.address?.address;
        if (address == null || address == previousHost || !probing.add(address) || result.isCompleted) {
          return;
        }
        try {
          final tv = await TvProbe.identify(
            address,
            identity: identity,
            timeout: const Duration(seconds: 2),
          );
          if (!result.isCompleted && tv.fingerprint == fingerprint) result.complete(address);
        } catch (_) {
          // Ignore unrelated TVs and expired service records while searching.
        }
      }, onError: (Object error) {
        if (!result.isCompleted) result.complete(null);
      });
      return await result.future.timeout(const Duration(seconds: 6), onTimeout: () => null);
    } finally {
      await subscription?.cancel();
      try {
        await _bt.invokeMethod('wifiMulticastLock', {'acquire': false});
      } on PlatformException catch (error) {
        _showError(error);
      }
    }
  }

  Future<void> _pairWifi() async {
    final identity = _identity;
    final host = _ip.text.trim();
    if (identity == null || host.isEmpty) return;
    setState(() => _busy = true);
    try {
      final pairing = await TvPairing.start(host, identity: identity, clientName: 'MiProRemote');
      if (!mounted) return;
      final pinController = TextEditingController();
      final pin = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Pair with ${pairing.tv.model ?? host}'),
          content: TextField(
            controller: pinController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: '6-character code shown on TV'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, pinController.text),
              child: const Text('Pair'),
            ),
          ],
        ),
      );
      pinController.dispose();
      if (pin == null || pin.trim().isEmpty) {
        await pairing.cancel();
        return;
      }
      final result = await pairing.finish(pin.trim());
      _fingerprint = result.fingerprint;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tv_ip', host);
      await prefs.setString('tv_fingerprint', _fingerprint!);
      await _rememberTv(prefs, host, _fingerprint!);
      await _connectWifi();
    } catch (error) {
      if (mounted) setState(() => _error = 'Wi-Fi pairing failed: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendKey(int androidKey, int? hidUsage) async {
    if (_useWifi && _wifiConnected) {
      try {
        _remote!.sendKeyCode(androidKey);
      } catch (error) {
        if (mounted) setState(() => _error = 'TV did not receive the key: $error');
      }
      return;
    }
    if (_transport == TransportMode.wifi) {
      setState(() => _error = 'Wi-Fi is not connected. Connect to the TV first.');
      return;
    }
    try {
      final sent = hidUsage == null
          ? await _bt.invokeMethod<bool>('sendKeyboardKey', {'usage': _keyboardUsage(androidKey)})
          : await _bt.invokeMethod<bool>('sendKey', {'usage': hidUsage});
      if (sent != true && mounted) {
        setState(() => _error = 'Bluetooth HID is not connected. Pair the TV and keep it awake.');
      }
    } on PlatformException catch (e) {
      _showError(e);
    }
  }

  Future<void> _setVolume(double value) async {
    final target = value.round().clamp(0, _maximumVolume).toInt();
    setState(() => _volume = target);
    if (_useWifi && _wifiConnected) {
      try {
        await _remote!.setVolume(target);
      } catch (error) {
        if (mounted) setState(() => _error = 'Could not change TV volume: $error');
      }
      return;
    }
    final diff = target - _sentVolume;
    _sentVolume = target;
    final usage = diff > 0 ? 0x00E9 : 0x00EA;
    final count = diff.abs();
    for (var i = 0; i < count; i++) {
      await _sendKey(diff > 0 ? 24 : 25, usage);
    }
  }

  int _keyboardUsage(int androidKey) => switch (androidKey) {
        66 => 40,
        67 => 42,
        7 => 39,
        >= 8 && <= 16 => androidKey + 22,
        _ => 0,
      };

  Future<void> _rememberTv(SharedPreferences prefs, String ip, String fingerprint) async {
    final raw = prefs.getString('saved_tvs_json');
    var saved = <Map<String, String>>[];
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          saved = decoded
              .whereType<Map>()
              .map((item) => Map<String, String>.from(item))
              .toList();
        }
      } on FormatException {
        saved = [];
      }
    }
    saved.removeWhere((item) => item['ip'] == ip);
    saved.add({'ip': ip, 'fingerprint': fingerprint, 'name': _tvName});
    await prefs.setString('saved_tvs_json', jsonEncode(saved));
  }

  Future<void> _toggleMute() async {
    if (_useWifi && _wifiConnected) {
      await _sendKey(164, 0x00E2);
      setState(() => _muted = !_muted);
    } else {
      await _sendKey(164, 0x00E2);
    }
  }

  Future<void> _speakToTv() async {
    if (_voiceSession != null) {
      await _stopVoiceSession();
      return;
    }
    if (_useWifi && _wifiConnected && _remote!.features.contains(TvFeature.voice)) {
      try {
        final session = await _remote!.startVoice();
        _voiceSession = session;
        _micSubscription = _micAudio.receiveBroadcastStream().listen((event) {
          if (event is Uint8List && session.isOpen) {
            session.add(_downsampleTo8Khz(event)).catchError((Object error) {
              if (mounted) setState(() => _error = 'TV voice stream ended: $error');
            });
          }
        }, onError: (Object error) {
          if (mounted) {
            setState(() => _error = 'Microphone stream failed: $error');
            _stopVoiceSession(cancel: true);
          }
        });
        await _bt.invokeMethod<bool>('startMic');
        if (mounted) setState(() => _listening = true);
        unawaited(session.done.then((_) {
          if (mounted && identical(_voiceSession, session)) {
            _stopVoiceSession(cancel: true);
          }
        }, onError: (Object error) {
          if (mounted) setState(() => _error = 'TV voice session ended: $error');
        }));
        return;
      } on PlatformException catch (e) {
        await _stopVoiceSession(cancel: true);
        if (e.code == 'MIC_PERMISSION_DENIED') {
          _showError(e);
          return;
        }
      } catch (_) {
        await _stopVoiceSession(cancel: true);
      }
    }
    await _sendKey(84, 0x0221);
    await _recognizeQuery(sendToTv: true);
  }

  Uint8List _downsampleTo8Khz(Uint8List source) {
    final sampleCount = source.length ~/ 2;
    final outputSamples = sampleCount ~/ 2;
    final output = Uint8List(outputSamples * 2);
    for (var i = 0; i < outputSamples; i++) {
      final first = (source[i * 4] & 0xff) | (source[i * 4 + 1] << 8);
      final second = (source[i * 4 + 2] & 0xff) | (source[i * 4 + 3] << 8);
      final firstSigned = first >= 0x8000 ? first - 0x10000 : first;
      final secondSigned = second >= 0x8000 ? second - 0x10000 : second;
      final sample = ((firstSigned + secondSigned) ~/ 2) & 0xffff;
      output[i * 2] = sample & 0xff;
      output[i * 2 + 1] = sample >> 8;
    }
    return output;
  }

  Future<void> _stopVoiceSession({bool cancel = false}) async {
    try {
      await _bt.invokeMethod('stopMic');
    } on PlatformException {
      // The microphone may already have stopped with the voice session.
    }
    await _micSubscription?.cancel();
    _micSubscription = null;
    final session = _voiceSession;
    _voiceSession = null;
    if (session != null) {
      if (cancel) {
        session.cancel();
      } else {
        try {
          await session.close();
        } catch (error) {
          if (mounted) setState(() => _error = 'Could not finish TV voice search: $error');
        }
      }
    }
    if (mounted) setState(() => _listening = false);
  }

  Future<void> _recognizeQuery({bool sendToTv = false}) async {
    setState(() => _listening = true);
    try {
      final recognized = await _bt.invokeMethod<String>('recognizeSpeech');
      if (recognized == null || recognized.trim().isEmpty) return;
      _query.text = recognized;
      if (sendToTv) await _sendQuery(recognized, search: true);
    } on PlatformException catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  Future<void> _sendQuery(String text, {bool search = false}) async {
    final query = text.trim();
    if (query.isEmpty) return;
    if (_useWifi && _wifiConnected) {
      try {
        final field = _remote!.textField;
        var activeField = field;
        for (var attempt = 0; attempt < 10 && (activeField == null || !activeField.isFocused); attempt++) {
          await Future.delayed(const Duration(milliseconds: 200));
          activeField = _remote!.textField;
        }
        if (activeField != null && activeField.isFocused) {
          await activeField.setText(query);
          if (search) _remote!.sendKeyCode(66);
        } else {
          _remote!.press(TvKey.search);
          setState(() => _error = 'The TV search field is unavailable. Open a search box and try again.');
        }
      } catch (error) {
        setState(() => _error = 'Could not send text to the TV: $error');
      }
    } else {
      try {
        await _bt.invokeMethod<bool>('sendText', {'text': query});
        if (search) await _sendKey(66, null);
      } on PlatformException catch (e) {
        _showError(e);
      }
    }
    _recentQueries.remove(query);
    _recentQueries.insert(0, query);
    if (_recentQueries.length > 8) _recentQueries = _recentQueries.take(8).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('recent_queries', _recentQueries);
    if (mounted) setState(() {});
  }

  Future<void> _saveShortcuts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_shortcuts_json', jsonEncode(_shortcuts.map((item) => item.toJson()).toList()));
  }

  Future<void> _addShortcut() async {
    final choice = await showModalBottomSheet<AppShortcut>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Add an app shortcut')),
            ..._presets.map((app) => ListTile(
                  title: Text(app.name),
                  onTap: () => Navigator.pop(sheetContext, app),
                )),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Custom name and URL / deep link'),
              onTap: () async {
                final custom = await _customShortcut();
                if (sheetContext.mounted && custom != null) Navigator.pop(sheetContext, custom);
              },
            ),
          ],
        ),
      ),
    );
    if (choice != null) {
      setState(() => _shortcuts.add(choice));
      await _saveShortcuts();
    }
  }

  Future<AppShortcut?> _customShortcut() async {
    final name = TextEditingController();
    final link = TextEditingController();
    final result = await showDialog<AppShortcut>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Custom shortcut'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: link, decoration: const InputDecoration(labelText: 'URL or deep link')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isNotEmpty && link.text.trim().isNotEmpty) {
                Navigator.pop(dialogContext, AppShortcut(name.text.trim(), link.text.trim()));
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    name.dispose();
    link.dispose();
    return result;
  }

  Future<void> _openShortcut(AppShortcut app) async {
    if (_useWifi && _wifiConnected) {
      _remote!.openLink(app.link);
    } else {
      setState(() => _error = 'Connect over Wi-Fi to open app links on the TV.');
    }
  }

  Future<void> _openConnectionSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refreshSheet) {
          _refreshConnectionSheet = refreshSheet;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                MediaQuery.viewInsetsOf(context).bottom + 18,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Connect to Mi Pro TV',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 14),
                    SegmentedButton<TransportMode>(
                      segments: const [
                        ButtonSegment(value: TransportMode.auto, label: Text('Auto')),
                        ButtonSegment(value: TransportMode.wifi, label: Text('Wi-Fi')),
                        ButtonSegment(value: TransportMode.bluetooth, label: Text('Bluetooth')),
                      ],
                      selected: {_transport},
                      onSelectionChanged: (value) => setState(() => _transport = value.first),
                    ),
                    const SizedBox(height: 12),
                    if (_transport != TransportMode.bluetooth) ...[
                      TextField(
                        controller: _ip,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'TV IP address',
                          hintText: '192.168.1.25',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _busy ? null : _pairWifi,
                            child: const Text('Pair once (6-char code)'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: _busy ? null : () => _connectWifi(),
                            child: const Text('Connect Wi-Fi'),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                    ],
                    if (_transport != TransportMode.wifi) ...[
                      Row(children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _scanBluetooth().then((_) => refreshSheet(() {})),
                            icon: const Icon(Icons.bluetooth_searching),
                            label: const Text('Scan'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              try {
                                await _bt.invokeMethod('makeDiscoverable');
                              } on PlatformException catch (e) {
                                _showError(e);
                              }
                            },
                            child: const Text('Make Phone Discoverable (120s)'),
                          ),
                        ),
                      ]),
                      ..._pairedDevices.map((device) => ListTile(
                            title: Text(device['name'] ?? 'Bluetooth device'),
                            subtitle: Text(device['address'] ?? ''),
                            trailing: IconButton(
                              icon: const Icon(Icons.link),
                              onPressed: () => _pairBluetooth(device['address'] ?? ''),
                            ),
                          )),
                      OutlinedButton(
                        onPressed: () async {
                          try {
                            await _bt.invokeMethod('openBluetoothSettings');
                          } on PlatformException catch (e) {
                            _showError(e);
                          }
                        },
                        child: const Text('Open Bluetooth Settings (TV: Add accessory)'),
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    _refreshConnectionSheet = null;
  }

  @override
  void dispose() {
    _micSubscription?.cancel();
    _voiceSession?.cancel();
    _bt.invokeMethod('stopMic');
    _stateSubscription?.cancel();
    _remote?.close();
    _ip.dispose();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Mi Pro TV Remote'),
          actions: [
            IconButton(
              tooltip: 'Connection settings',
              onPressed: _openConnectionSheet,
              icon: const Icon(Icons.settings_bluetooth),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_error != null)
                MaterialBanner(
                  content: Text(_error!),
                  leading: const Icon(Icons.error_outline, color: Colors.orangeAccent),
                  actions: [
                    TextButton(onPressed: () => setState(() => _error = null), child: const Text('DISMISS')),
                  ],
                ),
              Expanded(child: _tab == 0 ? _remoteScreen() : _controlScreen()),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (value) => setState(() => _tab = value),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.remote), label: 'Remote'),
            NavigationDestination(icon: Icon(Icons.keyboard), label: 'Control'),
          ],
        ),
      );

  Widget _remoteScreen() => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _header(),
                _shortcutRow(),
                _topControls(),
                _dpad(),
                _volumeSlider(),
                _bottomActions(),
              ],
            ),
          ),
        ),
      );

  Widget _header() => Row(
        children: [
          Icon(_useWifi ? Icons.wifi : Icons.bluetooth, size: 19, color: _connected ? Colors.lightGreenAccent : Colors.white54),
          const SizedBox(width: 7),
          Expanded(
            child: Text(_tvName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          if (_connected)
            TextButton(
              onPressed: _openConnectionSheet,
              child: const Text('Connected', style: TextStyle(color: Colors.lightGreenAccent)),
            )
          else
            FilledButton.tonal(
              onPressed: () async {
                if (_fingerprint != null) await _connectWifi(silent: true);
                if (!_connected && mounted) await _openConnectionSheet();
              },
              child: const Text('Connect'),
            ),
        ],
      );

  Widget _shortcutRow() => SizedBox(
        height: 54,
        child: Row(children: [
          const Text('Apps', style: TextStyle(fontSize: 12, color: Colors.white60)),
          const SizedBox(width: 6),
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                ..._shortcuts.asMap().entries.map((entry) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onLongPress: () async {
                          final remove = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: Text('Remove ${entry.value.name}?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
                                TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
                              ],
                            ),
                          );
                          if (remove == true) {
                            setState(() => _shortcuts.removeAt(entry.key));
                            await _saveShortcuts();
                          }
                        },
                        child: ActionChip(
                          label: Text(_editShortcuts ? '${entry.value.name} ×' : entry.value.name),
                          onPressed: () async {
                            if (_editShortcuts) {
                              setState(() => _shortcuts.removeAt(entry.key));
                              await _saveShortcuts();
                            } else {
                              await _openShortcut(entry.value);
                            }
                          },
                        ),
                      ),
                    )),
                IconButton(onPressed: _addShortcut, icon: const Icon(Icons.add_circle_outline), tooltip: 'Add app'),
                IconButton(
                  onPressed: () => setState(() => _editShortcuts = !_editShortcuts),
                  icon: Icon(_editShortcuts ? Icons.done : Icons.edit_outlined),
                  tooltip: 'Edit shortcuts',
                ),
              ],
            ),
          ),
        ]),
      );

  Widget _topControls() => Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _roundButton(Icons.power_settings_new, 'Power', 26, 0x0030, accent: true),
          _roundButton(Icons.home, 'Home', 3, 0x0223),
          _roundButton(Icons.arrow_back, 'Back', 4, 0x0224),
        ],
      );

  Widget _dpad() => Column(children: [
        _roundButton(Icons.keyboard_arrow_up, 'Up', 19, 0x0042),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _roundButton(Icons.keyboard_arrow_left, 'Left', 21, 0x0044),
            const SizedBox(width: 22),
            _roundButton(Icons.circle_outlined, 'OK', 23, 0x0041, accent: true),
            const SizedBox(width: 22),
            _roundButton(Icons.keyboard_arrow_right, 'Right', 22, 0x0045),
          ],
        ),
        _roundButton(Icons.keyboard_arrow_down, 'Down', 20, 0x0043),
      ]);

  Widget _volumeSlider() => Row(
        children: [
          IconButton(onPressed: _toggleMute, icon: Icon(_muted ? Icons.volume_off : Icons.volume_up)),
          Expanded(
            child: ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (bounds) => const LinearGradient(
                colors: [Color(0xFFFF6A00), Color(0xFFE91E63), Color(0xFF7B2FF7)],
              ).createShader(bounds),
              child: Slider(
                value: _volume.clamp(0, _maximumVolume).toDouble(),
                max: _maximumVolume > 0 ? _maximumVolume.toDouble() : 100,
                onChanged: (value) => setState(() => _volume = value.round()),
                onChangeEnd: _setVolume,
              ),
            ),
          ),
          SizedBox(
            width: 42,
            child: Text(
              '${(_volume / (_maximumVolume > 0 ? _maximumVolume : 100) * 100).round()}%',
              textAlign: TextAlign.end,
            ),
          ),
        ],
      );

  Widget _bottomActions() => Column(children: [
        FilledButton.icon(
          onPressed: _speakToTv,
          icon: Icon(_listening ? Icons.hearing : Icons.mic),
          label: Text(_listening ? 'Stop Listening' : 'Voice Search'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
        ),
        const SizedBox(height: 7),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _smallKey('MENU', 82, 0x0040),
            _smallKey('INPUT', 178, 0x016B),
            _smallKey('CH −', 166, 0x009D),
            _smallKey('CH +', canalesUp, 0x009C),
          ],
        ),
      ]);

  Widget _smallKey(String label, int androidKey, int usage) => TextButton(
        onPressed: () => _sendKey(androidKey, usage),
        child: Text(label, style: const TextStyle(fontSize: 11)),
      );

  Widget _roundButton(IconData icon, String label, int key, int usage, {bool accent = false}) =>
      InkWell(
        onTap: () => _sendKey(key, usage),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 68,
          height: 58,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: accent ? _pink.withValues(alpha: .75) : const Color(0xFF3E3B4A),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22),
              Text(label, style: const TextStyle(fontSize: 10, color: Colors.white70)),
            ],
          ),
        ),
      );

  Widget _controlScreen() => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Number Pad')),
                ButtonSegment(value: 1, label: Text('Query Keyboard')),
              ],
              selected: {_controlMode},
              onSelectionChanged: (value) => setState(() => _controlMode = value.first),
            ),
            const SizedBox(height: 16),
            Expanded(child: _controlMode == 0 ? _numberPad() : _queryKeyboard()),
          ],
        ),
      );

  Widget _numberPad() => Column(children: [
        Expanded(
          child: GridView.count(
            crossAxisCount: 3,
            childAspectRatio: 1.7,
            children: List.generate(9, (index) => _numberKey(index + 1)),
          ),
        ),
        Row(children: [
          Expanded(child: _numberKey(0)),
          Expanded(child: _functionKey('TTX', 233, 0x0183)),
          Expanded(child: _functionKey('PRE-CH', _lastChannel)),
        ]),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _functionKey('Rewind', _mediaRewind, 0x00B4),
            _functionKey('Stop', _mediaStop, 0x00B7),
            _functionKey('Play/Pause', _mediaPlayPause, 0x00CD),
            _functionKey('Fast Forward', _mediaFastForward, 0x00B3),
          ],
        ),
      ]);

  Widget _numberKey(int number) => Padding(
        padding: const EdgeInsets.all(4),
        child: FilledButton.tonal(
          onPressed: () => _sendKey(number == 0 ? 7 : number + 7, null),
          child: Text(
            switch (number) {
              1 => '1',
              2 => '2 ABC',
              3 => '3 DEF',
              4 => '4 GHI',
              5 => '5 JKL',
              6 => '6 MNO',
              7 => '7 PQRS',
              8 => '8 TUV',
              9 => '9 WXYZ',
              _ => '0',
            },
            style: const TextStyle(fontSize: 18),
          ),
        ),
      );

  Widget _functionKey(String label, int key, [int? usage]) => TextButton(
        onPressed: () => _sendKey(key, usage),
        child: Text(label, textAlign: TextAlign.center),
      );

  Widget _queryKeyboard() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _query,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Search or type a query',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                onPressed: _listening ? null : () => _recognizeQuery(),
                icon: Icon(_listening ? Icons.hearing : Icons.mic),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            children: [
              FilledButton(onPressed: () => _sendQuery(_query.text), child: const Text('Send to TV')),
              FilledButton.tonal(onPressed: () => _sendQuery(_query.text, search: true), child: const Text('Search')),
              OutlinedButton(
                onPressed: () => _sendKey(67, null),
                child: const Text('Backspace'),
              ),
              OutlinedButton(onPressed: _query.clear, child: const Text('Clear')),
              OutlinedButton(onPressed: () => _sendKey(66, null), child: const Text('Enter')),
            ],
          ),
          const SizedBox(height: 12),
          const Align(alignment: Alignment.centerLeft, child: Text('Recent searches')),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              children: _recentQueries
                  .map((query) => ActionChip(
                        label: Text(query),
                        onPressed: () {
                          _query.text = query;
                          _sendQuery(query, search: true);
                        },
                      ))
                  .toList(),
            ),
          ),
        ],
      );
}

const int canalesUp = 167;
const int _lastChannel = 229;
const int _mediaRewind = 89;
const int _mediaStop = 86;
const int _mediaPlayPause = 85;
const int _mediaFastForward = 90;
