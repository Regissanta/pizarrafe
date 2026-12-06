import 'package:flutter_test/flutter_test.dart';
import 'package:liga_pizarra/main.dart';
import 'package:liga_pizarra/tournament.dart';
import 'package:liga_pizarra/tournament_ui.dart';
import 'package:material_ui/material_ui.dart';

Tournament _tournament(
  List<TournamentTeam> teams, {
  int gamesPerTeam = 1,
  int playoffTeams = 2,
}) => Tournament(
  id: 't1',
  name: 'Torneo de prueba',
  rosterLimit: 12,
  gamesPerTeam: gamesPerTeam,
  playoffTeams: playoffTeams,
  playoffBestOf: 1,
  finalBestOf: 1,
  targetPoints: 21,
  playerFoulLimit: 2,
  teamFoulLimit: 2,
  teams: teams,
);

TournamentTeam _team(String id, int seed) => TournamentTeam(
  id: id,
  name: 'Equipo $id',
  players: List.generate(
    5,
    (index) =>
        TournamentPlayer(id: '$id-player-$index', name: 'Jugador $seed-$index'),
  ),
);

void main() {
  test('player numbers persist and legacy players load without a number', () {
    final leaguePlayer = Player.fromJson({'id': 'league-1', 'name': 'Ana'});
    final tournamentPlayer = TournamentPlayer.fromJson({
      'id': 'tournament-1',
      'name': 'Luis',
      'number': '00',
    });

    expect(leaguePlayer.number, isEmpty);
    expect(tournamentPlayer.number, '00');
    expect(
      TournamentPlayer.fromJson(tournamentPlayer.toJson()).displayName,
      '#00 · Luis',
    );
    expect(
      Player(id: 'league-2', name: 'Ana', number: '7').toJson()['number'],
      '7',
    );
  });

  test('period team fouls reset while personal fouls carry over', () {
    final home = _team('home', 1);
    final game = TournamentGame(
      id: 'game',
      homeTeamId: home.id,
      awayTeamId: 'away',
      stage: 'regular',
      round: 1,
    )..homeActivePlayerIds = [home.players.first.id];
    final playerId = home.players.first.id;

    expect(
      game.addPersonalFoul(playerId: playerId, teamId: home.id, limit: 2),
      isFalse,
    );
    expect(game.teamFoulsFor(home.id), 1);

    game.currentPeriod = 2;
    expect(game.teamFoulsFor(home.id), 0);
    expect(
      game.addPersonalFoul(playerId: playerId, teamId: home.id, limit: 2),
      isTrue,
    );
    expect(game.lineFor(playerId).personalFouls, 2);
    expect(game.fouledOutPlayerIds, contains(playerId));
    expect(game.activePlayersFor(home.id), isEmpty);
  });

  test('a second technical foul ejects a player for the game', () {
    final home = _team('home', 1);
    final playerId = home.players.first.id;
    final game = TournamentGame(
      id: 'game',
      homeTeamId: home.id,
      awayTeamId: 'away',
      stage: 'regular',
      round: 1,
    )..homeActivePlayerIds = [playerId];

    expect(game.addTechnicalFoul(playerId: playerId, teamId: home.id), isFalse);
    expect(game.addTechnicalFoul(playerId: playerId, teamId: home.id), isTrue);
    expect(game.lineFor(playerId).technicalFouls, 2);
    expect(game.activePlayersFor(home.id), isEmpty);
    expect(game.addTechnicalFoul(playerId: playerId, teamId: home.id), isFalse);
    expect(game.lineFor(playerId).technicalFouls, 2);
  });

  test('regular schedule and standings are independent tournament data', () {
    final tournament = _tournament([
      _team('a', 1),
      _team('b', 2),
      _team('c', 3),
      _team('d', 4),
    ]);

    final fixtures = generateRegularFixtures(tournament);
    expect(fixtures, hasLength(2));
    expect(fixtures.every((game) => game.stage == 'regular'), isTrue);

    final firstGame =
        fixtures.first
          ..homeScore = 10
          ..awayScore = 8
          ..finished = true;
    tournament.games.add(firstGame);
    final standings = tournamentStandings(tournament);
    expect(standings.first.team.id, firstGame.homeTeamId);
    expect(gamesBehind(standings.first, standings[1]), 0.5);
  });

  test('playoff bracket pairs the best record with the lowest qualifier', () {
    final tournament = _tournament(
      [_team('a', 1), _team('b', 2), _team('c', 3), _team('d', 4)],
      gamesPerTeam: 3,
      playoffTeams: 4,
    );
    tournament.games.addAll(generateRegularFixtures(tournament));
    final strength = {'a': 4, 'b': 3, 'c': 2, 'd': 1};
    for (final game in tournament.games) {
      game.finished = true;
      if (strength[game.homeTeamId]! > strength[game.awayTeamId]!) {
        game.homeScore = 10;
        game.awayScore = 1;
      } else {
        game.homeScore = 1;
        game.awayScore = 10;
      }
    }

    final standings = tournamentStandings(tournament);
    createTournamentPlayoffs(tournament);

    expect(tournament.series, hasLength(2));
    expect(tournament.series.first.firstTeamId, standings.first.team.id);
    expect(tournament.series.first.secondTeamId, standings.last.team.id);
    expect(tournament.series.last.firstTeamId, standings[1].team.id);
    expect(tournament.series.last.secondTeamId, standings[2].team.id);
  });

  testWidgets('a timed game remains open for stats after regulation expires', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final home = _team('home', 1);
    home.players.first.number = '23';
    final away = _team('away', 2);
    final tournament = _tournament([home, away]);
    final game =
        TournamentGame(
            id: 'timed-game',
            homeTeamId: home.id,
            awayTeamId: away.id,
            stage: 'regular',
            round: 1,
          )
          ..homeScore = 8
          ..awayScore = 6
          ..currentPeriod = 4
          ..remainingSeconds = 1
          ..homeActivePlayerIds =
              home.players.map((player) => player.id).toList()
          ..awayActivePlayerIds =
              away.players.map((player) => player.id).toList();

    await tester.pumpWidget(
      MaterialApp(
        home: TournamentGamePage(
          tournament: tournament,
          game: game,
          onChanged: () async {},
        ),
      ),
    );
    await tester.ensureVisible(find.text('Iniciar reloj'));
    await tester.tap(find.text('Iniciar reloj'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(game.periodEnded, isTrue);
    expect(game.finished, isFalse);
    await tester.tap(find.byKey(const ValueKey('home-rebounds-stat-button')));
    await tester.pumpAndSettle();
    expect(find.text('#23 · ${home.players.first.name}'), findsWidgets);
    await tester.tap(find.text(home.players.first.displayName).last);
    await tester.pumpAndSettle();

    expect(game.lineFor(home.players.first.id).rebounds, 1);
    expect(game.finished, isFalse);
  });

  testWidgets('the start screen separates leagues from tournaments', (
    tester,
  ) async {
    await tester.pumpWidget(const AppModeSelector());

    expect(find.text('Ligas'), findsOneWidget);
    expect(find.text('Torneos'), findsOneWidget);
  });
}
