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
  bool _numericMode = false;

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

  Future<void> _voiceToText() async {
    final spoken = await widget.controller.startVoiceInput(
      prompt: 'Speak text or number for TV',
      sendImmediately: false,
    );
    if (spoken != null && spoken.isNotEmpty) {
      setState(() => _textCtrl.text = spoken);
      await widget.controller.sendTextToTv(spoken);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Column(
          children: [
            // Input mode toggle: Text Keyboard vs Numeric Keypad
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, icon: Icon(Icons.keyboard_rounded), label: Text('Text')),
                ButtonSegment(value: true, icon: Icon(Icons.dialpad_rounded), label: Text('Numeric')),
              ],
              selected: {_numericMode},
              onSelectionChanged: (s) => setState(() => _numericMode = s.first),
            ),
            const SizedBox(height: 14),

            // Query / Number Input Bar with Voice-to-Text
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: RemoteTheme.bgCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.mic_rounded, color: RemoteTheme.navActiveBlue),
                    onPressed: _voiceToText,
                    tooltip: 'Voice to Text',
                  ),
                  Expanded(
                    child: TextField(
                      controller: _textCtrl,
                      keyboardType: _numericMode ? TextInputType.number : TextInputType.text,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendText(),
                      decoration: InputDecoration(
                        hintText: _numericMode ? 'Enter numbers...' : 'Search or type text for TV...',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.backspace_outlined, size: 20, color: RemoteTheme.textSecondary),
                    onPressed: () => ctrl.sendKey(RemoteKey.backspace),
                    tooltip: 'TV Backspace',
                  ),
                  FilledButton(
                    onPressed: _sendText,
                    child: const Text('Send'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            if (_numericMode) ...[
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
                  SurfaceRoundButton(size: 74, onTap: () => ctrl.sendKey(RemoteKey.ttx), child: const Text('TTX')),
                  SurfaceRoundButton(size: 74, onTap: () => ctrl.sendKey(RemoteKey.num0), child: const Text('0', style: TextStyle(fontSize: 28))),
                  SurfaceRoundButton(size: 74, onTap: () => ctrl.sendKey(RemoteKey.preCh), child: const Text('PRE-CH', style: TextStyle(fontSize: 12))),
                ],
              ),
            ] else ...[
              // Quick Voice & Enter action card in Text mode
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: RemoteTheme.surfaceButton,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Tap the text box above to open your full phone keyboard, or use the mic icon for Voice-to-Text.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: RemoteTheme.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _voiceToText,
                          icon: const Icon(Icons.mic_rounded),
                          label: const Text('Voice Input'),
                        ),
                        FilledButton.icon(
                          onPressed: () => ctrl.sendKey(RemoteKey.enter),
                          icon: const Icon(Icons.keyboard_return_rounded),
                          label: const Text('TV Enter'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),

            // Media controls
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SurfaceRoundButton(size: 64, onTap: () => ctrl.sendKey(RemoteKey.rewind), child: const Icon(Icons.fast_rewind_rounded)),
                SurfaceRoundButton(size: 64, onTap: () => ctrl.sendKey(RemoteKey.stop), child: const Icon(Icons.stop_rounded)),
                SurfaceRoundButton(size: 64, onTap: () => ctrl.sendKey(RemoteKey.playPause), child: const Icon(Icons.play_arrow_rounded)),
                SurfaceRoundButton(size: 64, onTap: () => ctrl.sendKey(RemoteKey.fastForward), child: const Icon(Icons.fast_forward_rounded)),
              ],
            ),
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
              Text(s.digit, style: const TextStyle(color: RemoteTheme.textPrimary, fontSize: 26)),
              if (s.sub.isNotEmpty)
                Text(s.sub, style: const TextStyle(color: RemoteTheme.textSecondary, fontSize: 10)),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _NumSpec {
  final String digit;
  final String sub;
  final RemoteKey key;
  const _NumSpec(this.digit, this.sub, this.key);
}
