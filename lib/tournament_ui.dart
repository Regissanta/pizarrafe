import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'local_backup.dart';
import 'tournament.dart';

const _tournamentBackground = Color(0xFF0B1020);
const _tournamentSurface = Color(0xFF151D31);
const _tournamentMuted = Color(0xFF8C9AB5);
const _tournamentOrange = Color(0xFFFF8A3D);
const _tournamentBlue = Color(0xFF54B6FF);

class TournamentModule extends StatefulWidget {
  const TournamentModule({super.key, required this.onExit});

  final VoidCallback onExit;

  @override
  State<TournamentModule> createState() => _TournamentModuleState();
}

class _TournamentModuleState extends State<TournamentModule> {
  final _repository = TournamentRepository();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  List<Tournament> _tournaments = [];
  String? _selectedTournamentId;
  bool _loading = true;
  String? _loadError;

  Tournament? get _selectedTournament {
    for (final tournament in _tournaments) {
      if (tournament.id == _selectedTournamentId) return tournament;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final tournaments = await _repository.load();
      if (!mounted) return;
      setState(() {
        _tournaments = tournaments;
        _loading = false;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = '$error';
      });
    }
  }

  Future<void> _persist() async {
    try {
      await _repository.save(_tournaments);
      if (!mounted) return;
      setState(() => _tournaments = [..._tournaments]);
    } catch (error) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('No se pudo guardar el torneo: $error')),
      );
      rethrow;
    }
  }

  Future<void> _createTournament() async {
    final setup = await showDialog<_TournamentSetup>(
      context: context,
      builder: (context) => const _TournamentSetupDialog(),
    );
    if (setup == null) return;
    final tournament = Tournament(
      id: _newTournamentUiId(),
      name: setup.name,
      rosterLimit: setup.rosterLimit,
      gamesPerTeam: setup.gamesPerTeam,
      playoffTeams: setup.playoffTeams,
      playoffBestOf: setup.playoffBestOf,
      finalBestOf: setup.finalBestOf,
      targetPoints: 21,
      mode: 'time',
      durationSeconds: setup.periodMinutes * 60,
      periodCount: setup.periodCount,
      periodMinutes: setup.periodMinutes,
      playerFoulLimit: setup.playerFoulLimit,
      teamFoulLimit: setup.teamFoulLimit,
      overtimeMinutes: setup.overtimeMinutes,
      teams: List.generate(
        setup.teamCount,
        (index) => TournamentTeam(
          id: _newTournamentUiId(),
          name: 'Equipo ${index + 1}',
        ),
      ),
    );
    setState(() {
      _tournaments = [..._tournaments, tournament];
      _selectedTournamentId = tournament.id;
    });
    await _persist();
  }

  Future<void> _deleteTournament(Tournament tournament) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Eliminar torneo'),
            content: Text(
              'Se eliminarán ${tournament.name}, sus partidos y estadísticas. '
              'Los datos de la liga no cambiarán.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Eliminar'),
              ),
            ],
          ),
    );
    if (confirmed != true) return;
    setState(() {
      _tournaments.removeWhere((item) => item.id == tournament.id);
    });
    await _persist();
  }

  Future<void> _exportTournaments() async {
    if (_tournaments.isEmpty) {
      _messengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('Todavía no hay torneos para respaldar.')),
      );
      return;
    }
    final content = LocalBackup.encode(
      type: 'tournaments',
      records: _tournaments.map((tournament) => tournament.toJson()).toList(),
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(content),
            mimeType: 'application/json',
            name: 'pizarralocal-torneos.json',
          ),
        ],
        text: 'Respaldo de torneos de PizarraFe',
      ),
    );
  }

  Future<void> _importTournaments() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final bytes = result.files.single.bytes;
    if (bytes == null) {
      _messengerKey.currentState?.showSnackBar(
        const SnackBar(
          content: Text('No se pudo leer el archivo seleccionado.'),
        ),
      );
      return;
    }
    try {
      final imported =
          LocalBackup.decode(
            utf8.decode(bytes),
            expectedType: 'tournaments',
          ).map(Tournament.fromJson).toList();
      final merged = LocalBackup.mergeById(
        _tournaments,
        imported,
        (tournament) => tournament.id,
      );
      setState(() => _tournaments = merged);
      await _persist();
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Se importaron ${imported.length} torneos.')),
      );
    } on FormatException catch (error) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('El respaldo no es válido: ${error.message}')),
      );
    } catch (error) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('No se pudo importar el respaldo: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      ScaffoldMessenger(key: _messengerKey, child: _buildContent(context));

  Widget _buildContent(BuildContext context) {
    final tournament = _selectedTournament;
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Torneos'),
          leading: IconButton(
            tooltip: 'Volver a selección',
            onPressed: widget.onExit,
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, color: _tournamentOrange),
                const SizedBox(height: 12),
                Text('No se pudieron leer los torneos: $_loadError'),
                const SizedBox(height: 12),
                FilledButton(onPressed: _load, child: const Text('Reintentar')),
              ],
            ),
          ),
        ),
      );
    }
    if (tournament != null) {
      return TournamentWorkspace(
        tournament: tournament,
        onExit: () => setState(() => _selectedTournamentId = null),
        onChanged: _persist,
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Torneos'),
        leading: IconButton(
          tooltip: 'Volver a selección',
          onPressed: widget.onExit,
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Respaldos de torneos',
            onSelected: (value) {
              if (value == 'export') _exportTournaments();
              if (value == 'import') _importTournaments();
            },
            itemBuilder:
                (context) => const [
                  PopupMenuItem(
                    value: 'export',
                    child: Text('Exportar torneos'),
                  ),
                  PopupMenuItem(
                    value: 'import',
                    child: Text('Importar torneos'),
                  ),
                ],
          ),
        ],
      ),
      body:
          _tournaments.isEmpty
              ? _emptyState()
              : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Tus torneos',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  ..._tournaments.map(_tournamentCard),
                ],
              ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createTournament,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo torneo'),
        backgroundColor: _tournamentOrange,
        foregroundColor: _tournamentBackground,
      ),
    );
  }

  Widget _emptyState() => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.emoji_events_outlined,
            size: 56,
            color: _tournamentOrange,
          ),
          const SizedBox(height: 14),
          const Text(
            'Todavía no hay torneos',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            'Crea un torneo con sus propios equipos, plantillas, calendario y estadísticas.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _tournamentMuted),
          ),
          const SizedBox(height: 70),
        ],
      ),
    ),
  );

  Widget _tournamentCard(Tournament tournament) {
    final regularGames =
        tournament.games.where((game) => game.stage == 'regular').toList();
    final completed = regularGames.where((game) => game.finished).length;
    return Card(
      color: _tournamentSurface,
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: _tournamentBackground,
          child: Icon(Icons.emoji_events_outlined, color: _tournamentOrange),
        ),
        title: Text(tournament.name),
        subtitle: Text(
          '${tournament.teams.length} equipos · '
          '${tournament.rosterLimit} jugadores máx. · '
          '${regularGames.isEmpty ? 'Sin calendario' : '$completed/${regularGames.length} juegos regulares'}',
          style: const TextStyle(color: _tournamentMuted),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'delete') _deleteTournament(tournament);
          },
          itemBuilder:
              (context) => const [
                PopupMenuItem(value: 'delete', child: Text('Eliminar')),
              ],
        ),
        onTap: () => setState(() => _selectedTournamentId = tournament.id),
      ),
    );
  }
}

class TournamentWorkspace extends StatefulWidget {
  const TournamentWorkspace({
    super.key,
    required this.tournament,
    required this.onExit,
    required this.onChanged,
  });

  final Tournament tournament;
  final VoidCallback onExit;
  final Future<void> Function() onChanged;

  @override
  State<TournamentWorkspace> createState() => _TournamentWorkspaceState();
}

class _TournamentWorkspaceState extends State<TournamentWorkspace> {
  int _tab = 0;
  String _leaderStage = 'regular';
  String _leaderCategory = 'points';

  Tournament get tournament => widget.tournament;

  bool get _hasRegularSchedule =>
      tournament.games.any((game) => game.stage == 'regular');

