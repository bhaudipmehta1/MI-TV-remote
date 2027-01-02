import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/control_screen.dart';
import 'screens/mirroring_screen.dart';
import 'screens/remote_screen.dart';
import 'screens/settings_screen.dart';
import 'services/remote_controller.dart';
import 'theme/remote_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: RemoteTheme.bgDark,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const MiProRemoteApp());
}

class MiProRemoteApp extends StatelessWidget {
  const MiProRemoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mi Pro Remote',
      debugShowCheckedModeBanner: false,
      theme: RemoteTheme.buildTheme(),
      home: const RemoteHomeShell(),
    );
  }
}

class RemoteHomeShell extends StatefulWidget {
  const RemoteHomeShell({super.key});

  @override
  State<RemoteHomeShell> createState() => _RemoteHomeShellState();
}

class _RemoteHomeShellState extends State<RemoteHomeShell> with WidgetsBindingObserver {
  final RemoteController _controller = RemoteController();
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.onAppResumed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Scaffold(
          body: IndexedStack(
            index: _tabIndex,
            children: [
              RemoteScreen(
                controller: _controller,
                onOpenSettings: () => setState(() => _tabIndex = 3),
              ),
              ControlScreen(controller: _controller),
              MirroringScreen(controller: _controller),
              SettingsScreen(controller: _controller),
            ],
          ),
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              color: RemoteTheme.bgDark,
              border: Border(top: BorderSide(color: Colors.white10, width: 0.8)),
            ),
            child: BottomNavigationBar(
              currentIndex: _tabIndex,
              onTap: (i) => setState(() => _tabIndex = i),
              backgroundColor: RemoteTheme.bgDark,
              type: BottomNavigationBarType.fixed,
              selectedItemColor: RemoteTheme.navActiveBlue,
              unselectedItemColor: RemoteTheme.navInactive,
              selectedFontSize: 12,
              unselectedFontSize: 12,
              elevation: 0,
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.settings_remote_rounded),
                  label: 'Remote',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.grid_view_rounded),
                  label: 'Control',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.cast_connected_rounded),
                  label: 'Mirroring',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.settings_outlined),
                  activeIcon: Icon(Icons.settings_rounded),
                  label: 'Settings',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
