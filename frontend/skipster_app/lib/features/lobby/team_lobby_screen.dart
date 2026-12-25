import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../core/app_exception.dart';
import '../../core/providers.dart';
import '../../core/session_store.dart';
import '../../models/models.dart';
import '../../shared/snack.dart';
import '../../shared/widgets/neon_button.dart';
import '../../shared/widgets/neon_plate.dart';
import '../../shared/widgets/responsive_body.dart';
import '../../shared/widgets/room_scaffold.dart';
import '../../shared/widgets/vinyl_disc.dart';
import '../team/team_game_screen.dart';
import '../../shared/widgets/motion.dart';

/// `/play/:roomCode`: lobby del Equipo; fuera de LOBBY delega en la vista de partida (Fase 4).
class TeamLobbyScreen extends StatelessWidget {
  const TeamLobbyScreen({super.key, required this.roomCode});

  final String roomCode;

  @override
  Widget build(BuildContext context) {
    final key = (SessionRole.team, roomCode);
    return RoomScaffold<TeamState>(
      roomKey: key,
      title: 'Sala $roomCode',
      builder: (context, state) => state.status == MatchStatus.lobby
          ? _TeamLobbyBody(roomKey: key, state: state)
          : Consumer(
              builder: (context, ref, _) => TeamGameScreen(
                state: state,
                send: ref.read(socketServiceProvider(key)).send,
                onExit: () {
                  unawaited(
                    ref
                        .read(sessionStoreProvider)
                        .clear(SessionRole.team, roomCode),
                  );
                  context.go('/');
                },
              ),
            ),
    );
  }
}

/// Lista de jugadores tal como la tiene el servidor, en el formato de `lobby:update_team`.
typedef _PlayerDraft = ({String name, List<String> playlistIds});

bool _sameName(String a, String b) => a.toLowerCase() == b.toLowerCase();

class _TeamLobbyBody extends ConsumerWidget {
  const _TeamLobbyBody({required this.roomKey, required this.state});