  bool get _regularSeasonComplete =>
      _hasRegularSchedule &&
      tournament.games
          .where((game) => game.stage == 'regular')
          .every((game) => game.finished);

  String _teamNameForPlayer(String playerId) =>
      tournament.teams
          .firstWhere(
            (team) => team.players.any((player) => player.id == playerId),
          )
          .name;

  Future<void> _generateRegular() async {
    try {
      final fixtures = generateRegularFixtures(tournament);
      tournament.games.addAll(fixtures);
      await widget.onChanged();
      if (mounted) {
        setState(() => _tab = 1);
        _message('Calendario creado: ${fixtures.length} partidos.');
      }
    } catch (error) {
      _message('$error');
    }
  }

  Future<void> _generatePlayoffs() async {
    try {
      createTournamentPlayoffs(tournament);
      await widget.onChanged();
      if (mounted) {
        setState(() => _tab = 1);
        _message('Bracket de playoffs generado.');
      }
    } catch (error) {
      _message('$error');
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editTournamentName() async {
    final name = await showDialog<String>(
      context: context,
      builder:
          (context) => _TournamentNameDialog(
            title: 'Editar torneo',
            label: 'Nombre del torneo',
            initialName: tournament.name,
          ),
    );
    if (name == null) return;
    tournament.name = name;
    await widget.onChanged();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _overviewPage(),
      _schedulePage(),
      _leadersPage(),
      _playersPage(),
      _teamsPage(),
    ];
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver a torneos',
          onPressed: widget.onExit,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(
          tournament.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Editar nombre del torneo',
            onPressed: _editTournamentName,
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        backgroundColor: _tournamentSurface,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.leaderboard_outlined),
            selectedIcon: Icon(Icons.leaderboard),
            label: 'Posiciones',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Calendario',
          ),
          NavigationDestination(
            icon: Icon(Icons.emoji_events_outlined),
            selectedIcon: Icon(Icons.emoji_events),
            label: 'Líderes',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Jugadores',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Equipos',
          ),
        ],
      ),
    );
  }

  Widget _overviewPage() {
    final standings = tournamentStandings(tournament);
    final champion = _tournamentChampion(tournament);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionTitle('Temporada regular'),
        const SizedBox(height: 6),
        Text(
          '${tournament.teams.length} equipos · '
          '${tournament.gamesPerTeam} partidos por equipo · '
          '${tournament.rosterLimit} jugadores máx. por plantilla · '
          '${tournament.periodCount} periodos de ${tournament.periodMinutes} min · '
          'extra ${tournament.overtimeMinutes} min · '
          'FP ${tournament.playerFoulLimit} · Faltas de equipo ${tournament.teamFoulLimit}/periodo',
          style: const TextStyle(color: _tournamentMuted),
        ),
        const SizedBox(height: 12),
        if (!_hasRegularSchedule)
          FilledButton.icon(
            onPressed: _generateRegular,
            icon: const Icon(Icons.event_available),
            label: const Text('Generar calendario regular'),
            style: FilledButton.styleFrom(backgroundColor: _tournamentOrange),
          ),
        if (_hasRegularSchedule) _standingsCard(standings),
        if (_regularSeasonComplete && tournament.series.isEmpty) ...[
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _generatePlayoffs,
            icon: const Icon(Icons.account_tree_outlined),
            label: Text(
              'Generar playoffs (${tournament.playoffTeams} equipos)',
            ),
            style: FilledButton.styleFrom(backgroundColor: _tournamentOrange),
          ),
        ],
        if (champion != null) ...[
          const SizedBox(height: 14),
          Card(
            color: _tournamentSurface,
            child: ListTile(
              leading: const Icon(Icons.emoji_events, color: _tournamentOrange),
              title: const Text('Campeón del torneo'),
              subtitle: Text(champion.name),
            ),
          ),
        ],
        if (tournament.series.isNotEmpty && champion == null) ...[
          const SizedBox(height: 12),
          _sectionTitle('Eliminatorias'),
          Text(
            '${tournament.playoffBestOf == 1 ? 'Partido único' : 'Playoff al mejor de ${tournament.playoffBestOf}'} · '
            'Final al mejor de ${tournament.finalBestOf}',
            style: const TextStyle(color: _tournamentMuted),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => setState(() => _tab = 1),
            icon: const Icon(Icons.calendar_month),
            label: const Text('Ver bracket y partidos'),
          ),
        ],
        const SizedBox(height: 18),
        const Text(
          'Las plantillas y estadísticas de este torneo se guardan aparte de las de la liga.',
          style: TextStyle(color: _tournamentMuted, fontSize: 12),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _sectionTitle(String title) => Text(
    title,
    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
  );

  Widget _standingsCard(List<TournamentStanding> standings) {
    return Container(
      decoration: BoxDecoration(
        color: _tournamentSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                SizedBox(width: 30, child: Text('#')),
                Expanded(child: Text('EQUIPO')),
                SizedBox(width: 35, child: Text('G', textAlign: TextAlign.end)),
                SizedBox(width: 35, child: Text('P', textAlign: TextAlign.end)),
                SizedBox(
                  width: 42,
                  child: Text('J.D.', textAlign: TextAlign.end),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ...standings.asMap().entries.map((entry) {
            final item = entry.value;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Text(
                      '${entry.key + 1}',
                      style: const TextStyle(
                        color: _tournamentOrange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Expanded(child: Text(item.team.name)),
                  SizedBox(
                    width: 35,
                    child: Text('${item.wins}', textAlign: TextAlign.end),
                  ),
                  SizedBox(
                    width: 35,
                    child: Text('${item.losses}', textAlign: TextAlign.end),
                  ),
                  SizedBox(
                    width: 42,
                    child: Text(
                      gamesBehind(standings.first, item).toStringAsFixed(
                        gamesBehind(standings.first, item) % 1 == 0 ? 0 : 1,
                      ),
                      textAlign: TextAlign.end,
                      style: const TextStyle(color: _tournamentMuted),
                    ),
                  ),
                ],
              ),
            );
          }),
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                'J.D. = juegos detrás del primer lugar',
                style: TextStyle(color: _tournamentMuted, fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _schedulePage() {
    if (tournament.games.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Configura los equipos y genera el calendario desde Posiciones.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _tournamentMuted),
          ),
        ),
      );
    }
    final games = [...tournament.games]..sort((first, second) {
      final stage = _stageOrder(
        first.stage,
      ).compareTo(_stageOrder(second.stage));
      if (stage != 0) return stage;
      final round = first.round.compareTo(second.round);
      return round != 0 ? round : first.id.compareTo(second.id);
    });
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        ..._gamesByStageAndRound(games).entries.map((entry) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                child: Text(
                  entry.key,
                  style: const TextStyle(
                    color: _tournamentOrange,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ...entry.value.map((game) => _gameCard(game)),
            ],
          );
        }),
      ],
    );
  }

  Map<String, List<TournamentGame>> _gamesByStageAndRound(
    List<TournamentGame> games,
  ) {
    final grouped = <String, List<TournamentGame>>{};
    for (final game in games) {
      final label = switch (game.stage) {
        'regular' => 'Regular · Jornada ${game.round}',
        'playoff' => 'Playoffs · Ronda ${game.round}',
        _ => 'Final',
      };
      grouped.putIfAbsent(label, () => []).add(game);
    }
    return grouped;
  }

  int _stageOrder(String stage) => switch (stage) {
    'regular' => 0,
    'playoff' => 1,
    _ => 2,
  };

  Widget _gameCard(TournamentGame game) {
    final series =
        game.seriesId == null ? null : tournament.seriesFor(game.seriesId!);
    final status =
        game.finished
            ? '${game.homeScore} - ${game.awayScore}'
            : game.homeActivePlayerIds.isNotEmpty
            ? 'En curso'
            : 'Pendiente';
    return Card(
      color: _tournamentSurface,
      child: ListTile(
        leading: Icon(
          game.finished ? Icons.check_circle_outline : Icons.sports_basketball,
          color: game.finished ? _tournamentMuted : _tournamentOrange,
        ),
        title: Text(
          '${tournament.team(game.homeTeamId).name}  vs  '
          '${tournament.team(game.awayTeamId).name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${game.stage == 'regular'
              ? 'Regular'
              : game.stage == 'playoff'
              ? 'Playoff'
              : 'Final'}'
          '${series == null ? '' : ' · Juego ${series.gameIds.indexOf(game.id) + 1}'}'
          ' · $status',
          style: const TextStyle(color: _tournamentMuted),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap:
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder:
                    (_) => TournamentGamePage(
                      tournament: tournament,
                      game: game,
                      onChanged: widget.onChanged,
                    ),
              ),
            ),
      ),
    );
  }

  Widget _leadersPage() {
    final leaders = tournamentLeaders(
      tournament,
      _leaderStage,
      _leaderCategory,
    );
    final mvpCandidates = tournamentMvpCandidates(tournament, 'regular');
    final regularMvp = tournament.regularMvpPlayerId;
    final finalMvp = tournament.finalMvpPlayerId;
    final stages = [
      const DropdownMenuItem(value: 'regular', child: Text('Regular')),
      if (tournament.games.any((game) => game.stage == 'playoff'))
        const DropdownMenuItem(value: 'playoff', child: Text('Playoffs')),
      if (tournament.games.any((game) => game.stage == 'final'))
        const DropdownMenuItem(value: 'final', child: Text('Final')),
      const DropdownMenuItem(value: 'all', child: Text('Todas las etapas')),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionTitle('Líderes del torneo'),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue:
              stages.any((item) => item.value == _leaderStage)
                  ? _leaderStage
                  : 'regular',
          decoration: const InputDecoration(
            labelText: 'Etapa',
            border: OutlineInputBorder(),
          ),
          items: stages,
          onChanged: (value) {
            if (value != null) setState(() => _leaderStage = value);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _leaderCategory,
          decoration: const InputDecoration(
            labelText: 'Categoría',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'points', child: Text('Puntos')),
            DropdownMenuItem(value: 'rebounds', child: Text('Rebotes')),
            DropdownMenuItem(value: 'assists', child: Text('Asistencias')),
            DropdownMenuItem(value: 'threes', child: Text('Triples')),
            DropdownMenuItem(value: 'steals', child: Text('Robos')),
            DropdownMenuItem(
              value: 'turnovers',
              child: Text('Balones perdidos'),
            ),
            DropdownMenuItem(value: 'blocks', child: Text('Tapas')),
            DropdownMenuItem(
              value: 'personalFouls',
              child: Text('Faltas personales'),
            ),
            DropdownMenuItem(value: 'technicalFouls', child: Text('Técnicas')),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _leaderCategory = value);
          },
        ),
        const SizedBox(height: 12),
        if (leaders.isEmpty)
          const Card(
            color: _tournamentSurface,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Todavía no hay partidos con estadísticas en esta etapa.',
                style: TextStyle(color: _tournamentMuted),
              ),
            ),
          )
        else
          ...leaders
              .where((entry) => entry.games > 0)
              .map(
                (entry) => Card(
                  color: _tournamentSurface,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: _tournamentBackground,
                      child: Text(
                        '${leaders.indexOf(entry) + 1}',
                        style: const TextStyle(color: _tournamentOrange),
                      ),
                    ),
                    title: Text(entry.player.displayName),
                    subtitle: Text(
                      'Equipo: ${_teamNameForPlayer(entry.player.id)}\n'
                      '${entry.games} PJ · ${entry.average(_leaderCategory).toStringAsFixed(1)} prom./PJ · '
                      '${entry.average('points').toStringAsFixed(1)} PTS/PJ',
                      style: const TextStyle(color: _tournamentMuted),
                    ),
                    trailing: Text(
                      '${entry.value(_leaderCategory)}',
                      style: const TextStyle(
                        color: _tournamentOrange,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
        const SizedBox(height: 12),
        _sectionTitle('Candidatos a MVP de la regular'),
        const SizedBox(height: 6),
        if (mvpCandidates.isEmpty)
          const Card(
            color: _tournamentSurface,
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Los candidatos aparecerán al concluir partidos de la regular.',
                style: TextStyle(color: _tournamentMuted),
              ),
            ),
          )
        else
          ...mvpCandidates.asMap().entries.map((item) {
            final index = item.key;
            final candidate = item.value;
            return Card(
              color: _tournamentSurface,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: _tournamentBackground,
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(color: _tournamentOrange),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            candidate.player.displayName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          candidate.ratingPerGame.toStringAsFixed(1),
                          style: const TextStyle(
                            color: _tournamentOrange,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Equipo: ${_teamNameForPlayer(candidate.player.id)} · '
                      '${candidate.games} PJ · valor integral ${candidate.ratingPerGame.toStringAsFixed(1)} por partido',
                      style: const TextStyle(
                        color: _tournamentMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _mvpStat(candidate, 'PTS', 'points'),
                        _mvpStat(candidate, 'REB', 'rebounds'),
                        _mvpStat(candidate, 'AST', 'assists'),
                        _mvpStat(candidate, 'ROB', 'steals'),
                        _mvpStat(candidate, 'TAP', 'blocks'),
                        _mvpStat(candidate, 'TO', 'turnovers'),
                        _mvpStat(candidate, 'FP', 'personalFouls'),
                        _mvpStat(candidate, 'TEC', 'technicalFouls'),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 12),
        _sectionTitle('Jugador más valioso'),
        const SizedBox(height: 6),
        _mvpCard(
          title: 'Regular',
          stage: 'regular',
          selectedId: regularMvp,
          onChanged: (id) async {
            tournament.regularMvpPlayerId = id;
            await widget.onChanged();
            if (mounted) setState(() {});
          },
        ),
        _mvpCard(
          title: 'Final',
          stage: 'final',
          selectedId: finalMvp,
          onChanged: (id) async {
            tournament.finalMvpPlayerId = id;
            await widget.onChanged();
            if (mounted) setState(() {});
          },
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Los candidatos se ordenan por valor integral por partido: PTS + REB + AST + ROB + TAP − TO − FP − TEC. Puedes elegir otro MVP manualmente.',
            style: TextStyle(color: _tournamentMuted, fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _mvpCard({
    required String title,
    required String stage,
    required String? selectedId,
    required ValueChanged<String?> onChanged,
  }) {
    final stagePlayers = tournamentMvpCandidates(tournament, stage);
    final suggested = stagePlayers.isEmpty ? null : stagePlayers.first;
    final chosenId = selectedId ?? suggested?.player.id;
    final options = [
      if (suggested != null)
        DropdownMenuItem(
          value: suggested.player.id,
          child: Text(
            '${suggested.player.displayName} · ${_teamNameForPlayer(suggested.player.id)} · '
            '${suggested.ratingPerGame.toStringAsFixed(1)} valor./PJ (sugerido)',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ...stagePlayers
          .where((player) => player.player.id != suggested?.player.id)
          .map(
            (player) => DropdownMenuItem(
              value: player.player.id,
              child: Text(
                '${player.player.displayName} · ${_teamNameForPlayer(player.player.id)}',
              ),
            ),
          ),
    ];
    return Card(
      color: _tournamentSurface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'MVP $title',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (options.isEmpty)
              const Text(
                'Se calculará al registrar partidos de esta etapa.',
                style: TextStyle(color: _tournamentMuted),
              )
            else
              DropdownButtonFormField<String>(
                initialValue:
                    options.any((item) => item.value == chosenId)
                        ? chosenId
                        : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Seleccionar jugador',
                  border: OutlineInputBorder(),
                ),
                items: options,
                onChanged: onChanged,
              ),
          ],
        ),
      ),
    );
  }

  Widget _mvpStat(
    TournamentPlayerAggregate candidate,
    String label,
    String category,
  ) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: _tournamentBackground,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      '$label ${candidate.average(category).toStringAsFixed(1)}',
      style: const TextStyle(color: _tournamentMuted, fontSize: 11),
    ),
  );

  Widget _teamsPage() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionTitle('Equipos y plantillas'),
        const SizedBox(height: 6),
        Text(
          tournament.games.isEmpty
              ? 'Asigna jugadores del registro del torneo. Cada plantilla admite hasta ${tournament.rosterLimit}; el calendario exige al menos 5 por equipo.'
              : 'Las asignaciones están bloqueadas al existir partidos. Puedes editar los nombres sin perder estadísticas.',
          style: const TextStyle(color: _tournamentMuted),
        ),
        const SizedBox(height: 12),
        ...tournament.teams.map((team) {
          return Card(
            color: _tournamentSurface,
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: _tournamentBackground,
                child: Icon(Icons.groups, color: _tournamentBlue),
              ),
              title: Text(team.name),
              subtitle: Text(
                '${team.players.length}/${tournament.rosterLimit} jugadores'
                '${team.players.isEmpty ? '' : ' · ${team.players.map((player) => player.displayName).join(', ')}'}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _tournamentMuted),
              ),
              trailing: IconButton(
                tooltip: 'Editar equipo y plantilla',
                onPressed: () => _editTeam(team),
                icon: const Icon(Icons.edit_outlined),
              ),
              onTap: () => _editTeam(team),
            ),
          );
        }),
      ],
    );
  }

  Widget _playersPage() {
    final players = [...tournament.players]..sort(
      (first, second) =>
          first.name.toLowerCase().compareTo(second.name.toLowerCase()),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionTitle('Jugadores del torneo'),
        const SizedBox(height: 6),
        const Text(
          'Registra aquí a todos los participantes y luego asígnalos desde Equipos. Cada jugador pertenece a un equipo.',
          style: TextStyle(color: _tournamentMuted),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _addTournamentPlayer,
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Agregar jugador'),
          style: FilledButton.styleFrom(backgroundColor: _tournamentOrange),
        ),
        const SizedBox(height: 8),
        if (players.isEmpty)
          const Card(
            color: _tournamentSurface,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Todavía no hay jugadores registrados para este torneo.',
                style: TextStyle(color: _tournamentMuted),
              ),
            ),
          )
        else
          ...players.map((player) {
            final assignedTeams =
                tournament.teams
                    .where(
                      (team) =>
                          team.players.any((member) => member.id == player.id),
                    )
                    .toList();
            return Card(
              color: _tournamentSurface,
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: _tournamentBackground,
                  child: Icon(Icons.person_outline, color: _tournamentBlue),
                ),
                title: Text(player.displayName),
                subtitle: Text(
                  assignedTeams.isEmpty
                      ? 'Sin equipo asignado'
                      : assignedTeams.map((team) => team.name).join(', '),
                  style: const TextStyle(color: _tournamentMuted),
                ),
                trailing: IconButton(
                  tooltip: 'Editar nombre del jugador',
                  onPressed: () => _editTournamentPlayer(player),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _editTeam(TournamentTeam team) async {
    final result = await showDialog<_TeamEdit>(
      context: context,
      builder:
          (context) => _TeamEditDialog(
            team: team,
            tournament: tournament,
            rosterLimit: tournament.rosterLimit,
            rosterLocked: tournament.games.isNotEmpty,
          ),
    );
    if (result == null) return;
    team
      ..name = result.name
      ..players = result.playerIds.map(tournament.player).toList();
    await widget.onChanged();
    if (mounted) setState(() {});
  }

  Future<void> _addTournamentPlayer() async {
    final playerData = await _playerDetailsDialog();
    if (playerData == null) return;
    tournament.players.add(
      TournamentPlayer(
        id: _newTournamentUiId(),
        name: playerData.name,
        number: playerData.number,
      ),
    );
    await widget.onChanged();
  }

  Future<void> _editTournamentPlayer(TournamentPlayer player) async {
    final playerData = await _playerDetailsDialog(
      initialName: player.name,
      initialNumber: player.number,
    );
    if (playerData == null) return;
    player
      ..name = playerData.name
      ..number = playerData.number;
    await widget.onChanged();
    if (mounted) setState(() {});
  }

  Future<({String name, String number})?> _playerDetailsDialog({
    String? initialName,
    String? initialNumber,
  }) async {
    return showDialog<({String name, String number})>(
      context: context,
      builder:
          (context) => _TournamentPlayerDialog(
            editing: initialName != null,
            initialName: initialName ?? '',
            initialNumber: initialNumber ?? '',
          ),
    );
  }
}

class _TournamentPlayerDialog extends StatefulWidget {
  const _TournamentPlayerDialog({
    required this.editing,
    required this.initialName,
    required this.initialNumber,
  });

  final bool editing;
  final String initialName;
  final String initialNumber;

  @override
  State<_TournamentPlayerDialog> createState() =>
      _TournamentPlayerDialogState();
}

class _TournamentPlayerDialogState extends State<_TournamentPlayerDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _numberController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _numberController = TextEditingController(text: widget.initialNumber);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _numberController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.editing ? 'Editar jugador' : 'Agregar jugador'),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nombre del jugador',
              border: OutlineInputBorder(),
            ),
            validator:
                (value) =>
                    value == null || value.trim().isEmpty
                        ? 'Escribe un nombre.'
                        : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _numberController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Número del jugador',
              border: OutlineInputBorder(),
            ),
            validator:
                (value) =>
                    value == null || value.trim().isEmpty
                        ? 'Escribe el número del jugador.'
                        : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (_formKey.currentState!.validate()) {
            Navigator.pop(
              context,
              (
                name: _nameController.text.trim(),
                number: _numberController.text.trim(),
              ),
            );
          }
        },
        child: const Text('Guardar'),
      ),
    ],
  );
}

