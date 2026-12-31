import 'dart:async';
import 'dart:convert';

import 'package:androidtv_direct/androidtv_direct.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/remote_models.dart';
import 'local_media_server.dart';

class RemoteController extends ChangeNotifier {
  static const _btChannel = MethodChannel('mi_tv_remote/bt_hid');
  static const _sysChannel = MethodChannel('mi_tv_remote/system');

  // SharedPreferences keys (keeps backward compatibility with mi_tv_test v1!)
  static const _kClientPem = 'client_pem';
  static const _kSavedTvs = 'saved_tvs_json';
  static const _kLegacyIp = 'tv_ip';
  static const _kLegacyFingerprint = 'tv_fingerprint';
  static const _kBtAddress = 'bt_address';
  static const _kTransportMode = 'transport_mode';
  static const _kHaptics = 'haptics_enabled';
  static const _kHardwareVol = 'hardware_vol_enabled';
  static const _kAppShortcutsMode = 'app_shortcuts_mode';

  final LocalMediaServer mediaServer = LocalMediaServer();

  // Settings
  TransportMode _mode = TransportMode.auto;
  bool _hapticsEnabled = true;
  bool _hardwareVolEnabled = false;
  bool _appShortcutsMode = true; // true = App Shortcuts, false = A/B/C/D Color Keys

  // Wi-Fi state
  TvClientIdentity? _clientIdentity;
  TvRemote? _wifiRemote;
  StreamSubscription<TvState>? _wifiStateSubscription;
  List<SavedTv> _savedTvs = [];
  SavedTv? _activeWifiTv;
  String? _wifiLiveSummary;
  bool _wifiBusy = false;

  // Discovery state
  bool _scanning = false;
  final Map<String, DiscoveredTv> _discoveredMap = {};

  // Bluetooth state
  List<Map<String, String>> _pairedBtDevices = [];
  String? _selectedBtAddress;
  String _btState = 'DISCONNECTED';
  String? _connectedBtName;

  // Status
  String _status = 'Initializing...';
  String? _localWifiIp;
  String? _lastMediaUrl;

  // Getters
  TransportMode get mode => _mode;
  bool get hapticsEnabled => _hapticsEnabled;
  bool get hardwareVolEnabled => _hardwareVolEnabled;
  bool get appShortcutsMode => _appShortcutsMode;

  bool get isWifiConnected => _wifiRemote?.isClosed == false;
  bool get isBtConnected => _btState == 'CONNECTED';
  bool get isAnyConnected => isWifiConnected || isBtConnected;
  bool get isWifiBusy => _wifiBusy;
  bool get isScanning => _scanning;
  bool get hasSavedTvs => _savedTvs.isNotEmpty;
  String? get wifiLiveSummary => _wifiLiveSummary;

  List<SavedTv> get savedTvs => List.unmodifiable(_savedTvs);
  SavedTv? get activeWifiTv => _activeWifiTv;
  List<DiscoveredTv> get discoveredTvs => _discoveredMap.values.toList();

  List<Map<String, String>> get pairedBtDevices => List.unmodifiable(_pairedBtDevices);
  String? get selectedBtAddress => _selectedBtAddress;
  String get btState => _btState;
  String? get connectedBtName => _connectedBtName;

  String get status => _status;
  String? get localWifiIp => _localWifiIp;
  String? get lastMediaUrl => _lastMediaUrl;

  String get connectedTvLabel {
    if (isWifiConnected && _activeWifiTv != null) {
      return _activeWifiTv!.name;
    }
    if (isBtConnected && _connectedBtName != null && _connectedBtName!.isNotEmpty) {
      return _connectedBtName!;
    }
    if (_savedTvs.isNotEmpty) {
      return _savedTvs.first.name;
    }
    return 'No TV Connected';
  }

