import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../design/components.dart';
import '../../design/status.dart';
import '../../design/tokens.dart';
import '../../session/identity_store.dart';

/// The version shown under About. Keep it in step with pubspec.yaml.
const String _version = '0.1.0';

/// Settings, and the home of the identity: something to look after once,
/// rather than a place to keep returning to.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          VoxiSpacing.l,
          VoxiSpacing.s,
          VoxiSpacing.l,
          VoxiSpacing.xxl,
        ),
        children: <Widget>[
          const SectionLabel('Identity'),
          ListenableBuilder(
            listenable: services.identities,
            builder: (BuildContext context, Widget? _) =>
                _IdentitySection(services: services),
          ),
          const SizedBox(height: VoxiSpacing.xl),
          const SectionLabel('Appearance'),
          ListenableBuilder(
            listenable: services.preferences,
            builder: (BuildContext context, Widget? _) =>
                _AppearanceSection(services: services),
          ),
          const SizedBox(height: VoxiSpacing.xl),
          const SectionLabel('Diagnostics'),
          ListenableBuilder(
            listenable: services.sessions,
            builder: (BuildContext context, Widget? _) =>
                _DiagnosticsSection(services: services),
          ),
          const SizedBox(height: VoxiSpacing.xl),
          const SectionLabel('About'),
          const _AboutSection(),
        ],
      ),
    );
  }
}

TextStyle _style(double size, FontWeight weight, Color color,
        {double? height}) =>
    TextStyle(
      fontFamily: 'Roboto',
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color,
    );

/// The round icon and the title of a section, inside its panel.
class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.icon, required this.title, this.chip});

  final IconData icon;
  final String title;
  final Widget? chip;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: scheme.onPrimaryContainer),
        ),
        const SizedBox(width: VoxiSpacing.m),
        Expanded(
          child: Text(
            title,
            style: _style(15.5, FontWeight.w700, scheme.onSurface),
          ),
        ),
        if (chip != null) chip!,
      ],
    );
  }
}

Widget _note(BuildContext context, String text) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  return Text(
    text,
    style: _style(
      VoxiType.caption + 1,
      FontWeight.w400,
      scheme.onSurfaceVariant,
      height: 1.5,
    ),
  );
}

/// What each status means, in the settings' own words.
const List<(String, String, HonestStatus)> _features =
    <(String, String, HonestStatus)>[
  (
    'Browse a server',
    'Join a server and see its channel tree and who is online. Tried against '
        'one TeaSpeak server so far; not yet against a TeamSpeak 3 server.',
    HonestStatus.partiallyImplemented,
  ),
  ('Switch channels', 'Join the channel you choose.', HonestStatus.placeholder),
  ('Voice', 'Speak and listen.', HonestStatus.placeholder),
  (
    'Keep identities on the device',
    'Keep the same identity between launches, and import or export one.',
    HonestStatus.placeholder,
  ),
  (
    'Server passwords',
    'Join a server that needs a password.',
    HonestStatus.placeholder
  ),
  (
    'Icons and badge images',
    'Show the pictures a server keeps for groups, badges and channels.',
    HonestStatus.placeholder,
  ),
];

/// The identity of this launch, and how strong it is.
class _IdentitySection extends StatefulWidget {
  const _IdentitySection({required this.services});

  final AppServices services;

  @override
  State<_IdentitySection> createState() => _IdentitySectionState();
}