  final RoomKey roomKey;
  final TeamState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = state.me;
    if (me == null) {
      return const Center(child: Text('Tu equipo ya no está en la sala'));
    }
    final service = ref.watch(socketServiceProvider(roomKey));
    final theme = Theme.of(context);
    return ResponsiveBody(
      children: [
        Row(
          children: [
            Expanded(
              child: _NameField(
                key: const Key('team-name'),
                name: me.name,
                label: 'Nombre del equipo',
                style: theme.textTheme.headlineSmall,
                onRename: (name) =>
                    service.send('lobby:rename_team', {'teamName': name}),
              ),
            ),
            const SizedBox(width: 8),
            NeonReadyBadge(ready: me.isReady, pendingLabel: 'Preparando'),
          ],
        ),
        const SizedBox(height: 12),
        TeamPlayersEditor(
          players: me.players,
          // Se reconstruye desde el último estado al enviar: un import lento (hasta 60 s)
          // no debe revivir jugadores o playlists borrados mientras tanto.
          latest: () => switch (ref.read(roomStateProvider(roomKey)).value) {
            TeamState(:final me?) => me.players,
            _ => me.players,
          },
          send: (players) =>
              service.send('lobby:update_team', {'players': players}),
        ),
        const SizedBox(height: 16),
        NeonButton(
          icon: me.isReady ? Icons.undo : Icons.check,
          label: me.isReady ? 'Quitar "Listo"' : 'Estoy listo',
          color: me.isReady ? Brand.punkMagenta : Brand.neonYellow,
          pulse: !me.isReady && me.players.isNotEmpty,
          chevrons: !me.isReady,
          onPressed: () =>
              service.send('lobby:toggle_ready', {'isReady': !me.isReady}),
        ),
        const SizedBox(height: 24),
        Text('Equipos en la sala', style: theme.textTheme.titleMedium),
        for (final (i, t) in state.teams.indexed)
          PopIn(
            key: ValueKey('pop-${t.teamId}'),
            delay: PopIn.stagger(i),
            child: Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Brand.surface,
                borderRadius: BorderRadius.circular(Brand.radiusM),
                border: Border.all(
                  color: t.teamId == state.myTeamId
                      ? Brand.punkMagenta
                      : Brand.border,
                ),
              ),
              child: Row(
                children: [
                  NeonAvatar(name: t.name, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t.teamId == state.myTeamId ? '${t.name} (tú)' : t.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  NeonReadyBadge(ready: t.isReady),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Jugadores y playlists de un equipo, en el formato de `lobby:update_team` / `host:update_team`.
/// Lo usan el lobby del equipo y la consola del host (playlists en plena partida).
class TeamPlayersEditor extends StatelessWidget {
  const TeamPlayersEditor({
    super.key,
    required this.players,
    required this.latest,
    required this.send,
  });

  final List<PlayerInfo> players;

  /// Jugadores según el último estado del servidor (se lee al enviar).
  final List<PlayerInfo> Function() latest;
  final Future<void> Function(List<Map<String, Object>> players) send;

  @override
  Widget build(BuildContext context) {
    final drafts = [
      for (final p in players) (name: p.name, playlistIds: p.playlistIds),
    ];

    Future<void> mutate(
      List<_PlayerDraft> Function(List<_PlayerDraft> current) f,
    ) => send([
      for (final p in f([
        for (final p in latest()) (name: p.name, playlistIds: p.playlistIds),
      ]))
        {'name': p.name, 'playlistIds': p.playlistIds},
    ]);

    List<_PlayerDraft> editPlayer(
      List<_PlayerDraft> all,
      String name,
      List<String> Function(List<String> ids) edit,
    ) => [
      for (final p in all)
        if (p.name == name)
          (name: p.name, playlistIds: edit(p.playlistIds))
        else
          p,
    ];

    return Consumer(
      builder: (context, ref, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Jugadores', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (players.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Agrega a cada integrante y pega el link de su playlist pública de Spotify.',
              ),
            ),
          for (var i = 0; i < drafts.length; i++)
            FxEnter(
              key: ValueKey('enter-${players[i].playerId}'),
              index: i,
              dx: i.isEven ? -0.1 : 0.1,
              child: _PlayerCard(
                key: ValueKey(players[i].playerId),
                player: drafts[i],
                onRename: (name) => mutate((all) {
                  final old = drafts[i].name;
                  if (name == old) return all;
                  if (all.any(
                    (p) => p.name != old && _sameName(p.name, name),
                  )) {
                    throw const AppException(
                      'NAME_TAKEN',
                      'Ya hay un jugador con ese nombre',
                    );
                  }
                  return [
                    for (final p in all)
                      if (p.name == old)
                        (name: name, playlistIds: p.playlistIds)
                      else
                        p,
                  ];
                }),
                onRemovePlayer: () => guarded(
                  context,
                  () => mutate(
                    (all) => [
                      for (final p in all)
                        if (p.name != drafts[i].name) p,
                    ],
                  ),
                ),
                onRemovePlaylist: (id) => guarded(
                  context,
                  () => mutate(
                    (all) => editPlayer(
                      all,
                      drafts[i].name,
                      (ids) => [
                        for (final p in ids)
                          if (p != id) p,
                      ],
                    ),
                  ),
                ),
                onAddPlaylist: (id) => mutate(
                  (all) => editPlayer(
                    all,
                    drafts[i].name,
                    (ids) => ids.contains(id) ? ids : [...ids, id],
                  ),
                ),
              ),
            ),
          _AddPlayerRow(
            onAdd: (url) async {
              final summary = await ref
                  .read(apiClientProvider)
                  .importPlaylist(url);
              if (summary.totalTracks == 0) {
                throw AppException(
                  'EMPTY_PLAYLIST',
                  '"${summary.name}" no tiene canciones',
                );
              }
              await mutate((all) {
                if (all.any((p) => p.playlistIds.contains(summary.id))) {
                  throw const AppException(
                    'DUPLICATE_PLAYLIST',
                    'Esa playlist ya está agregada',
                  );
                }
                // ponytail: nombre = owner de Spotify; si choca se numera. Luego es editable.
                final owner = summary.owner?.trim() ?? '';
                final base =
                    (owner.isEmpty ? 'Jugador ${all.length + 1}' : owner)
                        .characters
                        .take(40)
                        .toString();
                var name = base;
                for (var n = 2; all.any((p) => _sameName(p.name, name)); n++) {
                  final suffix = ' $n';
                  // El servidor limita el nombre a 40 caracteres.
                  name = '${base.characters.take(40 - suffix.length)}$suffix';
                }
                return [
                  ...all,
                  (name: name, playlistIds: [summary.id]),
                ];
              });
            },
          ),
          const SizedBox(height: 8),
          _PlayerSearch(
            onPick: (p) => mutate((all) {
              if (all.any((x) => _sameName(x.name, p.name))) {
                throw const AppException(
                  'NAME_TAKEN',
                  'Ese jugador ya está en tu equipo',
                );
              }
              return [
                ...all,
                (
                  name: p.name.characters.take(40).toString(),
                  playlistIds: [
                    for (final l in p.playlists.take(10)) l.id,
                  ], // el servidor admite máx. 10 por jugador
                ),
              ];
            }),
          ),
        ],
      ),
    );
  }
}

class _PlayerCard extends ConsumerWidget {
  const _PlayerCard({
    super.key,
    required this.player,
    required this.onRename,
    required this.onRemovePlayer,
    required this.onRemovePlaylist,
    required this.onAddPlaylist,
  });

  final _PlayerDraft player;
  final Future<void> Function(String name) onRename;
  final VoidCallback onRemovePlayer;
  final void Function(String id) onRemovePlaylist;
  final Future<void> Function(String id) onAddPlaylist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(Brand.radiusM),
        border: Border.all(color: Brand.electricCyan.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Franja de casete: etiqueta de colores y carretes.
          Container(
            height: 6,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(Brand.radiusM - 1),
              ),
              gradient: LinearGradient(
                colors: [
                  Brand.neonYellow,
                  Brand.punkMagenta,
                  Brand.electricCyan,
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const VinylDisc(size: 28, spinning: true),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NameField(
                        name: player.name,
                        label: 'Nombre del jugador',
                        onRename: onRename,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Quitar jugador',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: onRemovePlayer,
                    ),
                  ],
                ),
                for (final id in player.playlistIds)
                  _PlaylistTile(id: id, onRemove: () => onRemovePlaylist(id)),
                const SizedBox(height: 8),
                _AddPlaylistRow(
                  onAdd: (url) async {
                    final summary = await ref
                        .read(apiClientProvider)
                        .importPlaylist(url);
                    if (summary.totalTracks == 0) {
                      throw AppException(
                        'EMPTY_PLAYLIST',
                        '"${summary.name}" no tiene canciones',
                      );
                    }
                    if (player.playlistIds.contains(summary.id)) {
                      throw const AppException(
                        'DUPLICATE_PLAYLIST',
                        'Esa playlist ya está agregada',
                      );
                    }
                    await onAddPlaylist(summary.id);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaylistTile extends ConsumerWidget {
  const _PlaylistTile({required this.id, required this.onRemove});

  final String id;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(playlistSummaryProvider(id));
    final (title, subtitle) = switch (summary) {
      AsyncData(:final value) => (value.name, '${value.totalTracks} canciones'),
      AsyncError() => ('Playlist $id', 'No se pudo cargar el resumen'),
      _ => ('Playlist…', 'Cargando'),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Brand.canvas,
          borderRadius: BorderRadius.circular(Brand.radiusS),
          border: Border.all(color: Brand.border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.library_music,
                    size: 20,
                    color: Brand.neonYellow,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: Brand.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (summary is AsyncError)
                    IconButton(
                      tooltip: 'Reintentar',
                      icon: const Icon(Icons.refresh),
                      onPressed: () =>
                          ref.invalidate(playlistSummaryProvider(id)),
                    ),
                  IconButton(
                    tooltip: 'Quitar playlist',
                    icon: const Icon(Icons.close),
                    onPressed: onRemove,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Campo + botón con estado de ocupado. [onSubmit] lanza para mostrar el error como SnackBar.
class _InputRow extends StatefulWidget {
  const _InputRow({
    required this.label,
    required this.button,
    required this.onSubmit,
  });

  final String label;
  final String button;
  final Future<void> Function(String value) onSubmit;

  @override
  State<_InputRow> createState() => _InputRowState();
}

class _InputRowState extends State<_InputRow> {
  final _controller = TextEditingController();
  var _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    setState(() => _busy = true);
    final ok = await guarded(context, () => widget.onSubmit(value));
    if (!mounted) return;
    if (ok) _controller.clear();
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            buildCounter: (
              _, {
              required currentLength,
              required isFocused,
              maxLength,
            }) => null,
            decoration: InputDecoration(labelText: widget.label, isDense: true),
            onSubmitted: (_) => _busy ? null : _submit(),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 48,
          child: FilledButton.tonal(
            onPressed: _busy ? null : _submit,
            style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
            child: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.button),
          ),
        ),
      ],
    );
  }
}

class _AddPlayerRow extends StatelessWidget {
  const _AddPlayerRow({required this.onAdd});

  final Future<void> Function(String url) onAdd;

  @override
  Widget build(BuildContext context) => _InputRow(
    label: 'Link de la playlist del nuevo jugador',
    button: 'Agregar',
    onSubmit: onAdd,
  );
}

/// Nombre editable (equipo o jugador); se confirma con Enter o al perder el foco.
class _NameField extends StatefulWidget {
  const _NameField({
    super.key,
    required this.name,
    required this.label,
    required this.onRename,
    this.style,
  });

  final String name;
  final String label;
  final Future<void> Function(String name) onRename;
  final TextStyle? style;

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final _controller = TextEditingController(text: widget.name);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) unawaited(_commit());
    });
  }

  @override
  void didUpdateWidget(_NameField old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name && !_focus.hasFocus) {
      _controller.text = widget.name;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Enter y la pérdida de foco que le sigue llaman ambos a _commit: se envía una sola vez.
  bool _pending = false;

  Future<void> _commit() async {
    final value = _controller.text.trim();
    if (_pending || !mounted || value == widget.name) return;
    if (value.isEmpty) {
      _controller.text = widget.name;
      return;
    }
    _pending = true;
    try {
      final ok = await guarded(context, () => widget.onRename(value));
      if (!ok && mounted) _controller.text = widget.name;
    } finally {
      _pending = false;
    }
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    focusNode: _focus,
    maxLength: 40,
    style: widget.style ?? Theme.of(context).textTheme.titleMedium,
    buildCounter: (
      _, {
      required currentLength,
      required isFocused,
      maxLength,
    }) => null,
    decoration: InputDecoration(labelText: widget.label, isDense: true),
    onSubmitted: (_) => _commit(),
  );
}

class _AddPlaylistRow extends StatelessWidget {
  const _AddPlaylistRow({required this.onAdd});

  final Future<void> Function(String url) onAdd;

  @override
  Widget build(BuildContext context) => _InputRow(
    label: 'Pega el link de su playlist de Spotify',
    button: 'Importar',
    onSubmit: onAdd,
  );
}

/// Buscador de jugadores registrados: mín. 3 caracteres, debounce ~400 ms.
class _PlayerSearch extends ConsumerStatefulWidget {
  const _PlayerSearch({required this.onPick});

  final Future<void> Function(RegisteredPlayer player) onPick;

  @override
  ConsumerState<_PlayerSearch> createState() => _PlayerSearchState();
}

class _PlayerSearchState extends ConsumerState<_PlayerSearch> {
  final _controller = TextEditingController();
  Timer? _debounce;
  var _seq = 0; // descarta respuestas viejas
  var _loading = false;
  String? _error;
  List<RegisteredPlayer> _results = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    final q = text.trim();
    final seq = ++_seq;
    if (q.length < 3 || q.contains(RegExp(r'[%_\\]'))) {
      setState(() {
        _results = const [];
        _loading = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      setState(() => _loading = true);
      try {
        final found = await ref.read(apiClientProvider).searchPlayers(q);
        if (!mounted || seq != _seq) return;
        setState(() {
          _results = found;
          _error = null;
          _loading = false;
        });
      } on AppException catch (e) {
        if (!mounted || seq != _seq) return;
        setState(() {
          _results = const [];
          _error = e.message;
          _loading = false;
        });
      }
    });
  }

  Future<void> _pick(RegisteredPlayer p) async {
    final ok = await guarded(context, () => widget.onPick(p));
    if (!ok || !mounted) return;
    _seq++;
    _controller.clear();
    setState(() => _results = const []);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = _controller.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          onChanged: _onChanged,
          decoration: InputDecoration(
            labelText: 'Buscar jugador registrado',
            isDense: true,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _loading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          )
        else if (q.length >= 3 && !_loading && _results.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Sin resultados',
              style: TextStyle(color: Brand.textSecondary),
            ),
          ),
        for (final p in _results)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Material(
              color: Brand.canvas,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Brand.radiusS),
                side: const BorderSide(color: Brand.border),
              ),
              child: ListTile(
                dense: true,
                leading: const Icon(
                  Icons.person_add_alt_1,
                  color: Brand.electricCyan,
                ),
                title: Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${p.playlists.length} playlists',
                  style: const TextStyle(color: Brand.textSecondary),
                ),
                onTap: () => _pick(p),
              ),
            ),
          ),
      ],
    );
  }
}
