import 'package:flutter/material.dart';

import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../domain/badges.dart';
import '../../domain/server_tree.dart';
import 'channel_tree_view.dart';

/// What the server says about a channel, in a sheet.
Future<void> showChannelDetails(BuildContext context, ChannelNode node) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) => _ChannelSheet(node: node),
  );
}

/// What the server says about a user, in a sheet.
Future<void> showUserDetails(BuildContext context, UserEntry user) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext context) => _UserSheet(user: user),
  );
}

Widget _sheet(List<Widget> children) => ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
        VoxiSpacing.l,
        0,
        VoxiSpacing.l,
        VoxiSpacing.xl,
      ),
      children: children,
    );

Widget _fieldLabel(String text) => Padding(
      padding:
          const EdgeInsets.only(top: VoxiSpacing.l, bottom: VoxiSpacing.xs),
      child: SectionLabel(text),
    );

Widget _text(BuildContext context, String text,
    {FontWeight weight = FontWeight.w400}) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  return Text(
    text,
    style: TextStyle(
      fontFamily: 'Roboto',
      fontSize: VoxiType.body + 0.5,
      height: 1.5,
      fontWeight: weight,
      color: scheme.onSurface,
    ),
  );
}

class _ChannelSheet extends StatelessWidget {
  const _ChannelSheet({required this.node});

  final ChannelNode node;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<Widget> facts = <Widget>[
      Tag(typeName(node.type),
          emphasized: true,
          color: scheme.primaryContainer,
          onColor: scheme.onPrimaryContainer),
      if (node.isDefault)
        const Tag('Default channel', icon: Icons.home_rounded),
      if (node.hasPassword) const Tag('Password', icon: Icons.key_rounded),
      if (node.neededTalkPower > 0) Tag('Talk power ${node.neededTalkPower}'),
      if (node.iconId != 0) const Tag('Custom icon'),
    ];
    return _sheet(<Widget>[
      Row(
        children: <Widget>[
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                switch (node.type) {
                  ChannelType.permanent => Icons.push_pin_rounded,
                  ChannelType.semiPermanent => Icons.push_pin_outlined,
                  ChannelType.temporary => Icons.history_toggle_off_rounded,
                  ChannelType.unknown => Icons.help_outline_rounded,
                },
                size: 22,
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(width: VoxiSpacing.m),
          Expanded(
            child: Text(
              node.name,
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: VoxiType.section + 2,
                fontWeight: FontWeight.w700,
                height: 1.25,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: VoxiSpacing.m),
      Wrap(spacing: 6, runSpacing: 6, children: facts),
      if (node.topic.isNotEmpty) ...<Widget>[
        _fieldLabel('Topic'),
        _text(context, node.topic),
      ],
      if ((node.description ?? '').isNotEmpty) ...<Widget>[
        _fieldLabel('Description'),
        _text(context, node.description!),
      ],
      _fieldLabel('People'),
      _text(
        context,
        node.userLimit == null
            ? '${node.users.length} in this channel'
            : '${node.users.length} of ${node.userLimit} in this channel',
      ),
      for (final UserEntry user in node.users) ...<Widget>[
        const SizedBox(height: VoxiSpacing.s),
        _PersonRow(user: user),
      ],
      const SizedBox(height: VoxiSpacing.xl),
      const Notice(
        kind: NoticeKind.live,
        text: 'This view is read-only. Switching channels arrives with the '
            'next milestone, and voice with the one after it.',
      ),
    ]);
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.user});

  final UserEntry user;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        UserAvatar(
            name: user.name,
            isSelf: user.isSelf,
            talking: user.talking,
            size: 32),
        const SizedBox(width: VoxiSpacing.s + 2),
        Expanded(
          child: Text(
            user.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Roboto',
              fontSize: VoxiType.body,
              fontWeight: FontWeight.w500,
              color: scheme.onSurface,
            ),
          ),
        ),
        for (final (IconData icon, String label, Color color)
            in userStates(user, scheme))
          Padding(
            padding: const EdgeInsets.only(left: VoxiSpacing.xs),
            child: Icon(icon, size: 16, color: color, semanticLabel: label),
          ),
      ],
    );
  }
}

class _UserSheet extends StatelessWidget {
  const _UserSheet({required this.user});

  final UserEntry user;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<(IconData, String, Color)> states = userStates(user, scheme);
    final String flag = flagEmoji(user.country);
    final List<Widget> tags = <Widget>[
      if (user.country.isNotEmpty)
        Tag(
          flag.isEmpty
              ? user.country.toUpperCase()
              : '$flag ${user.country.toUpperCase()}',
          emphasized: true,
          color: scheme.primaryContainer,
          onColor: scheme.onPrimaryContainer,
        ),
      if (user.channelGroup.isNotEmpty)
        Tag(
          'Channel group: ${user.channelGroup}',
          color: scheme.tertiaryContainer,
          onColor: scheme.onTertiaryContainer,
        ),
      for (final String group in user.serverGroups) Tag(group),
      for (final ClientBadge badge in user.shownBadges)
        Tag(
          'Badge: ${badge.name}',
          icon: Icons.shield_rounded,
          color: scheme.secondaryContainer,
          onColor: scheme.onSecondaryContainer,
        ),
    ];
    return _sheet(<Widget>[
      Row(
        children: <Widget>[
          UserAvatar(name: user.name, isSelf: user.isSelf, size: 52),
          const SizedBox(width: VoxiSpacing.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  user.name,
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: VoxiType.section + 2,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                if (user.isSelf) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    'This is you',
                    style: TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: VoxiType.caption + 1,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: VoxiSpacing.m),
      if (tags.isEmpty)
        _text(context,
            'The server sent no group, badge or country for this client.')
      else
        Wrap(spacing: 6, runSpacing: 6, children: tags),
      if (user.talkPower > 0) ...<Widget>[
        _fieldLabel('Talk power'),
        _text(context, '${user.talkPower}'),
      ],
      if (states.isNotEmpty || user.idleMillis > 0) ...<Widget>[
        _fieldLabel('State'),
        for (final (IconData icon, String label, Color color) in states)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 16, color: color),
                const SizedBox(width: VoxiSpacing.s),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: VoxiType.body,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        if (user.idleMillis > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: _text(context, 'Idle for ${formatDuration(user.idleMillis)}',
                weight: FontWeight.w400),
          ),
      ],
      const SizedBox(height: VoxiSpacing.xl),
      const Notice(
        text: 'Group icons and badge images are pictures the server keeps and '
            'are not fetched in this version, so their names stand in.',
      ),
    ]);
  }
}
