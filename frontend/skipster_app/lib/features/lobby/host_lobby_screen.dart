import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../core/config.dart';
import '../../core/providers.dart';
import '../../core/session_store.dart';
import '../home/settings_editor.dart' show StepperRow;
import '../../models/models.dart';
import '../../shared/snack.dart';
import '../../shared/widgets/neon_button.dart';
import '../../shared/widgets/neon_plate.dart';
import '../../shared/widgets/responsive_body.dart';
import '../../shared/widgets/room_scaffold.dart';
import '../../shared/widgets/vinyl_disc.dart';
import '../host/host_game_screen.dart';
import '../../shared/widgets/motion.dart';

/// `/host/:roomCode`: lobby del Host; fuera de LOBBY delega en la consola (Fase 4).
class HostLobbyScreen extends StatelessWidget {
  const HostLobbyScreen({super.key, required this.roomCode});

  final String roomCode;

  @override
  Widget build(BuildContext context) {
    final key = (SessionRole.host, roomCode);
    return RoomScaffold<HostState>(
      roomKey: key,
      title: 'Sala $roomCode',
      builder: (context, state) => state.status == MatchStatus.lobby
          ? _HostLobbyBody(roomKey: key, state: state)
          : Consumer(
              builder: (context, ref, _) => HostGameScreen(
                state: state,
                send: ref.read(socketServiceProvider(key)).send,
                onExit: () {
                  unawaited(
                    ref
                        .read(sessionStoreProvider)
                        .clear(SessionRole.host, roomCode),
                  );
                  context.go('/');
                },
              ),
            ),
    );
  }
}

class _HostLobbyBody extends ConsumerWidget {
  const _HostLobbyBody({required this.roomKey, required this.state});

  final RoomKey roomKey;
  final HostState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(socketServiceProvider(roomKey));
    final theme = Theme.of(context);
    final invite = AppConfig.inviteUrl(state.roomCode);
    final canStart =
        state.teams.length >= 2 && state.teams.every((t) => t.isReady);

    return ResponsiveBody(
      children: [
        NeonPlate(caption: 'Código de sala', value: state.roomCode),
        const SizedBox(height: 12),
        FxEnter(
          index: 1,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Brand.surface,
              borderRadius: BorderRadius.circular(Brand.radiusM),
              border: Border.all(color: Brand.border),
            ),
            child: Column(
              children: [
                SelectableText(
                  invite,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Brand.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.copy),
                  label: const Text('Copiar link de invitación'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: invite));
                    if (context.mounted) {
                      showMessage(context, 'Link copiado');
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Icon(Icons.groups, color: Brand.punkMagenta),
            const SizedBox(width: 8),
            Text(
              'Equipos (${state.teams.length})',
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (state.teams.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              children: [
                VinylDisc(size: 56, spinning: true),
                SizedBox(height: 12),
                Text(
                  'Esperando equipos… comparte el link de invitación.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        for (final (i, team) in state.teams.indexed)
          PopIn(
            key: ValueKey('pop-${team.teamId}'),
            delay: PopIn.stagger(i),
            child: _TeamTile(
              team: team,
              onKick: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Sacar a ${team.name}?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancelar'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(96, 44),
                        ),
                        child: const Text('Sacar'),
                      ),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  await guarded(
                    context,
                    () =>
                        service.send('host:kick_team', {'teamId': team.teamId}),
                  );
                }
              },
            ),
          ),
        const SizedBox(height: 16),
        Text('Ajustes', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        StepperRow(
          label: 'Segundos por turno',
          value: state.settings.turnTimerSeconds,
          min: 10,
          max: 300,
          step: 5,
          onChanged: (v) => guarded(context, () => service.updateTurnTimer(v)),
        ),
        _SettingsChips(settings: state.settings),
        const SizedBox(height: 24),
        NeonButton(
          label: 'Iniciar partida',
          icon: Icons.play_arrow,
          color: Brand.neonYellow,
          pulse: canStart,
          onPressed: canStart ? () => service.send('game:start') : null,
        ),
        if (!canStart)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Se necesitan al menos 2 equipos y que todos estén listos.',
              textAlign: TextAlign.center,
            ),
          ),
        const SizedBox(height: 16),
        TextButton.icon(
          icon: const Icon(Icons.cancel_outlined),
          label: const Text('Cancelar sala'),
          style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('¿Cancelar la sala?'),
                content: const Text(
                  'Se cerrará para todos los equipos y no se podrá recuperar.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Volver'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(96, 44),
                    ),
                    child: const Text('Cancelar sala'),
                  ),
                ],
              ),
            );
            if (ok != true || !context.mounted) return;
            final store = ref.read(sessionStoreProvider);
            final router = GoRouter.of(context);
            final done = await guarded(context, service.cancelRoom);
            if (!done) return;
            await store.clear(SessionRole.host, state.roomCode);
            router.go('/');
          },
        ),
      ],
    );
  }
}

class _TeamTile extends StatelessWidget {
  const _TeamTile({required this.team, required this.onKick});

  final TeamInfo team;
  final VoidCallback onKick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = team.connected ? Brand.electricCyan : Brand.textDisabled;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(Brand.radiusM),
        border: Border.all(
          color: team.isReady ? Brand.neonYellow : Brand.border,
          width: team.isReady ? Brand.neonBorderWidth : Brand.borderWidth,
        ),
      ),
      child: Row(
        children: [
          NeonAvatar(name: team.name, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  team.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  '${team.players.length} jugadores · '
                  '${team.players.fold<int>(0, (n, p) => n + p.playlistIds.length)} playlists'
                  '${team.connected ? '' : ' · desconectado'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Brand.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                NeonReadyBadge(ready: team.isReady),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sacar equipo',
            icon: const Icon(Icons.person_remove_outlined),
            onPressed: onKick,
          ),
        ],
      ),
    );
  }
}

class _SettingsChips extends StatelessWidget {
  const _SettingsChips({required this.settings});

  final RoomSettings settings;

  @override
  Widget build(BuildContext context) {
    final s = settings;
    final items = [
      '${s.targetTimelineLength} cartas para ganar',
      '${s.initialCards} cartas iniciales',
      'Sí +${s.pointsExact}',
      'Parcial +${s.pointsPartial}',
      'Skip ${s.pointsSkipPenalty}',
      'Bono +${s.pointsBonusWin} / ${s.pointsBonusFail}',
      'Robo +${s.pointsStealWin} / ${s.pointsStealFail}',
      if (s.bonusOnPartial) 'Bono también con Parcial',
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (n, i) in items.indexed)
          FxEnter(
            index: n,
            child: NeonTag(
              i,
              color: n.isEven ? Brand.electricCyan : Brand.punkMagenta,
            ),
          ),
      ],
    );
  }
}