class _TournamentNameDialog extends StatefulWidget {
  const _TournamentNameDialog({
    required this.title,
    required this.label,
    required this.initialName,
  });

  final String title;
  final String label;
  final String initialName;

  @override
  State<_TournamentNameDialog> createState() => _TournamentNameDialogState();
}

class _TournamentNameDialogState extends State<_TournamentNameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Form(
      key: _formKey,
      child: TextFormField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: widget.label,
          border: const OutlineInputBorder(),
        ),
        validator:
            (value) =>
                value == null || value.trim().isEmpty
                    ? 'Escribe un nombre.'
                    : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (_formKey.currentState!.validate()) {
            Navigator.pop(context, _controller.text.trim());
          }
        },
        child: const Text('Guardar'),
      ),
    ],
  );
}

class _TournamentSetup {
  const _TournamentSetup({
    required this.name,
    required this.teamCount,
    required this.rosterLimit,
    required this.gamesPerTeam,
    required this.playoffTeams,
    required this.playoffBestOf,
    required this.finalBestOf,
    required this.periodCount,
    required this.periodMinutes,
    required this.playerFoulLimit,
    required this.teamFoulLimit,
    required this.overtimeMinutes,
  });

  final String name;
  final int teamCount;
  final int rosterLimit;
  final int gamesPerTeam;
  final int playoffTeams;
  final int playoffBestOf;
  final int finalBestOf;
  final int periodCount;
  final int periodMinutes;
  final int playerFoulLimit;
  final int teamFoulLimit;
  final int overtimeMinutes;
}

