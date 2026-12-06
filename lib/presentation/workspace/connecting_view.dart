import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ts3_protocol/ts3_protocol.dart' as ts;

import '../../app/services.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../persistence/schema.dart';
import '../../session/session_controller.dart';

/// What a connection goes through, while it is under way: the steps of the
/// protocol, the server's address, and the way to stop.
class ConnectingView extends StatelessWidget {
  const ConnectingView({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final SessionController sessions = services.sessions;
    final ServerProfile? profile = sessions.profile;

    return Scaffold(
      appBar: AppBar(title: const Text('Workspace')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            VoxiSpacing.xl,
            VoxiSpacing.l,
            VoxiSpacing.xl,
            VoxiSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: ListView(
                  children: <Widget>[
                    Text(
                      'Connecting to ${profile?.name ?? 'a server'}',
                      style: TextStyle(
                        fontFamily: 'Roboto',
                        fontSize: VoxiType.display,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        letterSpacing: -0.6,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: VoxiSpacing.s),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '${profile?.host}:${profile?.port}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Roboto',
                              fontSize: VoxiType.body + 1,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: VoxiSpacing.s),
                        _Elapsed(started: DateTime.now()),
                      ],
                    ),
                    const SizedBox(height: VoxiSpacing.xl),
                    _Steps(services: services),
                    const SizedBox(height: VoxiSpacing.xl),
                    const Notice(
                      text: 'While connected, the app only reads: it asks for '
                          'the channel list and for who is online, and sends '
                          'nothing else.',
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: sessions.disconnect,
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How long the attempt has been running, counted once a second.
class _Elapsed extends StatefulWidget {
  const _Elapsed({required this.started});

  final DateTime started;

  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  late final Timer _timer =
      Timer.periodic(const Duration(seconds: 1), (_) => _tick());

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int seconds = DateTime.now().difference(widget.started).inSeconds;
    return Text(
      seconds < 1 ? '' : '$seconds s',
      style: TextStyle(
        fontFamily: 'Roboto',
        fontSize: VoxiType.caption + 1,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// The steps of the protocol, with the one under way turning.
class _Steps extends StatelessWidget {
  const _Steps({required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final SessionController sessions = services.sessions;
    final ServerProfile? profile = sessions.profile;
    final ts.ConnectionState state =
        sessions.protocolState ?? ts.ConnectionState.idle;
    final bool improving = sessions.phase == SessionPhase.improvingIdentity;

    // How many steps are complete, and so which one is under way.
    final int reached = switch (state) {
      ts.ConnectionState.ready => _steps.length,
      ts.ConnectionState.closed || ts.ConnectionState.idle => 0,
      _ => state.index - 1,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var i = 0; i < _steps.length; i++)
          _StepRow(
            key: ValueKey<int>(i),
            index: i,
            title: _steps[i].$2,
            detail: switch (_steps[i].$1) {
              ts.ConnectionState.handshake => profile?.host,
              ts.ConnectionState.joining =>
                profile == null ? null : 'as ${profile.nickname}',
              _ => null,
            },
            state: improving || i > reached
                ? _StepState.waiting
                : (i < reached ? _StepState.done : _StepState.active),
            last: i == _steps.length - 1,
          ),
        if (improving) ...<Widget>[
          const SizedBox(height: VoxiSpacing.l),
          _IdentityProgress(services: services),
        ],
      ],
    );
  }

  /// The steps in the order the protocol goes through them.
  static const List<(ts.ConnectionState, String)> _steps =
      <(ts.ConnectionState, String)>[
    (ts.ConnectionState.handshake, 'Contacting the server'),
    (ts.ConnectionState.keyExchange, 'Securing the connection'),
    (ts.ConnectionState.joining, 'Joining the server'),
    (ts.ConnectionState.syncing, 'Loading the channel list'),
  ];
}

enum _StepState { waiting, active, done }

class _StepRow extends StatelessWidget {
  const _StepRow({
    super.key,
    required this.index,
    required this.title,
    required this.detail,
    required this.state,
    required this.last,
  });

  final int index;
  final String title;
  final String? detail;
  final _StepState state;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color ring =
        state == _StepState.waiting ? scheme.outline : scheme.primary;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: 36,
            child: Column(
              children: <Widget>[
                AnimatedContainer(
                  duration: VoxiMotion.quick,
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: state == _StepState.done
                        ? scheme.primary
                        : Colors.transparent,
                    border: Border.all(color: ring, width: 2),
                  ),
                  child: Center(
                    child: switch (state) {
                      _StepState.done => Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: scheme.onPrimary,
                        ),
                      _StepState.active => const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      _StepState.waiting => Text(
                          '${index + 1}',
                          style: TextStyle(
                            fontFamily: 'Roboto',
                            fontSize: VoxiType.caption,
                            fontWeight: FontWeight.w700,
                            color: scheme.outline,
                          ),
                        ),
                    },
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin:
                          const EdgeInsets.symmetric(vertical: VoxiSpacing.xs),
                      color: state == _StepState.done
                          ? scheme.primary.withAlpha(110)
                          : scheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: VoxiSpacing.m),
          Expanded(
            child: Padding(
              padding:
                  EdgeInsets.only(top: 4, bottom: last ? 0 : VoxiSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 15.5,
                      fontWeight: state == _StepState.waiting
                          ? FontWeight.w500
                          : FontWeight.w700,
                      height: 1.3,
                      color: state == _StepState.waiting
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                    ),
                  ),
                  if (detail != null) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      detail!,
                      style: TextStyle(
                        fontFamily: 'Roboto',
                        fontSize: VoxiType.caption + 1,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How far the raising of the identity is, while a server asks for a
/// stronger one.
class _IdentityProgress extends StatelessWidget {
  const _IdentityProgress({required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final SessionController sessions = services.sessions;
    final int? target = sessions.identityTarget;
    final int? reached = sessions.identityReached;
    final TextStyle caption = TextStyle(
      fontFamily: 'Roboto',
      fontSize: VoxiType.caption + 1,
      height: 1.5,
      color: scheme.onSurfaceVariant,
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'A stronger identity is needed',
            style: TextStyle(
              fontFamily: 'Roboto',
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: VoxiSpacing.xs),
          Text(
            'This server asks for an identity of a higher security level than '
            'the app has. The app raises its identity and tries again.',
            style: caption,
          ),
          const SizedBox(height: VoxiSpacing.m),
          ClipRRect(
            borderRadius: BorderRadius.circular(VoxiRadii.pill),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: target == null || reached == null || target == 0
                  ? null
                  : reached / target,
            ),
          ),
          if (target != null && reached != null) ...<Widget>[
            const SizedBox(height: VoxiSpacing.xs),
            Text('Security level $reached of $target', style: caption),
          ],
        ],
      ),
    );
  }
}
