import 'package:flutter/material.dart';
import '../models/remote_models.dart';
import '../services/remote_controller.dart';
import '../theme/remote_theme.dart';
import '../widgets/remote_buttons.dart';

class ControlScreen extends StatefulWidget {
  final RemoteController controller;
  const ControlScreen({super.key, required this.controller});

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  final _textCtrl = TextEditingController();

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendText() async {
    final value = _textCtrl.text.trim();
    if (value.isEmpty) return;
    await widget.controller.sendTextToTv(value);
    _textCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final apps = AppShortcut.defaults;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Column(
          children: [
            // TV Keyboard / Search Input Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: RemoteTheme.bgCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.keyboard_rounded, color: RemoteTheme.textSecondary, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _textCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendText(),
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        hintText: 'Type text to send to TV...',
                        hintStyle: TextStyle(color: RemoteTheme.textSecondary, fontSize: 13),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.backspace_outlined, size: 19, color: RemoteTheme.textSecondary),
                    onPressed: () => ctrl.sendKey(RemoteKey.backspace),
                    tooltip: 'TV Backspace',
                  ),
                  IconButton(
                    icon: const Icon(Icons.send_rounded, size: 20, color: RemoteTheme.navActiveBlue),
                    onPressed: _sendText,
                    tooltip: 'Send Text',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 3x4 T9 Keypad (matches screenshot 2, with fixed "4 GHI")
            _numRow([
              _NumSpec('1', '', RemoteKey.num1),
              _NumSpec('2', 'ABC', RemoteKey.num2),
              _NumSpec('3', 'DEF', RemoteKey.num3),
            ]),
            const SizedBox(height: 14),
            _numRow([
              _NumSpec('4', 'GHI', RemoteKey.num4),
              _NumSpec('5', 'JKL', RemoteKey.num5),
              _NumSpec('6', 'MNO', RemoteKey.num6),
            ]),
            const SizedBox(height: 14),
            _numRow([
              _NumSpec('7', 'PQRS', RemoteKey.num7),
              _NumSpec('8', 'TUV', RemoteKey.num8),
              _NumSpec('9', 'WXYZ', RemoteKey.num9),
            ]),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SurfaceRoundButton(
                  size: 74,
                  onTap: () => ctrl.sendKey(RemoteKey.ttx),
                  child: const Text('TTX', style: TextStyle(color: RemoteTheme.textSecondary, fontSize: 15)),
                ),
                SurfaceRoundButton(
                  size: 74,
                  onTap: () => ctrl.sendKey(RemoteKey.num0),
                  child: const Text('0', style: TextStyle(color: RemoteTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w400)),
                ),
                SurfaceRoundButton(
                  size: 74,
                  onTap: () => ctrl.sendKey(RemoteKey.preCh),
                  child: const Text('PRE-CH', style: TextStyle(color: RemoteTheme.textSecondary, fontSize: 13)),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // Media Transport Row (Rewind / Stop / Play-Pause / Fast Forward)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SurfaceRoundButton(
                  size: 66,
                  onTap: () => ctrl.sendKey(RemoteKey.rewind),
                  child: const Icon(Icons.fast_rewind_rounded, color: RemoteTheme.textPrimary, size: 26),
                ),
                SurfaceRoundButton(
                  size: 66,
                  onTap: () => ctrl.sendKey(RemoteKey.stop),
                  child: const Icon(Icons.stop_rounded, color: RemoteTheme.textPrimary, size: 26),
                ),
                SurfaceRoundButton(
                  size: 66,
                  onTap: () => ctrl.sendKey(RemoteKey.playPause),
                  child: const Icon(Icons.play_arrow_rounded, color: RemoteTheme.textPrimary, size: 28),
                ),
                SurfaceRoundButton(
                  size: 66,
                  onTap: () => ctrl.sendKey(RemoteKey.fastForward),
                  child: const Icon(Icons.fast_forward_rounded, color: RemoteTheme.textPrimary, size: 26),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // Bottom 4 Color-Outlined Pills (App Shortcuts OR Color Keys A/B/C/D)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _colorPill(
                  label: ctrl.appShortcutsMode ? apps[0].label : 'A',
                  borderColor: RemoteTheme.keyRed,
                  onTap: () => ctrl.appShortcutsMode
                      ? ctrl.openAppLink(apps[0])
                      : ctrl.sendKey(RemoteKey.progRed),
                ),
                _colorPill(
                  label: ctrl.appShortcutsMode ? apps[1].label : 'B',
                  borderColor: RemoteTheme.keyYellow,
                  onTap: () => ctrl.appShortcutsMode
                      ? ctrl.openAppLink(apps[1])
                      : ctrl.sendKey(RemoteKey.progYellow),
                ),
                _colorPill(
                  label: ctrl.appShortcutsMode ? apps[2].label : 'C',
                  borderColor: RemoteTheme.keyGreen,
                  onTap: () => ctrl.appShortcutsMode
                      ? ctrl.openAppLink(apps[2])
                      : ctrl.sendKey(RemoteKey.progGreen),
                ),
                _colorPill(
                  label: ctrl.appShortcutsMode ? apps[3].label : 'D',
                  borderColor: RemoteTheme.keyBlue,
                  onTap: () => ctrl.appShortcutsMode
                      ? ctrl.openAppLink(apps[3])
                      : ctrl.sendKey(RemoteKey.progBlue),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _numRow(List<_NumSpec> specs) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: specs.map((s) {
        return SurfaceRoundButton(
          size: 74,
          onTap: () => widget.controller.sendKey(s.key),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                s.digit,
                style: const TextStyle(color: RemoteTheme.textPrimary, fontSize: 26, fontWeight: FontWeight.w400),
              ),
              if (s.sub.isNotEmpty)
                Text(
                  s.sub,
                  style: const TextStyle(color: RemoteTheme.textSecondary, fontSize: 10, letterSpacing: 0.6),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _colorPill({
    required String label,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: OutlinedPillButton(
          width: double.infinity,
          height: 44,
          borderColor: borderColor,
          onTap: onTap,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: RemoteTheme.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _NumSpec {
  final String digit;
  final String sub;
  final RemoteKey key;
  const _NumSpec(this.digit, this.sub, this.key);
}
