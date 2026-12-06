import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../presentation/connections/connections_screen.dart';
import '../presentation/settings/settings_screen.dart';
import '../presentation/workspace/workspace_screen.dart';
import 'services.dart';

/// The app. The interface follows the theme the user chose in the settings.
class VoxiApp extends StatelessWidget {
  const VoxiApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: services.preferences,
      builder: (BuildContext context, Widget? shell) => MaterialApp(
        title: 'voxi',
        debugShowCheckedModeBanner: false,
        theme: voxiLightTheme(),
        darkTheme: voxiDarkTheme(),
        themeMode: services.themeMode,
        home: shell,
      ),
      // The shell is the same widget under either theme, so a change of
      // theme keeps where the user is.
      child: VoxiShell(services: services),
    );
  }
}

/// Three top-level areas: Connections, Workspace and Settings.
///
/// The workspace is the product's centerpiece, so the shell starts there and
/// it stays in memory while the user is elsewhere: a connection keeps running
/// and its place in the tree is kept. The identity lives in the settings: it
/// is something to look after once, not a place to keep returning to.
class VoxiShell extends StatefulWidget {
  const VoxiShell({super.key, required this.services});

  final AppServices services;

  @override
  State<VoxiShell> createState() => _VoxiShellState();
}

class _VoxiShellState extends State<VoxiShell> {
  /// The workspace is the start area.
  int _area = 1;

  static const int _connections = 0;
  static const int _workspace = 1;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _area,
        children: <Widget>[
          ConnectionsScreen(
            services: widget.services,
            // A connection that has started is followed in the workspace,
            // where its steps and then the tree are shown.
            onConnectStarted: () => _goTo(_workspace),
            onOpenWorkspace: () => _goTo(_workspace),
          ),
          WorkspaceScreen(
            services: widget.services,
            onConnectRequested: () => _goTo(_connections),
          ),
          SettingsScreen(services: widget.services),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _area,
        onDestinationSelected: _goTo,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.dns_outlined),
            selectedIcon: Icon(Icons.dns_rounded),
            label: 'Connections',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_tree_outlined),
            selectedIcon: Icon(Icons.account_tree_rounded),
            label: 'Workspace',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_rounded),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  void _goTo(int area) {
    setState(() => _area = area);
  }
}