class _TournamentSetupDialog extends StatefulWidget {
  const _TournamentSetupDialog();

  @override
  State<_TournamentSetupDialog> createState() => _TournamentSetupDialogState();
}

class _TournamentSetupDialogState extends State<_TournamentSetupDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _teamCount = TextEditingController(text: '4');
  final _rosterLimit = TextEditingController(text: '12');
  final _gamesPerTeam = TextEditingController(text: '6');
  final _periodMinutes = TextEditingController(text: '12');
  final _overtimeMinutes = TextEditingController(text: '5');
  final _playerFoulLimit = TextEditingController(text: '5');
  final _teamFoulLimit = TextEditingController(text: '8');
  int _periodCount = 4;
  int _playoffTeams = 4;
  int _playoffBestOf = 3;
  int _finalBestOf = 5;

  int get _parsedTeamCount => int.tryParse(_teamCount.text) ?? 2;

  List<int> get _playoffOptions =>
      [2, 4, 8, 16].where((number) => number <= _parsedTeamCount).toList();

  @override
  void dispose() {
    _name.dispose();
    _teamCount.dispose();
    _rosterLimit.dispose();
    _gamesPerTeam.dispose();
    _periodMinutes.dispose();
    _overtimeMinutes.dispose();
    _playerFoulLimit.dispose();
    _teamFoulLimit.dispose();
    super.dispose();
  }

  String? _positiveInt(String? value, {required int min, required int max}) {
    final number = int.tryParse(value ?? '');
    if (number == null || number < min || number > max) {
      return 'Usa un número entre $min y $max.';
    }
    return null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final teams = int.parse(_teamCount.text);
    final games = int.parse(_gamesPerTeam.text);
    if (teams * games % 2 != 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Con esta cantidad de equipos, los juegos por equipo deben permitir un número par de partidos.',
          ),
        ),
      );
      return;
    }
    Navigator.pop(
      context,
      _TournamentSetup(
        name: _name.text.trim(),
        teamCount: teams,
        rosterLimit: int.parse(_rosterLimit.text),
        gamesPerTeam: games,
        playoffTeams: _playoffTeams,
        playoffBestOf: _playoffBestOf,
        finalBestOf: _finalBestOf,
        periodCount: _periodCount,
        periodMinutes: int.parse(_periodMinutes.text),
        playerFoulLimit: int.parse(_playerFoulLimit.text),
        teamFoulLimit: int.parse(_teamFoulLimit.text),
        overtimeMinutes: int.parse(_overtimeMinutes.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playoffOptions = _playoffOptions;
    final selectedPlayoffTeams =
        playoffOptions.contains(_playoffTeams) ? _playoffTeams : 2;
    return AlertDialog(
      title: const Text('Configurar torneo'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del torneo',
                    border: OutlineInputBorder(),
                  ),
                  validator:
                      (value) =>
                          value == null || value.trim().isEmpty
                              ? 'Escribe un nombre.'
                              : null,
                ),
                const SizedBox(height: 10),
                _numberField(
                  _teamCount,
                  'Cantidad de equipos',
                  min: 2,
                  max: 16,
                  onChanged:
                      (_) => setState(() {
                        if (!_playoffOptions.contains(_playoffTeams)) {
                          _playoffTeams = _playoffOptions.last;
                        }
                      }),
                ),
                _numberField(
                  _rosterLimit,
                  'Jugadores máximo por equipo',
                  min: 5,
                  max: 20,
                ),
                _numberField(
                  _gamesPerTeam,
                  'Juegos de temporada regular por equipo',
                  min: 1,
                  max: 40,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: _periodCount,
                  decoration: const InputDecoration(
                    labelText: 'Cantidad de periodos',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 2, child: Text('2 periodos')),
                    DropdownMenuItem(value: 4, child: Text('4 cuartos')),
                  ],
                  onChanged:
                      (value) => setState(() => _periodCount = value ?? 4),
                ),
                _numberField(
                  _periodMinutes,
                  'Minutos por periodo',
                  min: 1,
                  max: 30,
                ),
                _numberField(
                  _overtimeMinutes,
                  'Minutos por tiempo extra',
                  min: 1,
                  max: 20,
                ),
                _numberField(
                  _playerFoulLimit,
                  'Faltas personales para salir del partido',
                  min: 1,
                  max: 10,
                ),
                _numberField(
                  _teamFoulLimit,
                  'Faltas de equipo para iniciar bonus por periodo',
                  min: 1,
                  max: 20,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: selectedPlayoffTeams,
                  decoration: const InputDecoration(
                    labelText: 'Equipos que clasifican a playoffs',
                    border: OutlineInputBorder(),
                  ),
                  items:
                      playoffOptions
                          .map(
                            (number) => DropdownMenuItem(
                              value: number,
                              child: Text('$number equipos'),
                            ),
                          )
                          .toList(),
                  onChanged:
                      (value) => setState(
                        () => _playoffTeams = value ?? selectedPlayoffTeams,
                      ),
                ),
                const SizedBox(height: 8),
                _bestOfField(
                  label: 'Series de playoffs',
                  value: _playoffBestOf,
                  onChanged:
                      (value) => setState(
                        () => _playoffBestOf = value ?? _playoffBestOf,
                      ),
                ),
                const SizedBox(height: 8),
                _bestOfField(
                  label: 'Serie final',
                  value: _finalBestOf,
                  onChanged:
                      (value) =>
                          setState(() => _finalBestOf = value ?? _finalBestOf),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Los playoffs clasifican 2, 4, 8 o 16 equipos. Las series se juegan al mejor de 1, 3, 5 o 7.',
                    style: TextStyle(color: _tournamentMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Crear torneo')),
      ],
    );
  }

  Widget _numberField(
    TextEditingController controller,
    String label, {
    required int min,
    required int max,
    ValueChanged<String>? onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: (value) => _positiveInt(value, min: min, max: max),
      onChanged: onChanged,
    ),
  );

  Widget _bestOfField({
    required String label,
    required int value,
    required ValueChanged<int?> onChanged,
  }) => DropdownButtonFormField<int>(
    initialValue: value,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    items:
        const [1, 3, 5, 7]
            .map(
              (number) => DropdownMenuItem(
                value: number,
                child: Text(
                  number == 1 ? 'Partido único' : 'Al mejor de $number',
                ),
              ),
            )
            .toList(),
    onChanged: onChanged,
  );
}