  Future<void> initialize() async {
    _btChannel.setMethodCallHandler(_handleBtCallback);
    _sysChannel.setMethodCallHandler(_handleSysCallback);

    final prefs = await SharedPreferences.getInstance();

    // Load preferences
    final modeIdx = prefs.getInt(_kTransportMode);
    if (modeIdx != null && modeIdx >= 0 && modeIdx < TransportMode.values.length) {
      _mode = TransportMode.values[modeIdx];
    }
    _hapticsEnabled = prefs.getBool(_kHaptics) ?? true;
    _hardwareVolEnabled = prefs.getBool(_kHardwareVol) ?? false;
    _appShortcutsMode = prefs.getBool(_kAppShortcutsMode) ?? true;
    _selectedBtAddress = prefs.getString(_kBtAddress);

    await _applyHardwareVolSetting(_hardwareVolEnabled);

    // Load or generate PERMANENT client identity so TVs remember this phone forever
    final savedPem = prefs.getString(_kClientPem);
    if (savedPem != null && savedPem.isNotEmpty) {
      _clientIdentity = TvClientIdentity.fromPem(savedPem);
    } else {
      _clientIdentity = await TvClientIdentity.generate(now: DateTime.now());
      await prefs.setString(_kClientPem, _clientIdentity!.toPem());
    }

    // Load saved TVs (and migrate single-TV v1 keys seamlessly)
    final savedJson = prefs.getString(_kSavedTvs);
    if (savedJson != null && savedJson.isNotEmpty) {
      try {
        final list = jsonDecode(savedJson) as List;
        _savedTvs = list.map((e) => SavedTv.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      } catch (_) {
        _savedTvs = [];
      }
    }

    final legacyIp = prefs.getString(_kLegacyIp);
    final legacyFp = prefs.getString(_kLegacyFingerprint);
    if (legacyIp != null &&
        isValidIpv4(legacyIp) &&
        legacyFp != null &&
        legacyFp.isNotEmpty) {
      final exists = _savedTvs.any((t) => t.fingerprint == legacyFp);
      if (!exists) {
        _savedTvs.insert(
          0,
          SavedTv(
            fingerprint: legacyFp,
            ip: legacyIp,
            name: 'Mi Pro TV',
            btAddress: _selectedBtAddress,
            lastUsedMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        await _persistSavedTvs();
      }
    }

    _savedTvs.sort((a, b) => b.lastUsedMs.compareTo(a.lastUsedMs));
    _status = _savedTvs.isNotEmpty
        ? 'Reconnecting to ${_savedTvs.first.name}...'
        : 'Ready. Scan Wi-Fi TVs or connect Bluetooth in Settings.';
    notifyListeners();

    // Auto-reconnect BOTH transports quietly in background (no pairing code prompts!)
    unawaited(_autoReconnectAll(silent: true));
  }

  Future<void> onAppResumed() async {
    // Silently verify and heal connections whenever user returns to the app
    if (!isWifiConnected && _savedTvs.isNotEmpty && _mode != TransportMode.bluetooth) {
      unawaited(reconnectSavedWifi(silent: true, allowDhcpHeal: true));
    }
    if (!isBtConnected && _selectedBtAddress != null && _mode != TransportMode.wifi) {
      unawaited(initBluetoothHid(autoConnectSaved: true));
    }
  }

  Future<void> _autoReconnectAll({bool silent = true}) async {
    if (_mode != TransportMode.wifi) {
      unawaited(initBluetoothHid(autoConnectSaved: true));
    }
    if (_mode != TransportMode.bluetooth && _savedTvs.isNotEmpty) {
      await reconnectSavedWifi(silent: silent, allowDhcpHeal: true);
    }
  }

  // ---------------------------------------------------------------------------
  // Native callbacks
  // ---------------------------------------------------------------------------

  Future<void> _handleBtCallback(MethodCall call) async {
    if (call.method == 'onBtState') {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      _btState = args['state']?.toString() ?? 'UNKNOWN';
      final dev = args['device']?.toString();
      if (_btState == 'CONNECTED' && dev != null && dev.isNotEmpty) {
        _connectedBtName = dev;
        _status = 'Bluetooth connected ($dev)';
      } else if (_btState == 'DISCONNECTED') {
        _connectedBtName = null;
      }
      notifyListeners();
    }
  }

  Future<void> _handleSysCallback(MethodCall call) async {
    if (call.method == 'onTvDiscovered') {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final host = args['host']?.toString() ?? '';
      if (!_scanning || !isValidIpv4(host)) return;
      final name = args['name']?.toString() ?? 'Android TV';
      final port = (args['port'] as num?)?.toInt() ?? 6466;
      final serviceType = args['serviceType']?.toString() ?? '';
      final isV1 = serviceType.contains('_androidtvremote._tcp') && !serviceType.contains('2');

      if (_discoveredMap[host]?.fingerprint != null) return;
      _discoveredMap[host] = DiscoveredTv(
        name: name,
        ip: host,
        port: port,
        source: 'mDNS',
        isLegacyV1: isV1,
      );
      notifyListeners();
    } else if (call.method == 'onHardwareVolumeKey') {
      final dir = call.arguments?.toString();
      if (dir == 'up') {
        unawaited(sendKey(RemoteKey.volUp));
      } else if (dir == 'down') {
        unawaited(sendKey(RemoteKey.volDown));
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Preferences setters
  // ---------------------------------------------------------------------------

  Future<void> setTransportMode(TransportMode next) async {
    _mode = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kTransportMode, next.index);
    _status = 'Transport mode: ${next.name.toUpperCase()}';
    notifyListeners();
  }

  Future<void> setHapticsEnabled(bool value) async {
    _hapticsEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHaptics, value);
    notifyListeners();
  }

  Future<void> setHardwareVolEnabled(bool value) async {
    _hardwareVolEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHardwareVol, value);
    await _applyHardwareVolSetting(value);
    notifyListeners();
  }

  Future<void> setAppShortcutsMode(bool value) async {
    _appShortcutsMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAppShortcutsMode, value);
    notifyListeners();
  }

  Future<void> _applyHardwareVolSetting(bool enabled) async {
    try {
      await _sysChannel.invokeMethod('setVolumeKeysEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Wi-Fi Discovery (Native NSD + /24 Certificate Probe)
  // ---------------------------------------------------------------------------

  Future<void> scanWifiTvs() async {
    if (_scanning) return;
    if (!await _refreshLocalWifiIp()) {
      _status = 'Connect phone to TV\'s Wi-Fi for Wi-Fi mode, or use BT HID offline.';
      notifyListeners();
      return;
    }

    _scanning = true;
    _discoveredMap.clear();
    _status = 'Scanning Wi-Fi for Android TVs (mDNS + certificate probe)...';
    notifyListeners();

    try {
      await _sysChannel.invokeMethod('startNsdScan');
    } on PlatformException {
      // The certificate scan still works when the platform NSD service is unavailable.
    } on MissingPluginException {
      // The certificate scan still works when the platform NSD service is unavailable.
    }

    final localIp = _localWifiIp!;
    final octets = localIp.split('.').map(int.parse).toList();
    final prefix = '${octets[0]}.${octets[1]}.${octets[2]}';
    final hosts = <String>{
      ..._savedTvs.map((tv) => tv.ip).where(isValidIpv4),
    };
    for (var lastOctet = 1; lastOctet <= 254; lastOctet++) {
      if (lastOctet != octets[3]) hosts.add('$prefix.$lastOctet');
    }

    var scanFailed = false;
    try {
      await for (final result in TvProbe.scan(
        hosts,
        identity: _clientIdentity,
        concurrency: 32,
        timeout: const Duration(milliseconds: 850),
      )) {
        if (!_scanning) break;
        final ip = result.host.toString();
        final identity = result.tv;
        final model = identity.model;
        final name = model ?? identity.device ?? identity.product ?? 'Android TV';
        _discoveredMap[ip] = DiscoveredTv(
          name: name,
          ip: ip,
          port: TvPairing.defaultPort,
          source: 'LAN certificate',
          model: model,
          fingerprint: identity.fingerprint,
        );
        notifyListeners();
      }
    } catch (_) {
      scanFailed = true;
    } finally {
      await stopWifiScan();
      if (scanFailed) {
        _status = 'Wi-Fi scan could not complete. Check the network and try again.';
        notifyListeners();
      }
    }
  }

  static bool isValidIpv4(String value) {
    return RegExp(
      r'^(?:(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\.){3}(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])$',
    ).hasMatch(value);
  }

  Future<bool> _refreshLocalWifiIp() async {
    try {
      final address = await _sysChannel.invokeMethod<String>('getLocalWifiIp');
      _localWifiIp = address != null && isValidIpv4(address) ? address : null;
    } on PlatformException {
      _localWifiIp = null;
    } on MissingPluginException {
      _localWifiIp = null;
    }
    return _localWifiIp != null;
  }

  Future<void> stopWifiScan() async {
    _scanning = false;
    try {
      await _sysChannel.invokeMethod('stopNsdScan');
    } catch (_) {}
    _status = _localWifiIp == null
        ? 'Connect phone to TV\'s Wi-Fi for Wi-Fi mode, or use BT HID offline.'
        : _discoveredMap.isEmpty
            ? 'Scan finished. No new Wi-Fi TVs found.'
            : 'Found ${_discoveredMap.length} TV(s) on Wi-Fi.';
    notifyListeners();
  }

  SavedTv? _findSavedByIp(String ip) {
    for (final tv in _savedTvs) {
      if (tv.ip == ip) return tv;
    }
    return null;
  }

  bool isIpAlreadyPaired(String ip) => _findSavedByIp(ip) != null;

  bool isFingerprintAlreadyPaired(String? fingerprint) {
    return fingerprint != null && _savedTvs.any((tv) => tv.fingerprint == fingerprint);
  }

  void _updateWifiLiveSummary(TvState state) {
    final details = <String>[];
    if (state.power != null) details.add(state.power! ? 'On' : 'Off');
    final volume = state.volume;
    if (volume != null) {
      details.add('Vol ${volume.level}/${volume.maximum}${volume.muted ? ' · Muted' : ''}');
    }
    final app = state.app;
    if (app != null && app.isNotEmpty) details.add(app.split('.').last);
    _wifiLiveSummary = details.isEmpty ? null : details.join(' · ');
  }

  Future<void> _attachWifiRemote(TvRemote remote) async {
    await _wifiStateSubscription?.cancel();
    _wifiRemote = remote;
    _updateWifiLiveSummary(remote.state);
    _wifiStateSubscription = remote.changes.listen((state) {
      _updateWifiLiveSummary(state);
      notifyListeners();
    }, onDone: notifyListeners);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Wi-Fi Zero-Re-Pair Connect + DHCP Self-Healing + First-Time Pairing
  // ---------------------------------------------------------------------------

  /// Tries to connect to [ip] using any already-saved TV fingerprint WITHOUT showing a PIN prompt.
  /// Returns true if connected using saved pairing; false if the TV needs first-time pairing.
  Future<bool> tryConnectWithSavedCredentials(String ip, {String? discoveredName}) async {
    if (_clientIdentity == null || _savedTvs.isEmpty) return false;

    // Order saved TVs with matching IP first, then most recently used
    final candidates = List<SavedTv>.from(_savedTvs)
      ..sort((a, b) {
        if (a.ip == ip && b.ip != ip) return -1;
        if (b.ip == ip && a.ip != ip) return 1;
        return b.lastUsedMs.compareTo(a.lastUsedMs);
      });

    for (final saved in candidates) {
      try {
        await _wifiRemote?.close();
        final remote = await TvRemote.connect(
          ip,
          identity: _clientIdentity!,
          fingerprint: saved.fingerprint,
          features: {...TvFeature.defaults, TvFeature.ime},
        );
        await _attachWifiRemote(remote);
        final updated = saved.copyWith(
          ip: ip,
          name: (discoveredName != null && discoveredName.isNotEmpty && !discoveredName.startsWith('Android TV ('))
              ? discoveredName
              : saved.name,
          lastUsedMs: DateTime.now().millisecondsSinceEpoch,
        );
        await _upsertSavedTv(updated);
        _activeWifiTv = updated;
        _status = 'Wi-Fi connected (${updated.name})';
        notifyListeners();
        return true;
      } catch (_) {
        // Fingerprint didn't match this TV or host refused; try next saved TV
      }
    }
    return false;
  }

  Future<bool> reconnectSavedWifi({bool silent = false, bool allowDhcpHeal = true}) async {
    if (_clientIdentity == null || _savedTvs.isEmpty) return false;
    if (_wifiBusy) return isWifiConnected;
    if (!await _refreshLocalWifiIp()) {
      _status = 'Connect phone to TV\'s Wi-Fi for Wi-Fi mode, or use BT HID offline.';
      notifyListeners();
      return false;
    }

    _wifiBusy = true;
    if (!silent) {
      _status = 'Connecting to ${_savedTvs.first.name}...';
      notifyListeners();
    }

    try {
      // Step 1: Fast direct connect to each saved TV's last known IP (no PIN!)
      for (final saved in _savedTvs) {
        try {
          await _wifiRemote?.close();
          final remote = await TvRemote.connect(
            saved.ip,
            identity: _clientIdentity!,
            fingerprint: saved.fingerprint,
            features: {...TvFeature.defaults, TvFeature.ime},
          );
          await _attachWifiRemote(remote);
          final updated = saved.copyWith(lastUsedMs: DateTime.now().millisecondsSinceEpoch);
          await _upsertSavedTv(updated);
          _activeWifiTv = updated;
          _status = 'Wi-Fi connected (${updated.name})';
          notifyListeners();
          return true;
        } catch (_) {}
      }

      // Step 2: DHCP Self-Heal — if TV IP changed, scan LAN and match saved fingerprint!
      if (allowDhcpHeal) {
        if (!silent) {
          _status = 'TV IP may have changed — scanning LAN to reconnect without pairing...';
          notifyListeners();
        }
        await scanWifiTvs();
        for (final found in _discoveredMap.values) {
          if (found.isLegacyV1) continue;
          final matched = await tryConnectWithSavedCredentials(found.ip, discoveredName: found.name);
          if (matched) return true;
        }
      }

      if (!silent) {
        _status = isBtConnected
            ? 'TV Wi-Fi offline — using Bluetooth HID.'
            : 'Could not reach TV over Wi-Fi. Check TV power or use Bluetooth.';
        notifyListeners();
      }
      return false;
    } finally {
      _wifiBusy = false;
      notifyListeners();
    }
  }

  /// Connects to [host] without pairing if already paired; otherwise runs 1-time 6-char PIN pairing.
  Future<bool> connectOrPairWifi({
    required String host,
    String? tvName,
    required Future<String?> Function(String displayName) promptPin,
    bool forceRepPair = false,
    bool allowPairing = true,
  }) async {
    final trimmedHost = host.trim();
    if (trimmedHost.isEmpty || _clientIdentity == null) return false;
    if (!isValidIpv4(trimmedHost)) {
      _status = 'Enter a complete IPv4 address (for example, 192.168.1.25).';
      notifyListeners();
      return false;
    }
    if (!await _refreshLocalWifiIp()) {
      _status = 'Connect phone to TV\'s Wi-Fi for Wi-Fi mode, or use BT HID offline.';
      notifyListeners();
      return false;
    }

    _wifiBusy = true;
    _status = 'Checking saved pairing for $trimmedHost...';
    notifyListeners();

    try {
      // First: try reconnecting WITHOUT code if we already paired this TV before!
      if (!forceRepPair) {
        final connectedWithoutCode = await tryConnectWithSavedCredentials(
          trimmedHost,
          discoveredName: tvName,
        );
        if (connectedWithoutCode) {
          return true;
        }
      }

      if (!allowPairing) {
        _status = 'Could not reconnect to the saved TV without pairing. Check its Wi-Fi connection or TV settings.';
        notifyListeners();
        return false;
      }

      // Otherwise: One-time 6-character PIN pairing
      _status = 'Requesting 6-character pairing code on $trimmedHost...';
      notifyListeners();

      final pairing = await TvPairing.start(
        trimmedHost,
        identity: _clientIdentity!,
        clientName: 'MiProRemote',
      );

      final displayName = (tvName != null && tvName.isNotEmpty && !tvName.startsWith('Android TV ('))
          ? tvName
          : (pairing.tv.model ?? trimmedHost);

      final pin = await promptPin(displayName);
      if (pin == null || pin.trim().isEmpty) {
        await pairing.cancel();
        _status = 'Pairing cancelled.';
        notifyListeners();
        return false;
      }

      final result = await pairing.finish(pin.trim());
      final saved = SavedTv(
        fingerprint: result.fingerprint,
        ip: trimmedHost,
        name: displayName,
        model: pairing.tv.model,
        btAddress: _selectedBtAddress,
        lastUsedMs: DateTime.now().millisecondsSinceEpoch,
      );
      await _upsertSavedTv(saved);

      await _wifiRemote?.close();
      final remote = await TvRemote.connect(
        trimmedHost,
        identity: _clientIdentity!,
        fingerprint: saved.fingerprint,
        features: {...TvFeature.defaults, TvFeature.ime},
      );
      await _attachWifiRemote(remote);
      _activeWifiTv = saved;
      _status = 'Paired & saved! Future connections need no code.';
      notifyListeners();
      return true;
    } catch (e) {
      _status = 'Wi-Fi error: $e';
      notifyListeners();
      return false;
    } finally {
      _wifiBusy = false;
      notifyListeners();
    }
  }

  Future<void> disconnectWifi() async {
    await _wifiStateSubscription?.cancel();
    _wifiStateSubscription = null;
    await _wifiRemote?.close();
    _wifiRemote = null;
    _wifiLiveSummary = null;
    _status = 'Wi-Fi disconnected';
    notifyListeners();
  }

  Future<void> forgetSavedTv(String fingerprint) async {
    if (_activeWifiTv?.fingerprint == fingerprint) {
      await _wifiStateSubscription?.cancel();
      _wifiStateSubscription = null;
      await _wifiRemote?.close();
      _wifiRemote = null;
      _wifiLiveSummary = null;
      _activeWifiTv = null;
    }
    _savedTvs.removeWhere((t) => t.fingerprint == fingerprint);
    await _persistSavedTvs();

    final prefs = await SharedPreferences.getInstance();
    if (_savedTvs.isEmpty) {
      await prefs.remove(_kLegacyIp);
      await prefs.remove(_kLegacyFingerprint);
    }
    _status = 'Removed saved TV.';
    notifyListeners();
  }

  Future<void> _upsertSavedTv(SavedTv tv) async {
    _savedTvs.removeWhere((e) => e.fingerprint == tv.fingerprint);
    _savedTvs.insert(0, tv);
    await _persistSavedTvs();

    // Keep legacy keys updated too
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLegacyIp, tv.ip);
    await prefs.setString(_kLegacyFingerprint, tv.fingerprint);
  }

  Future<void> _persistSavedTvs() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_savedTvs.map((e) => e.toJson()).toList());
    await prefs.setString(_kSavedTvs, encoded);
  }

  // ---------------------------------------------------------------------------
  // Bluetooth HID Controls
  // ---------------------------------------------------------------------------

  Future<void> initBluetoothHid({bool autoConnectSaved = false}) async {
    try {
      final ok = await _btChannel.invokeMethod<bool>('initHid') ?? false;
      final rawList = await _btChannel.invokeMethod<List>('getPairedDevices') ?? [];
      final devices = rawList.map((e) => Map<String, String>.from(e as Map)).toList();

      _pairedBtDevices = devices;
      final savedExists = devices.any((d) => d['address'] == _selectedBtAddress);
      if (!savedExists) {
        _selectedBtAddress = devices.isNotEmpty ? devices.first['address'] : null;
      }
      if (!ok) {
        _status = 'Turn on Bluetooth to use offline BT HID mode.';
      }
      notifyListeners();

      if (autoConnectSaved && ok && _selectedBtAddress != null && !isBtConnected) {
        await Future.delayed(const Duration(milliseconds: 550));
        if (!isBtConnected) {
          await connectBluetooth(_selectedBtAddress!);
        }
      }
    } on PlatformException catch (e) {
      _status = e.message ?? 'Bluetooth permission required.';
      notifyListeners();
    }
  }

  Future<void> makeBluetoothDiscoverable() async {
    try {
      await _btChannel.invokeMethod('makeDiscoverable');
      _status = 'Phone visible for 120s. On Mi TV: Settings > Remotes & Accessories > Add accessory.';
      notifyListeners();
    } on PlatformException catch (e) {
      _status = e.message ?? 'Could not enable discoverability.';
      notifyListeners();
    }
  }

  Future<void> connectBluetooth(String address) async {
    _selectedBtAddress = address;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBtAddress, address);
    SavedTv? associatedTv = _activeWifiTv;
    if (associatedTv == null && _savedTvs.length == 1) {
      associatedTv = _savedTvs.single;
    }
    if (associatedTv != null) {
      await _upsertSavedTv(
        associatedTv.copyWith(
          btAddress: address,
          lastUsedMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }
    try {
      final ok = await _btChannel.invokeMethod<bool>('connect', {'address': address}) ?? false;
      _status = ok ? 'Connecting Bluetooth HID...' : 'Bluetooth connect failed. Ensure TV is paired.';
    } on PlatformException catch (e) {
      _status = e.message ?? 'Bluetooth permission needed.';
    }
    notifyListeners();
  }

  Future<void> disconnectBluetooth() async {
    try {
      await _btChannel.invokeMethod('disconnect');
      _status = 'Bluetooth disconnected.';
    } on PlatformException catch (e) {
      _status = e.message ?? 'Bluetooth error.';
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Unified Key, Text, App Launch & Mirroring Actions
  // ---------------------------------------------------------------------------

  Future<void> sendKey(RemoteKey key) async {
    if (_hapticsEnabled) {
      HapticFeedback.lightImpact();
    }

    final preferWifi = switch (_mode) {
      TransportMode.wifi => true,
      TransportMode.bluetooth => false,
      TransportMode.auto => isWifiConnected,
    };

    if (preferWifi) {
      if (isWifiConnected) {
        try {
          _wifiRemote!.sendKeyCode(key.androidKeyCode);
          return;
        } catch (_) {
          // Socket dropped — try auto fallback if in Auto mode
          if (_mode == TransportMode.auto && isBtConnected) {
            await _sendBtKey(key);
            return;
          }
          // Trigger silent reconnect in background
          unawaited(reconnectSavedWifi(silent: true, allowDhcpHeal: false));
          _status = 'Wi-Fi reconnecting...';
          notifyListeners();
          return;
        }
      } else if (_mode == TransportMode.auto) {
        if (isBtConnected) {
          await _sendBtKey(key);
          return;
        }
        // Try waking saved Wi-Fi silently
        unawaited(reconnectSavedWifi(silent: true, allowDhcpHeal: false));
      }
      _status = 'Not connected. Open Settings to connect Wi-Fi or Bluetooth.';
      notifyListeners();
    } else {
      await _sendBtKey(key);
    }
  }

  Future<void> _sendBtKey(RemoteKey key) async {
    if (!isBtConnected) {
      _status = 'Bluetooth HID not connected. Connect under Settings.';
      notifyListeners();
      return;
    }
    try {
      if (key.hidKeyCode != null) {
        await _btChannel.invokeMethod('sendKeyboardKey', {
          'modifier': 0,
          'keyCode': key.hidKeyCode,
        });
      } else if (key.consumerUsage != null) {
        await _btChannel.invokeMethod('sendKey', {'usage': key.consumerUsage});
      }
    } on PlatformException catch (e) {
      _status = e.message ?? 'Bluetooth send error.';
      notifyListeners();
    }
  }

  Future<void> sendTextToTv(String text) async {
    if (text.isEmpty) return;
    if (_hapticsEnabled) HapticFeedback.selectionClick();

    if (isWifiConnected && _mode != TransportMode.bluetooth) {
      try {
        final textField = _wifiRemote!.textField;
        if (textField == null) {
          if (_mode == TransportMode.wifi || !isBtConnected) {
            _status = 'Focus a search or text box on the TV first.';
            notifyListeners();
            return;
          }
        } else {
          await textField.setText(text);
          _status = 'Sent text via Wi-Fi';
          notifyListeners();
          return;
        }
      } catch (e) {
        if (_mode == TransportMode.wifi || !isBtConnected) {
          _status = 'Focus a search/text box on the TV first ($e)';
          notifyListeners();
          return;
        }
      }
    }

    if (isBtConnected) {
      try {
        await _btChannel.invokeMethod('sendText', {'text': text});
        _status = 'Typed text via Bluetooth HID';
      } on PlatformException catch (e) {
        _status = e.message ?? 'Bluetooth text error.';
      }
      notifyListeners();
      return;
    }

    _status = 'Connect Wi-Fi or Bluetooth to type on TV.';
    notifyListeners();
  }

  Future<void> openAppLink(AppShortcut app) async {
    if (_hapticsEnabled) HapticFeedback.mediumImpact();
    if (!isWifiConnected) {
      _status = 'Direct app launch (${app.label}) requires Wi-Fi connection.';
      notifyListeners();
      return;
    }
    try {
      await Future<void>.sync(() => _wifiRemote!.openLink(app.link));
      _status = 'Opening ${app.label} on TV...';
    } catch (e) {
      _status = 'TV refused ${app.label} link ($e)';
    }
    notifyListeners();
  }

  Future<void> openNativeScreenMirroring() async {
    if (_hapticsEnabled) HapticFeedback.mediumImpact();
    try {
      await _sysChannel.invokeMethod('openCastSettings');
    } catch (e) {
      _status = 'Could not open Cast settings: $e';
      notifyListeners();
    }
  }

  Future<String?> pickAndCastLocalMedia(String mimeType) async {
    if (_hapticsEnabled) HapticFeedback.lightImpact();
    try {
      final raw = await _sysChannel.invokeMethod<Map>('pickMedia', {'mimeType': mimeType});
      if (raw == null) return null;
      final picked = Map<String, dynamic>.from(raw);
      final path = picked['path'] as String;
      final name = picked['name'] as String;
      final actualMime = picked['mimeType'] as String;

      _localWifiIp ??= await _sysChannel.invokeMethod<String>('getLocalWifiIp');
      if (_localWifiIp == null || _localWifiIp!.isEmpty) {
        _status = 'Connect to Wi-Fi to share local media to your TV.';
        notifyListeners();
        return null;
      }

      final url = await mediaServer.startServing(
        localIp: _localWifiIp!,
        filePath: path,
        fileName: name,
        mimeType: actualMime,
      );
      _lastMediaUrl = url;

      if (isWifiConnected) {
        try {
          await Future<void>.sync(() => _wifiRemote!.openLink(url));
          _status = 'Casting "$name" to TV...';
        } catch (_) {
          _status = 'Serving "$name" on LAN. Use Screen Mirroring if Mi TV blocked direct URL.';
        }
      } else {
        _status = 'Serving "$name" on local Wi-Fi ($url). Connect Wi-Fi to push to TV.';
      }
      notifyListeners();
      return url;
    } on PlatformException catch (e) {
      _status = e.message ?? 'Could not pick media file.';
      notifyListeners();
      return null;
    }
  }

  Future<void> stopMediaServer() async {
    await mediaServer.stop();
    _lastMediaUrl = null;
    _status = 'Stopped local media server.';
    notifyListeners();
  }

  @override
  void dispose() {
    _wifiStateSubscription?.cancel();
    _wifiRemote?.close();
    mediaServer.stop();
    super.dispose();
  }
}
