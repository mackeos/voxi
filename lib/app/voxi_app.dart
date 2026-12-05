import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../presentation/placeholder_screens.dart';
import '../presentation/workspace/mock_workspace.dart';

class VoxiApp extends StatelessWidget {
  const VoxiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'voxi',
      theme: voxiLightTheme(),
      darkTheme: voxiDarkTheme(),
      themeMode: ThemeMode.dark, // dark-first product
      home: const VoxiShell(),
    );
  }
}

/// Four top-level areas per the approved information architecture:
/// Connections, Workspace, Identities, Settings. The workspace is the
/// product's centerpiece, so the shell starts there. The persistent
/// voice-session bar joins this shell with the session controller (M2/M3).
class VoxiShell extends StatefulWidget {
  const VoxiShell({super.key});

  @override
  State<VoxiShell> createState() => _VoxiShellState();
}

class _VoxiShellState extends State<VoxiShell> {
  int _area = 1;

  static const List<Widget> _areas = <Widget>[
    ConnectionsScreen(),
    MockWorkspaceScreen(),
    IdentitiesScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _area, children: _areas),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _area,
        onDestinationSelected: (int index) => setState(() => _area = index),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.dns_outlined),
            selectedIcon: Icon(Icons.dns),
            label: 'Connections',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_tree_outlined),
            selectedIcon: Icon(Icons.account_tree),
            label: 'Workspace',
          ),
          NavigationDestination(
            icon: Icon(Icons.key_outlined),
            selectedIcon: Icon(Icons.key),
            label: 'Identities',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