class _TeamEdit {
  const _TeamEdit({required this.name, required this.playerIds});

  final String name;
  final List<String> playerIds;
}

class _TeamEditDialog extends StatefulWidget {
  const _TeamEditDialog({
    required this.team,
    required this.tournament,
    required this.rosterLimit,
    required this.rosterLocked,
  });

  final TournamentTeam team;
  final Tournament tournament;
  final int rosterLimit;
  final bool rosterLocked;

  @override
  State<_TeamEditDialog> createState() => _TeamEditDialogState();
}

class _TeamEditDialogState extends State<_TeamEditDialog> {
  late final TextEditingController _name;
  final _formKey = GlobalKey<FormState>();
  late final Set<String> _selectedPlayerIds;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.team.name);
    _selectedPlayerIds = widget.team.players.map((player) => player.id).toSet();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final duplicateName = widget.tournament.teams.any(
      (team) =>
          team.id != widget.team.id &&
          team.name.trim().toLowerCase() == _name.text.trim().toLowerCase(),
    );
    if (duplicateName) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ya existe un equipo con ese nombre.')),
      );
      return;
    }
    if (_selectedPlayerIds.length > widget.rosterLimit) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Máximo ${widget.rosterLimit} jugadores por equipo.'),
        ),
      );
      return;
    }
    Navigator.pop(
      context,
      _TeamEdit(
        name: _name.text.trim(),
        playerIds: _selectedPlayerIds.toList(),
      ),
    );
  }

  String? _assignedToOtherTeam(TournamentPlayer player) {
    for (final team in widget.tournament.teams) {
      if (team.id == widget.team.id) continue;
      if (team.players.any((member) => member.id == player.id)) {
        return team.name;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Editar equipo'),
    content: SizedBox(
      width: 440,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre del equipo',
                  border: OutlineInputBorder(),
                ),
                validator:
                    (value) =>
                        value == null || value.trim().isEmpty
                            ? 'Escribe un nombre.'
                            : null,
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  widget.rosterLocked
                      ? 'Plantilla bloqueada por el calendario. Los nombres se pueden editar en Jugadores.'
                      : 'Selecciona hasta ${widget.rosterLimit} jugadores registrados.',
                  style: const TextStyle(color: _tournamentMuted, fontSize: 12),
                ),
              ),
              if (!widget.rosterLocked) ...[
                const SizedBox(height: 10),
                if (widget.tournament.players.isEmpty)
                  const Text(
                    'Primero registra jugadores en la pestaña Jugadores.',
                    style: TextStyle(color: _tournamentMuted),
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children:
                        widget.tournament.players.map((player) {
                          final assignedTo = _assignedToOtherTeam(player);
                          final selected = _selectedPlayerIds.contains(
                            player.id,
                          );
                          final full =
                              _selectedPlayerIds.length >= widget.rosterLimit;
                          return FilterChip(
                            label: Text(
                              assignedTo == null
                                  ? player.displayName
                                  : '${player.displayName} · $assignedTo',
                            ),
                            selected: selected,
                            onSelected:
                                assignedTo != null || (full && !selected)
                                    ? null
                                    : (value) => setState(() {
                                      if (value) {
                                        _selectedPlayerIds.add(player.id);
                                      } else {
                                        _selectedPlayerIds.remove(player.id);
                                      }
                                    }),
                          );
                        }).toList(),
                  ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Guardar equipo')),
    ],
  );
}

