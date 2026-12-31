enum TransportMode { auto, bluetooth, wifi }

enum RemoteKey {
  // Top & Nav
  power(26, consumerUsage: 0x0030),
  home(3, consumerUsage: 0x0223),
  back(4, consumerUsage: 0x0224),
  exit(111, hidKeyCode: 0x29, consumerUsage: 0x0224),
  tools(176, consumerUsage: 0x0040),
  info(165, consumerUsage: 0x0040),
  menu(82, consumerUsage: 0x0040),
  input(178, consumerUsage: 0x0040),

  // D-Pad
  up(19, consumerUsage: 0x0042),
  down(20, consumerUsage: 0x0043),
  left(21, consumerUsage: 0x0044),
  right(22, consumerUsage: 0x0045),
  ok(23, consumerUsage: 0x0041),

  // Volume & Channels
  volUp(24, consumerUsage: 0x00E9),
  volDown(25, consumerUsage: 0x00EA),
  mute(164, consumerUsage: 0x00E2),
  chUp(166, consumerUsage: 0x009C),
  chDown(167, consumerUsage: 0x009D),
  preCh(229, consumerUsage: 0x0224),
  ttx(175, consumerUsage: 0x0061),

  // Media
  rewind(89, consumerUsage: 0x00B4),
  stop(86, consumerUsage: 0x00B7),
  playPause(85, consumerUsage: 0x00CD),
  fastForward(90, consumerUsage: 0x00B3),

  // Digits (AOSP 7..16, HID Keyboard 0x27 / 0x1E..0x26)
  num0(7, hidKeyCode: 0x27),
  num1(8, hidKeyCode: 0x1E),
  num2(9, hidKeyCode: 0x1F),
  num3(10, hidKeyCode: 0x20),
  num4(11, hidKeyCode: 0x21),
  num5(12, hidKeyCode: 0x22),
  num6(13, hidKeyCode: 0x23),
  num7(14, hidKeyCode: 0x24),
  num8(15, hidKeyCode: 0x25),
  num9(16, hidKeyCode: 0x26),

  // Color Keys A/B/C/D (Red/Yellow/Green/Blue)
  progRed(183, hidKeyCode: 0x3A),
  progYellow(185, hidKeyCode: 0x3B),
  progGreen(184, hidKeyCode: 0x3C),
  progBlue(186, hidKeyCode: 0x3D),

  // Keyboard helpers
  enter(66, hidKeyCode: 0x28),
  backspace(67, hidKeyCode: 0x2A),
  search(84, consumerUsage: 0x0221);

  final int androidKeyCode;
  final int? consumerUsage;
  final int? hidKeyCode;

  const RemoteKey(
    this.androidKeyCode, {
    this.consumerUsage,
    this.hidKeyCode,
  });
}

class DiscoveredTv {
  final String name;
  final String ip;
  final int port;
  final String source; // 'mDNS' or 'LAN'
  final String? model;
  final String? fingerprint;
  final bool isLegacyV1;

  const DiscoveredTv({
    required this.name,
    required this.ip,
    required this.port,
    required this.source,
    this.model,
    this.fingerprint,
    this.isLegacyV1 = false,
  });
}

class SavedTv {
  final String fingerprint;
  final String ip;
  final String name;
  final String? model;
  final String? btAddress;
  final int lastUsedMs;

  const SavedTv({
    required this.fingerprint,
    required this.ip,
    required this.name,
    this.model,
    this.btAddress,
    required this.lastUsedMs,
  });

  SavedTv copyWith({
    String? ip,
    String? name,
    String? model,
    String? btAddress,
    int? lastUsedMs,
  }) {
    return SavedTv(
      fingerprint: fingerprint,
      ip: ip ?? this.ip,
      name: name ?? this.name,
      model: model ?? this.model,
      btAddress: btAddress ?? this.btAddress,
      lastUsedMs: lastUsedMs ?? this.lastUsedMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'fingerprint': fingerprint,
        'ip': ip,
        'name': name,
        'model': model,
        'btAddress': btAddress,
        'lastUsedMs': lastUsedMs,
      };

  factory SavedTv.fromJson(Map<String, dynamic> json) => SavedTv(
        fingerprint: json['fingerprint'] as String,
        ip: json['ip'] as String,
        name: (json['name'] as String?) ?? 'Mi Pro TV',
        model: json['model'] as String?,
        btAddress: json['btAddress'] as String?,
        lastUsedMs: (json['lastUsedMs'] as num?)?.toInt() ?? 0,
      );
}

class AppShortcut {
  final String id;
  final String label;
  final String link;

  const AppShortcut({
    required this.id,
    required this.label,
    required this.link,
  });

  static const List<AppShortcut> defaults = [
    AppShortcut(id: 'A', label: 'YouTube', link: 'https://www.youtube.com'),
    AppShortcut(id: 'B', label: 'Netflix', link: 'https://www.netflix.com'),
    AppShortcut(id: 'C', label: 'Prime', link: 'https://app.primevideo.com'),
    AppShortcut(id: 'D', label: 'Hotstar', link: 'https://www.hotstar.com'),
  ];
}