class _IdentitySectionState extends State<_IdentitySection> {
  late final TextEditingController _nickname = TextEditingController(
    text: widget.services.preferences
        .get('nickname', widget.services.defaultNickname),
  );
  bool _raising = false;

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  /// Raises the identity to the next level this version offers on request.
  Future<void> _raise() async {
    final IdentityStore identities = widget.services.identities;
    final int next = identities.securityLevel < 8 ? 8 : 16;
    setState(() => _raising = true);
    try {
      await identities.improveTo(next);
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The identity could not be raised.')),
      );
    } finally {
      if (mounted) setState(() => _raising = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final IdentityStore identities = widget.services.identities;
    final int level = identities.securityLevel;
    final String? uid = identities.current?.uid();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _SectionHead(
            icon: Icons.key_rounded,
            title: 'Identity',
            chip: StatusChip(status: HonestStatus.partiallyImplemented),
          ),
          const SizedBox(height: VoxiSpacing.m),
          _note(
            context,
            'An identity is the key a server knows you by. It is created on '
            'this device and goes only to the servers you connect to.',
          ),
          const SizedBox(height: VoxiSpacing.l),
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: level > 0
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$level',
                  style: _style(
                    VoxiType.section,
                    FontWeight.w700,
                    level > 0
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: VoxiSpacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Security level $level',
                      style: _style(
                          VoxiType.body + 1, FontWeight.w600, scheme.onSurface),
                    ),
                    const SizedBox(height: 2),
                    _note(
                      context,
                      level == 0
                          ? 'Freshly created. A server that asks for a stronger '
                              'identity is answered automatically: the app raises '
                              'this level and connects again.'
                          : 'Raised. Servers that ask for a level up to $level '
                              'accept this identity at once.',
                    ),
                  ],
                ),
              ),
              const SizedBox(width: VoxiSpacing.xs),
              if (_raising)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              else if (level < 16)
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding:
                        const EdgeInsets.symmetric(horizontal: VoxiSpacing.l),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _raise,
                  child: Text('Raise to ${level < 8 ? 8 : 16}'),
                )
              else
                const Tag('as strong as this version computes on request'),
            ],
          ),
          const SizedBox(height: VoxiSpacing.l),
          TextField(
            controller: _nickname,
            textInputAction: TextInputAction.done,
            onChanged: (String value) =>
                widget.services.preferences.set('nickname', value.trim()),
            decoration: const InputDecoration(
              labelText: 'Default nickname',
              helperText:
                  'Used when you add a server. Each server keeps its own.',
            ),
          ),
          const SizedBox(height: VoxiSpacing.l),
          Text(
            'Identity ID',
            style: _style(
                VoxiType.caption, FontWeight.w700, scheme.onSurfaceVariant,
                height: 1.4),
          ),
          const SizedBox(height: VoxiSpacing.xs),
          Text(
            uid ??
                'Not created yet: it comes into being at the first connection.',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: VoxiType.caption,
              height: 1.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: VoxiSpacing.m),
          const Notice(
            text:
                'This identity lives in memory only: a new one is made at every '
                'launch. Keeping it on the device safely, and importing and '
                'exporting identities, come with the next milestone.',
          ),
        ],
      ),
    );
  }
}

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection({required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _SectionHead(icon: Icons.brightness_6_outlined, title: 'Theme'),
          const SizedBox(height: VoxiSpacing.l),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const <ButtonSegment<ThemeMode>>[
                ButtonSegment<ThemeMode>(
                    value: ThemeMode.system, label: Text('System')),
                ButtonSegment<ThemeMode>(
                    value: ThemeMode.dark, label: Text('Dark')),
                ButtonSegment<ThemeMode>(
                    value: ThemeMode.light, label: Text('Light')),
              ],
              selected: <ThemeMode>{services.themeMode},
              onSelectionChanged: (Set<ThemeMode> choice) =>
                  services.setThemeMode(choice.first),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiagnosticsSection extends StatelessWidget {
  const _DiagnosticsSection({required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool keep = services.sessions.keepLog;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _SectionHead(
            icon: Icons.troubleshoot_outlined,
            title: 'Connection log',
          ),
          const SizedBox(height: VoxiSpacing.m),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _note(
                  context,
                  'Keeps the names of the rows a server sends while the app is '
                  'connected. That can show who is online, so the log stays on '
                  'this device and is gone when the app closes.',
                ),
              ),
              const SizedBox(width: VoxiSpacing.m),
              Switch(
                  value: keep,
                  onChanged: (bool value) => services.sessions.keepLog = value),
            ],
          ),
          const SizedBox(height: VoxiSpacing.xs),
          Text(
            keep
                ? 'The log is in the workspace, under its menu, while connected.'
                : 'The log is off.',
            style:
                _style(VoxiType.caption + 1, FontWeight.w600, scheme.primary),
          ),
        ],
      ),
    );
  }
}

class _AboutSection extends StatelessWidget {
  const _AboutSection();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Panel(
      padding: const EdgeInsets.all(VoxiSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'voxi',
            style: _style(VoxiType.display, FontWeight.w700, scheme.onSurface,
                height: 1.1),
          ),
          const SizedBox(height: VoxiSpacing.xs),
          Text(
            'Version $_version · alpha of milestone M1',
            style: _style(
                VoxiType.caption + 1, FontWeight.w500, scheme.onSurfaceVariant),
          ),
          const SizedBox(height: VoxiSpacing.l),
          _note(
            context,
            'voxi is an independent, open-source Android voice client for '
            'existing TeamSpeak 3 and TeaSpeak servers. It is unofficial and '
            'unaffiliated: no TeamSpeak Systems code, branding or SDK, no '
            'mandatory backend, no telemetry.',
          ),
          const SizedBox(height: VoxiSpacing.s),
          Builder(
            builder: (BuildContext context) => SelectableText(
              'https://github.com/mackeos/voxi',
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: VoxiType.caption + 1,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: VoxiSpacing.xl),
          Text(
            'What is real in this version',
            style: _style(VoxiType.body + 1, FontWeight.w700, scheme.onSurface),
          ),
          const SizedBox(height: VoxiSpacing.xs),
          for (final (String name, String meaning, HonestStatus status)
              in _features)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: VoxiSpacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          name,
                          style: _style(
                              VoxiType.body, FontWeight.w600, scheme.onSurface),
                        ),
                      ),
                      StatusChip(status: status),
                    ],
                  ),
                  const SizedBox(height: 2),
                  _note(context, meaning),
                ],
              ),
            ),
          const SizedBox(height: VoxiSpacing.l),
          const Divider(),
          const SizedBox(height: VoxiSpacing.s),
          const StatusLegend(),
        ],
      ),
    );
  }
}