class TournamentGamePage extends StatefulWidget {
  const TournamentGamePage({
    super.key,
    required this.tournament,
    required this.game,
    required this.onChanged,
  });

  final Tournament tournament;
  final TournamentGame game;
  final Future<void> Function() onChanged;

  @override
  State<TournamentGamePage> createState() => _TournamentGamePageState();
}

class _TournamentGamePageState extends State<TournamentGamePage> {
  Tournament get tournament => widget.tournament;
  TournamentGame get game => widget.game;
  Timer? _clockTimer;

  bool get _canRecordStats =>
      !game.finished &&
      (!game.periodEnded ||
          (tournament.mode == 'time' &&
              game.currentPeriod >= tournament.periodCount));

  @override
  void initState() {
    super.initState();
    final home = tournament.team(game.homeTeamId);
    final away = tournament.team(game.awayTeamId);
    var changed = false;
    if (game.homeActivePlayerIds.isEmpty && !game.finished) {
      game.homeActivePlayerIds =
          home.players.take(5).map((player) => player.id).toList();
      game.homePlayedPlayerIds = [...game.homeActivePlayerIds];
      changed = true;
    }
    if (game.awayActivePlayerIds.isEmpty && !game.finished) {
      game.awayActivePlayerIds =
          away.players.take(5).map((player) => player.id).toList();
      game.awayPlayedPlayerIds = [...game.awayActivePlayerIds];
      changed = true;
    }
    for (final team in [home, away]) {
      final active = game.activePlayersFor(team.id);
      for (final player in team.players) {
        if ((game.lineFor(player.id).personalFouls >=
                    tournament.playerFoulLimit ||
                game.lineFor(player.id).technicalFouls >= 2) &&
            !game.fouledOutPlayerIds.contains(player.id)) {
          game.fouledOutPlayerIds.add(player.id);
          changed = true;
        }
        if (game.fouledOutPlayerIds.contains(player.id)) {
          changed = active.remove(player.id) || changed;
        }
      }
    }
    if (tournament.mode == 'time' &&
        game.remainingSeconds == 0 &&
        !game.periodEnded &&
        !game.finished) {
      game.remainingSeconds = tournament.secondsForPeriod(game.currentPeriod);
      changed = true;
    }
    if (game.running) {
      game.running = false;
      changed = true;
    }
    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(widget.onChanged());
      });
    }
  }

  Future<void> _score(String teamId, int points) async {
    if (!_canRecordStats) return;
    final activeIds = game.activePlayersFor(teamId);
    final team = tournament.team(teamId);
    final scorer = await showModalBottomSheet<TournamentPlayer>(
      context: context,
      backgroundColor: _tournamentSurface,
      builder:
          (context) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(
                  title: Text('¿Quién anotó?'),
                  subtitle: Text('Selecciona uno de los jugadores en cancha.'),
                ),
                ...team.players
                    .where((player) => activeIds.contains(player.id))
                    .map(
                      (player) => ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(player.displayName),
                        onTap: () => Navigator.pop(context, player),
                      ),
                    ),
              ],
            ),
          ),
    );
    if (scorer == null) return;
    setState(() {
      if (teamId == game.homeTeamId) {
        game.homeScore += points;
      } else {
        game.awayScore += points;
      }
      game.lineFor(scorer.id)
        ..points += points
        ..threes += points == 3 ? 1 : 0;
      _markPlayed(teamId, scorer.id);
    });
    await widget.onChanged();
    if (tournament.mode == 'points' &&
        (game.homeScore >= tournament.targetPoints ||
            game.awayScore >= tournament.targetPoints) &&
        game.homeScore != game.awayScore) {
      await _completeCurrentGame();
    }
  }

  Future<void> _adjustScore(String teamId) async {
    if (!_canRecordStats) return;
    final team = tournament.team(teamId);
    final eligible =
        team.players
            .where((player) => game.lineFor(player.id).points > 0)
            .toList();
    if (eligible.isEmpty) {
      _message('No hay puntos atribuidos que se puedan restar.');
      return;
    }
    final player = await showModalBottomSheet<TournamentPlayer>(
      context: context,
      backgroundColor: _tournamentSurface,
      builder:
          (context) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(
                  title: Text('¿A qué jugador se le resta 1 punto?'),
                ),
                ...eligible.map(
                  (player) => ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(player.displayName),
                    onTap: () => Navigator.pop(context, player),
                  ),
                ),
              ],
            ),
          ),
    );
    if (player == null) return;
    setState(() {
      if (teamId == game.homeTeamId && game.homeScore > 0) {
        game.homeScore--;
      } else if (teamId == game.awayTeamId && game.awayScore > 0) {
        game.awayScore--;
      }
      game.lineFor(player.id).points--;
    });
    await widget.onChanged();
  }

  Future<void> _addStat(String playerId, String teamId, String stat) async {
    if (!_canRecordStats) return;
    if (stat == 'personalFouls') {
      await _addPersonalFoul(playerId, teamId);
      return;
    }
    if (stat == 'technicalFouls') {
      await _addTechnicalFoul(playerId, teamId);
      return;
    }
    setState(() {
      game.lineFor(playerId).increment(stat);
      _markPlayed(teamId, playerId);
    });
    await widget.onChanged();
  }

  Future<void> _addPersonalFoul(String playerId, String teamId) async {
    if (!_canRecordStats || game.fouledOutPlayerIds.contains(playerId)) {
      return;
    }
    var fouledOut = false;
    setState(() {
      fouledOut = game.addPersonalFoul(
        playerId: playerId,
        teamId: teamId,
        limit: tournament.playerFoulLimit,
      );
    });
    await widget.onChanged();
    if (fouledOut && mounted) {
      _message(
        '${tournament.player(playerId).name} llegó a ${tournament.playerFoulLimit} faltas y queda fuera del partido.',
      );
      await _offerReplacement(teamId);
    }
  }

  Future<void> _addTechnicalFoul(String playerId, String teamId) async {
    if (!_canRecordStats || game.fouledOutPlayerIds.contains(playerId)) return;
    var fouledOut = false;
    setState(() {
      fouledOut = game.addTechnicalFoul(playerId: playerId, teamId: teamId);
      _markPlayed(teamId, playerId);
    });
    await widget.onChanged();
    if (fouledOut && mounted) {
      _message(
        '${tournament.player(playerId).name} recibió 2 técnicas y queda expulsado del partido.',
      );
      await _offerReplacement(teamId);
    }
  }

  Future<void> _assignStat(String teamId, String stat, String label) async {
    if (!_canRecordStats) return;
    final team = tournament.team(teamId);
    final activeIds = game.activePlayersFor(teamId);
    final eligiblePlayers =
        team.players
            .where(
              (player) =>
                  activeIds.contains(player.id) &&
                  !game.fouledOutPlayerIds.contains(player.id),
            )
            .toList();
    if (eligiblePlayers.isEmpty) {
      _message('No hay jugadores en cancha para anotar $label.');
      return;
    }
    final selection =
        await showModalBottomSheet<({TournamentPlayer player, bool remove})>(
          context: context,
          backgroundColor: _tournamentSurface,
          builder:
              (context) => SafeArea(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      title: Text('¿A qué jugador se le anota $label?'),
                      subtitle: const Text('Selecciona un jugador en cancha.'),
                    ),
                    ...eligiblePlayers.map(
                      (player) => ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(player.displayName),
                        subtitle: Text(
                          '${game.lineFor(player.id).value(stat)} $label',
                        ),
                        onTap:
                            () => Navigator.pop(context, (
                              player: player,
                              remove: false,
                            )),
                        trailing: IconButton(
                          tooltip: 'Corregir $label',
                          onPressed:
                              game.lineFor(player.id).value(stat) == 0
                                  ? null
                                  : () => Navigator.pop(context, (
                                    player: player,
                                    remove: true,
                                  )),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        );
    if (selection == null || !_canRecordStats) return;
    if (selection.remove) {
      setState(() {
        if (stat == 'personalFouls') {
          game.correctPersonalFoul(
            playerId: selection.player.id,
            teamId: teamId,
          );
        } else {
          final line = game.lineFor(selection.player.id);
          if (line.value(stat) > 0) line.increment(stat, -1);
        }
      });
      await widget.onChanged();
      return;
    }
    await _addStat(selection.player.id, teamId, stat);
  }

  Future<void> _substitute(String teamId, String playerId) async {
    if (!_canRecordStats) return;
    final team = tournament.team(teamId);
    final active = game.activePlayersFor(teamId);
    final bench =
        team.players
            .where(
              (player) =>
                  !active.contains(player.id) &&
                  !game.fouledOutPlayerIds.contains(player.id),
            )
            .toList();
    if (bench.isEmpty) {
      _message('No hay jugadores en la banca para sustituir.');
      return;
    }
    final incoming = await showModalBottomSheet<TournamentPlayer>(
      context: context,
      backgroundColor: _tournamentSurface,
      builder:
          (context) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(title: Text('Jugador que entra desde la banca')),
                ...bench.map(
                  (player) => ListTile(
                    leading: const Icon(Icons.person_add_alt_1),
                    title: Text(player.displayName),
                    onTap: () => Navigator.pop(context, player),
                  ),
                ),
              ],
            ),
          ),
    );
    if (incoming == null) return;
    setState(() {
      active
        ..remove(playerId)
        ..add(incoming.id);
      _markPlayed(teamId, incoming.id);
    });
    await widget.onChanged();
  }

  Future<void> _offerReplacement(String teamId) async {
    final team = tournament.team(teamId);
    final active = game.activePlayersFor(teamId);
    final bench =
        team.players
            .where(
              (player) =>
                  !active.contains(player.id) &&
                  !game.fouledOutPlayerIds.contains(player.id),
            )
            .toList();
    if (bench.isEmpty) {
      _message(
        'No hay jugadores disponibles para reemplazar al jugador expulsado.',
      );
      return;
    }
    final incoming = await showModalBottomSheet<TournamentPlayer>(
      context: context,
      backgroundColor: _tournamentSurface,
      builder:
          (context) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(
                  title: Text('Selecciona el reemplazo'),
                  subtitle: Text(
                    'El jugador expulsado no puede volver a entrar.',
                  ),
                ),
                ...bench.map(
                  (player) => ListTile(
                    leading: const Icon(Icons.person_add_alt_1),
                    title: Text(player.displayName),
                    onTap: () => Navigator.pop(context, player),
                  ),
                ),
              ],
            ),
          ),
    );
    if (incoming == null) return;
    setState(() {
      active.add(incoming.id);
      _markPlayed(teamId, incoming.id);
    });
    await widget.onChanged();
  }

  Future<void> _finishGame() async {
    if (game.finished || game.homeScore == game.awayScore) {
      _message('El partido no puede terminar empatado.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Finalizar partido'),
            content: Text(
              '${tournament.team(game.homeTeamId).name} ${game.homeScore} - '
              '${game.awayScore} ${tournament.team(game.awayTeamId).name}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Seguir anotando'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Guardar resultado'),
              ),
            ],
          ),
    );
    if (confirmed != true) return;
    await _completeCurrentGame();
  }

  Future<void> _completeCurrentGame() async {
    _clockTimer?.cancel();
    setState(() {
      game.running = false;
      game.periodEnded = true;
      game.finished = true;
    });
    if (game.seriesId != null) {
      advanceTournamentSeries(tournament, game.seriesId!);
      advanceTournamentBracket(tournament, game.seriesId!);
    }
    await widget.onChanged();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _toggleClock() async {
    if (game.finished || game.periodEnded || game.remainingSeconds == 0) return;
    setState(() => game.running = !game.running);
    if (game.running) {
      _startClock();
    } else {
      _clockTimer?.cancel();
    }
    await widget.onChanged();
  }

  void _startClock() {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !game.running || game.finished) return;
      var expired = false;
      setState(() {
        if (game.remainingSeconds > 0) game.remainingSeconds--;
        if (game.remainingSeconds == 0) {
          game.running = false;
          game.periodEnded = true;
          expired = true;
        }
      });
      if (expired) {
        _clockTimer?.cancel();
        unawaited(widget.onChanged());
        return;
      }
      if (game.remainingSeconds % 15 == 0) {
        unawaited(widget.onChanged());
      }
    });
  }

  Future<void> _startNextPeriod() async {
    if (!game.periodEnded || game.finished) return;
    setState(() {
      game.currentPeriod++;
      game.remainingSeconds = tournament.secondsForPeriod(game.currentPeriod);
      game.periodEnded = false;
      game.running = false;
    });
    await widget.onChanged();
  }

  String _periodLabel() {
    if (game.currentPeriod > tournament.periodCount) {
      return 'OT${game.currentPeriod - tournament.periodCount}';
    }
    if (tournament.periodCount == 2) {
      return game.currentPeriod == 1 ? '1.ª MITAD' : '2.ª MITAD';
    }
    return 'CUARTO ${game.currentPeriod}';
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    if (game.running) {
      game.running = false;
      unawaited(widget.onChanged());
    }
    super.dispose();
  }

  void _markPlayed(String teamId, String playerId) {
    final played = game.playedPlayersFor(teamId);
    if (!played.contains(playerId)) played.add(playerId);
  }

  void _message(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final home = tournament.team(game.homeTeamId);
    final away = tournament.team(game.awayTeamId);
    final series =
        game.seriesId == null ? null : tournament.seriesFor(game.seriesId!);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${home.name} vs ${away.name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (series != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '${game.stage == 'final' ? 'Final' : 'Playoffs · Ronda ${game.round}'} · '
                'Juego ${series.gameIds.indexOf(game.id) + 1} de hasta ${series.bestOf}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _tournamentMuted),
              ),
            ),
          if (!game.finished &&
              (tournament.mode != 'time' ||
                  !game.periodEnded ||
                  game.currentPeriod >= tournament.periodCount))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FilledButton(
                onPressed:
                    game.homeScore == game.awayScore ? null : _finishGame,
                style: FilledButton.styleFrom(
                  backgroundColor: _tournamentOrange,
                  foregroundColor: _tournamentBackground,
                ),
                child: const Text('FINALIZAR PARTIDO'),
              ),
            ),
          if (game.finished)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'PARTIDO FINALIZADO',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _tournamentOrange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          if (tournament.mode == 'time')
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                children: [
                  Text(
                    _periodLabel(),
                    style: const TextStyle(
                      color: _tournamentMuted,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                  if (game.periodEnded && !game.finished)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        game.currentPeriod >= tournament.periodCount &&
                                game.homeScore == game.awayScore
                            ? 'EMPATE · SE REQUIERE TIEMPO EXTRA'
                            : 'PERIODO TERMINADO',
                        style: const TextStyle(
                          color: _tournamentOrange,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(child: _scorePanel(home, _tournamentBlue)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: const Text(
                  'VS',
                  style: TextStyle(color: _tournamentMuted),
                ),
              ),
              Expanded(child: _scorePanel(away, _tournamentOrange)),
            ],
          ),
          if (tournament.mode == 'time') ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Text(
                    '${(game.remainingSeconds ~/ 60).toString().padLeft(2, '0')}:${(game.remainingSeconds % 60).toString().padLeft(2, '0')}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 44,
                    ),
                  ),
                  const Text(
                    'RELOJ',
                    style: TextStyle(color: _tournamentMuted, fontSize: 10),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        game.finished || game.remainingSeconds == 0
                            ? null
                            : _toggleClock,
                    icon: Icon(game.running ? Icons.pause : Icons.play_arrow),
                    label: Text(
                      game.running ? 'Pausar reloj' : 'Iniciar reloj',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${game.currentPeriod > tournament.periodCount ? tournament.overtimeMinutes : tournament.periodMinutes} min',
                  style: const TextStyle(color: _tournamentMuted),
                ),
              ],
            ),
            if (game.periodEnded &&
                !game.finished &&
                (game.currentPeriod < tournament.periodCount ||
                    game.homeScore == game.awayScore)) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _startNextPeriod,
                icon: const Icon(Icons.skip_next),
                label: Text(
                  game.currentPeriod < tournament.periodCount
                      ? 'Iniciar ${_periodName(game.currentPeriod + 1)}'
                      : 'Iniciar tiempo extra ${game.currentPeriod - tournament.periodCount + 1}',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: _tournamentOrange,
                  foregroundColor: _tournamentBackground,
                ),
              ),
            ],
          ],
          const SizedBox(height: 18),
          _teamRosterPanel(home, _tournamentBlue),
          const SizedBox(height: 12),
          _teamRosterPanel(away, _tournamentOrange),
        ],
      ),
    );
  }

  Widget _scorePanel(TournamentTeam team, Color color) {
    final home = team.id == game.homeTeamId;
    final opposingTeamId = home ? game.awayTeamId : game.homeTeamId;
    final score = home ? game.homeScore : game.awayScore;
    final teamFouls = game.teamFoulsFor(team.id);
    final opponentHasBonus =
        game.teamFoulsFor(opposingTeamId) >= tournament.teamFoulLimit;
    const stats = [
      ('rebounds', 'Rebote', 'REB'),
      ('assists', 'Asistencia', 'AST'),
      ('steals', 'Robo', 'ROB'),
      ('turnovers', 'Pérdida', 'PERD'),
      ('blocks', 'Tapa', 'TAP'),
      ('personalFouls', 'Falta personal', 'FP'),
      ('technicalFouls', 'Técnica', 'TEC'),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _tournamentSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: .3)),
      ),
      child: Column(
        children: [
          Text(
            team.name.toUpperCase(),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
          Text(
            '$score',
            style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w900),
          ),
          Text(
            'FALTAS ${game.currentPeriod <= tournament.periodCount ? 'P${game.currentPeriod}' : 'OT${game.currentPeriod - tournament.periodCount}'} $teamFouls/${tournament.teamFoulLimit}',
            style: TextStyle(
              color:
                  teamFouls >= tournament.teamFoulLimit
                      ? _tournamentOrange
                      : _tournamentMuted,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (opponentHasBonus)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Column(
                children: [
                  Text(
                    'BONUS · TIROS LIBRES',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _tournamentOrange,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    '+1 por cada enceste',
                    style: TextStyle(color: _tournamentMuted, fontSize: 9),
                  ),
                ],
              ),
            ),
          if (_canRecordStats)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final points in const [1, 2])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: SizedBox(
                          width: 44,
                          height: 34,
                          child: FilledButton(
                            key: ValueKey('${team.id}-score-$points'),
                            onPressed: () => _score(team.id, points),
                            style: FilledButton.styleFrom(
                              backgroundColor: color,
                              foregroundColor: _tournamentBackground,
                              padding: EdgeInsets.zero,
                            ),
                            child: Text('+$points'),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: 44,
                  height: 34,
                  child: FilledButton(
                    key: ValueKey('${team.id}-score-3'),
                    onPressed: () => _score(team.id, 3),
                    style: FilledButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: _tournamentBackground,
                      padding: EdgeInsets.zero,
                    ),
                    child: const Text('+3'),
                  ),
                ),
              ],
            ),
          if (!game.finished)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Restar un punto',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      !_canRecordStats || score == 0
                          ? null
                          : () => _adjustScore(team.id),
                  icon: const Icon(Icons.remove_circle_outline, size: 19),
                ),
                const Text(
                  'ajustar',
                  style: TextStyle(color: _tournamentMuted, fontSize: 11),
                ),
                IconButton(
                  tooltip: 'Sumar un punto',
                  visualDensity: VisualDensity.compact,
                  onPressed: _canRecordStats ? () => _score(team.id, 1) : null,
                  icon: const Icon(Icons.add_circle_outline, size: 19),
                ),
              ],
            ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var start = 0; start < stats.length; start += 3)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final entry in stats.skip(start).take(3))
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: SizedBox(
                            width: 34,
                            height: 34,
                            child: Tooltip(
                              message: entry.$2,
                              child: OutlinedButton(
                                key: ValueKey(
                                  '${team.id}-${entry.$1}-stat-button',
                                ),
                                onPressed:
                                    _canRecordStats
                                        ? () => _assignStat(
                                          team.id,
                                          entry.$1,
                                          entry.$2,
                                        )
                                        : null,
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  minimumSize: Size.zero,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  textStyle: const TextStyle(fontSize: 9),
                                ),
                                child: Text(entry.$3),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _periodName(int period) {
    if (tournament.periodCount == 2) {
      return period == 1 ? 'primera mitad' : 'segunda mitad';
    }
    return 'cuarto $period';
  }

  Widget _teamRosterPanel(TournamentTeam team, Color color) {
    final active = game.activePlayersFor(team.id);
    final bench = team.players.where((player) => !active.contains(player.id));
    return Card(
      color: _tournamentSurface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${team.name} · EN CANCHA',
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (active.isEmpty)
              const Text(
                'No hay cinco titulares configurados.',
                style: TextStyle(color: _tournamentMuted),
              )
            else
              ...active.map((id) {
                final player = team.players.firstWhere(
                  (player) => player.id == id,
                );
                return _activePlayerTile(player, team, color);
              }),
            if (bench.isNotEmpty) ...[
              const Divider(),
              const Text(
                'BANCA · TOCA SUSTITUIR DESDE UN JUGADOR EN CANCHA',
                style: TextStyle(
                  color: _tournamentMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              ...bench.map(
                (player) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    game.fouledOutPlayerIds.contains(player.id)
                        ? Icons.block
                        : Icons.airline_seat_recline_extra,
                    color:
                        game.fouledOutPlayerIds.contains(player.id)
                            ? Colors.redAccent
                            : _tournamentMuted,
                  ),
                  title: Text(player.displayName),
                  subtitle:
                      game.fouledOutPlayerIds.contains(player.id)
                          ? Text(
                            game.lineFor(player.id).technicalFouls >= 2
                                ? 'FUERA POR 2 TÉCNICAS'
                                : 'FUERA POR ${tournament.playerFoulLimit} FALTAS',
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                          : _played(team.id, player.id)
                          ? Text(
                            _lineSummary(player.id),
                            style: const TextStyle(color: _tournamentMuted),
                          )
                          : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _played(String teamId, String playerId) =>
      game.playedPlayersFor(teamId).contains(playerId);

  String _lineSummary(String playerId) {
    final line = game.lineFor(playerId);
    return '${line.points} PTS · ${line.rebounds} REB · '
        '${line.assists} AST · ${line.threes} 3PT · ${line.personalFouls} FP · '
        '${line.technicalFouls} TEC';
  }

  Widget _activePlayerTile(
    TournamentPlayer player,
    TournamentTeam team,
    Color color,
  ) {
    final line = game.lineFor(player.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: _tournamentBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  player.displayName,
                  style: TextStyle(color: color, fontWeight: FontWeight.bold),
                ),
              ),
              if (!game.finished)
                TextButton.icon(
                  onPressed:
                      _canRecordStats
                          ? () => _substitute(team.id, player.id)
                          : null,
                  icon: const Icon(Icons.swap_horiz, size: 16),
                  label: const Text('Sustituir'),
                  style: TextButton.styleFrom(
                    foregroundColor: color,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              _statValuePill('PTS', line.points),
              _statValuePill('3PT', line.threes),
              _statValuePill('REB', line.rebounds),
              _statValuePill('AST', line.assists),
              _statValuePill('ROB', line.steals),
              _statValuePill('PERD', line.turnovers),
              _statValuePill('TAP', line.blocks),
              _statValuePill('FP', line.personalFouls),
              _statValuePill('TEC', line.technicalFouls),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statValuePill(String label, int value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    decoration: BoxDecoration(
      color: _tournamentSurface,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      '$label $value',
      style: const TextStyle(fontSize: 11, color: _tournamentMuted),
    ),
  );
}

TournamentTeam? _tournamentChampion(Tournament tournament) {
  final championId = tournamentChampionId(tournament);
  return championId == null ? null : tournament.team(championId);
}

var _tournamentUiIdSequence = 0;

String _newTournamentUiId() =>
    '${DateTime.now().microsecondsSinceEpoch}-${_tournamentUiIdSequence++}';
