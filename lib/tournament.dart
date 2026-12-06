import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class TournamentPlayer {
  TournamentPlayer({required this.id, required this.name, this.number = ''});

  final String id;
  String name;
  String number;

  String get displayName => number.isEmpty ? name : '#$number · $name';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'number': number,
  };

  factory TournamentPlayer.fromJson(Map<String, dynamic> json) =>
      TournamentPlayer(
        id: json['id'] as String,
        name: json['name'] as String,
        number: json['number'] as String? ?? '',
      );
}

class TournamentTeam {
  TournamentTeam({
    required this.id,
    required this.name,
    List<TournamentPlayer>? players,
  }) : players = players ?? [];

  final String id;
  String name;
  List<TournamentPlayer> players;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'players': players.map((player) => player.toJson()).toList(),
  };

  factory TournamentTeam.fromJson(Map<String, dynamic> json) => TournamentTeam(
    id: json['id'] as String,
    name: json['name'] as String,
    players:
        (json['players'] as List? ?? [])
            .map(
              (item) => TournamentPlayer.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
  );
}

class TournamentStatLine {
  TournamentStatLine({required this.playerId});

  final String playerId;
  int points = 0;
  int rebounds = 0;
  int assists = 0;
  int threes = 0;
  int steals = 0;
  int turnovers = 0;
  int blocks = 0;
  int personalFouls = 0;
  int technicalFouls = 0;

  int value(String category) => switch (category) {
    'points' => points,
    'rebounds' => rebounds,
    'assists' => assists,
    'threes' => threes,
    'steals' => steals,
    'turnovers' => turnovers,
    'blocks' => blocks,
    'personalFouls' => personalFouls,
    'technicalFouls' => technicalFouls,
    _ => 0,
  };

  void increment(String category, [int amount = 1]) {
    switch (category) {
      case 'points':
        points += amount;
      case 'rebounds':
        rebounds += amount;
      case 'assists':
        assists += amount;
      case 'threes':
        threes += amount;
      case 'steals':
        steals += amount;
      case 'turnovers':
        turnovers += amount;
      case 'blocks':
        blocks += amount;
      case 'personalFouls':
        personalFouls += amount;
      case 'technicalFouls':
        technicalFouls += amount;
    }
  }

  Map<String, dynamic> toJson() => {
    'playerId': playerId,
    'points': points,
    'rebounds': rebounds,
    'assists': assists,
    'threes': threes,
    'steals': steals,
    'turnovers': turnovers,
    'blocks': blocks,
    'personalFouls': personalFouls,
    'technicalFouls': technicalFouls,
  };

  factory TournamentStatLine.fromJson(Map<String, dynamic> json) {
    final line = TournamentStatLine(playerId: json['playerId'] as String);
    line.points = json['points'] as int? ?? 0;
    line.rebounds = json['rebounds'] as int? ?? 0;
    line.assists = json['assists'] as int? ?? 0;
    line.threes = json['threes'] as int? ?? 0;
    line.steals = json['steals'] as int? ?? 0;
    line.turnovers = json['turnovers'] as int? ?? 0;
    line.blocks = json['blocks'] as int? ?? 0;
    line.personalFouls = json['personalFouls'] as int? ?? 0;
    line.technicalFouls = json['technicalFouls'] as int? ?? 0;
    return line;
  }
}

class TournamentFoul {
  TournamentFoul({
    required this.playerId,
    required this.teamId,
    required this.period,
  });

  final String playerId;
  final String teamId;
  final int period;

  Map<String, dynamic> toJson() => {
    'playerId': playerId,
    'teamId': teamId,
    'period': period,
  };

  factory TournamentFoul.fromJson(Map<String, dynamic> json) => TournamentFoul(
    playerId: json['playerId'] as String,
    teamId: json['teamId'] as String,
    period: json['period'] as int,
  );
}

class TournamentGame {
  TournamentGame({
    required this.id,
    required this.homeTeamId,
    required this.awayTeamId,
    required this.stage,
    required this.round,
    this.seriesId,
  });

  final String id;
  final String homeTeamId;
  final String awayTeamId;
  final String stage;
  final int round;
  final String? seriesId;
  int homeScore = 0;
  int awayScore = 0;
  int remainingSeconds = 0;
  int currentPeriod = 1;
  bool running = false;
  bool periodEnded = false;
  bool finished = false;
  List<String> homeActivePlayerIds = [];
  List<String> awayActivePlayerIds = [];
  List<String> homePlayedPlayerIds = [];
  List<String> awayPlayedPlayerIds = [];
  List<int> homeTeamFoulsByPeriod = [];
  List<int> awayTeamFoulsByPeriod = [];
  List<String> fouledOutPlayerIds = [];
  List<TournamentFoul> foulRecords = [];
  List<TournamentStatLine> lines = [];

  TournamentStatLine lineFor(String playerId) {
    for (final line in lines) {
      if (line.playerId == playerId) return line;
    }
    final line = TournamentStatLine(playerId: playerId);
    lines.add(line);
    return line;
  }

  List<String> playedPlayersFor(String teamId) =>
      teamId == homeTeamId ? homePlayedPlayerIds : awayPlayedPlayerIds;

  List<String> activePlayersFor(String teamId) =>
      teamId == homeTeamId ? homeActivePlayerIds : awayActivePlayerIds;

  List<int> teamFoulsByPeriodFor(String teamId) =>
      teamId == homeTeamId ? homeTeamFoulsByPeriod : awayTeamFoulsByPeriod;

  int teamFoulsFor(String teamId, {int? period}) {
    final fouls = teamFoulsByPeriodFor(teamId);
    final index = (period ?? currentPeriod) - 1;
    return index >= 0 && index < fouls.length ? fouls[index] : 0;
  }

  bool isOvertime(int regulationPeriods) => currentPeriod > regulationPeriods;

  bool addPersonalFoul({
    required String playerId,
    required String teamId,
    required int limit,
  }) {
    if (fouledOutPlayerIds.contains(playerId)) return false;
    final line = lineFor(playerId);
    line.personalFouls++;
    final teamFouls = teamFoulsByPeriodFor(teamId);
    while (teamFouls.length < currentPeriod) {
      teamFouls.add(0);
    }
    teamFouls[currentPeriod - 1]++;
    foulRecords.add(
      TournamentFoul(playerId: playerId, teamId: teamId, period: currentPeriod),
    );
    if (line.personalFouls < limit) return false;
    fouledOutPlayerIds.add(playerId);
    activePlayersFor(teamId).remove(playerId);
    return true;
  }

  bool addTechnicalFoul({required String playerId, required String teamId}) {
    if (fouledOutPlayerIds.contains(playerId)) return false;
    final line = lineFor(playerId);
    line.technicalFouls++;
    if (line.technicalFouls < 2) return false;
    fouledOutPlayerIds.add(playerId);
    activePlayersFor(teamId).remove(playerId);
    return true;
  }

  void correctPersonalFoul({required String playerId, required String teamId}) {
    final line = lineFor(playerId);
    if (line.personalFouls == 0) return;
    line.personalFouls--;
    for (var index = foulRecords.length - 1; index >= 0; index--) {
      final foul = foulRecords[index];
      if (foul.playerId != playerId || foul.teamId != teamId) continue;
      foulRecords.removeAt(index);
      final teamFouls = teamFoulsByPeriodFor(teamId);
      final periodIndex = foul.period - 1;
      if (periodIndex >= 0 &&
          periodIndex < teamFouls.length &&
          teamFouls[periodIndex] > 0) {
        teamFouls[periodIndex]--;
      }
      break;
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'homeTeamId': homeTeamId,
    'awayTeamId': awayTeamId,
    'stage': stage,
    'round': round,
    'seriesId': seriesId,
    'homeScore': homeScore,
    'awayScore': awayScore,
    'remainingSeconds': remainingSeconds,
    'currentPeriod': currentPeriod,
    'running': running,
    'periodEnded': periodEnded,
    'finished': finished,
    'homeActivePlayerIds': homeActivePlayerIds,
    'awayActivePlayerIds': awayActivePlayerIds,
    'homePlayedPlayerIds': homePlayedPlayerIds,
    'awayPlayedPlayerIds': awayPlayedPlayerIds,
    'homeTeamFoulsByPeriod': homeTeamFoulsByPeriod,
    'awayTeamFoulsByPeriod': awayTeamFoulsByPeriod,
    'fouledOutPlayerIds': fouledOutPlayerIds,
    'foulRecords': foulRecords.map((record) => record.toJson()).toList(),
    'lines': lines.map((line) => line.toJson()).toList(),
  };

  factory TournamentGame.fromJson(Map<String, dynamic> json) {
    final game = TournamentGame(
      id: json['id'] as String,
      homeTeamId: json['homeTeamId'] as String,
      awayTeamId: json['awayTeamId'] as String,
      stage: json['stage'] as String? ?? 'regular',
      round: json['round'] as int? ?? 1,
      seriesId: json['seriesId'] as String?,
    );
    game.homeScore = json['homeScore'] as int? ?? 0;
    game.awayScore = json['awayScore'] as int? ?? 0;
    game.remainingSeconds = json['remainingSeconds'] as int? ?? 0;
    game.currentPeriod = json['currentPeriod'] as int? ?? 1;
    game.running = false;
    game.periodEnded = json['periodEnded'] as bool? ?? false;
    game.finished = json['finished'] as bool? ?? false;
    game.homeActivePlayerIds = List<String>.from(
      json['homeActivePlayerIds'] as List? ?? [],
    );
    game.awayActivePlayerIds = List<String>.from(
      json['awayActivePlayerIds'] as List? ?? [],
    );
    game.homePlayedPlayerIds = List<String>.from(
      json['homePlayedPlayerIds'] as List? ?? [],
    );
    game.awayPlayedPlayerIds = List<String>.from(
      json['awayPlayedPlayerIds'] as List? ?? [],
    );
    game.homeTeamFoulsByPeriod = List<int>.from(
      json['homeTeamFoulsByPeriod'] as List? ?? [],
    );
    game.awayTeamFoulsByPeriod = List<int>.from(
      json['awayTeamFoulsByPeriod'] as List? ?? [],
    );
    game.fouledOutPlayerIds = List<String>.from(
      json['fouledOutPlayerIds'] as List? ?? [],
    );
    game.foulRecords =
        (json['foulRecords'] as List? ?? [])
            .map(
              (item) => TournamentFoul.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
    game.lines =
        (json['lines'] as List? ?? [])
            .map(
              (item) => TournamentStatLine.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
    return game;
  }
}

class TournamentSeries {
  TournamentSeries({
    required this.id,
    required this.stage,
    required this.round,
    required this.firstTeamId,
    required this.secondTeamId,
    required this.firstSeed,
    required this.secondSeed,
    required this.bestOf,
  });

  final String id;
  final String stage;
  final int round;
  final String firstTeamId;
  final String secondTeamId;
  final int firstSeed;
  final int secondSeed;
  final int bestOf;
  List<String> gameIds = [];

  int get winsRequired => bestOf ~/ 2 + 1;

  Map<String, dynamic> toJson() => {
    'id': id,
    'stage': stage,
    'round': round,
    'firstTeamId': firstTeamId,
    'secondTeamId': secondTeamId,
    'firstSeed': firstSeed,
    'secondSeed': secondSeed,
    'bestOf': bestOf,
    'gameIds': gameIds,
  };

  factory TournamentSeries.fromJson(Map<String, dynamic> json) {
    final series = TournamentSeries(
      id: json['id'] as String,
      stage: json['stage'] as String,
      round: json['round'] as int,
      firstTeamId: json['firstTeamId'] as String,
      secondTeamId: json['secondTeamId'] as String,
      firstSeed: json['firstSeed'] as int,
      secondSeed: json['secondSeed'] as int,
      bestOf: json['bestOf'] as int,
    );
    series.gameIds = List<String>.from(json['gameIds'] as List? ?? []);
    return series;
  }
}

class Tournament {
  Tournament({
    required this.id,
    required this.name,
    required this.rosterLimit,
    required this.gamesPerTeam,
    required this.playoffTeams,
    required this.playoffBestOf,
    required this.finalBestOf,
    required this.targetPoints,
    this.mode = 'time',
    this.durationSeconds = 600,
    this.periodCount = 4,
    this.periodMinutes = 12,
    this.playerFoulLimit = 5,
    this.teamFoulLimit = 8,
    this.overtimeMinutes = 5,
    required this.teams,
    List<TournamentPlayer>? players,
    List<TournamentGame>? games,
    List<TournamentSeries>? series,
    this.regularMvpPlayerId,
    this.finalMvpPlayerId,
  }) : games = games ?? [],
       series = series ?? [],
       players = players ?? [] {
    for (final team in teams) {
      team.players =
          team.players.map((member) {
            for (final player in this.players) {
              if (player.id == member.id) return player;
            }
            this.players.add(member);
            return member;
          }).toList();
    }
  }

  final String id;
  String name;
  final int rosterLimit;
  final int gamesPerTeam;
  final int playoffTeams;
  final int playoffBestOf;
  final int finalBestOf;
  final int targetPoints;
  final String mode;
  final int durationSeconds;
  final int periodCount;
  final int periodMinutes;
  final int playerFoulLimit;
  final int teamFoulLimit;
  final int overtimeMinutes;
  final List<TournamentTeam> teams;
  final List<TournamentPlayer> players;
  final List<TournamentGame> games;
  final List<TournamentSeries> series;
  String? regularMvpPlayerId;
  String? finalMvpPlayerId;

  TournamentTeam team(String id) => teams.firstWhere((team) => team.id == id);

  TournamentPlayer player(String id) =>
      players.firstWhere((player) => player.id == id);

  int secondsForPeriod(int period) =>
      (period > periodCount ? overtimeMinutes : periodMinutes) * 60;

  TournamentGame game(String id) => games.firstWhere((game) => game.id == id);

  TournamentSeries seriesFor(String id) =>
      series.firstWhere((item) => item.id == id);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'rosterLimit': rosterLimit,
    'gamesPerTeam': gamesPerTeam,
    'playoffTeams': playoffTeams,
    'playoffBestOf': playoffBestOf,
    'finalBestOf': finalBestOf,
    'targetPoints': targetPoints,
    'mode': mode,
    'durationSeconds': durationSeconds,
    'periodCount': periodCount,
    'periodMinutes': periodMinutes,
    'playerFoulLimit': playerFoulLimit,
    'teamFoulLimit': teamFoulLimit,
    'overtimeMinutes': overtimeMinutes,
    'teams': teams.map((team) => team.toJson()).toList(),
    'players': players.map((player) => player.toJson()).toList(),
    'games': games.map((game) => game.toJson()).toList(),
    'series': series.map((series) => series.toJson()).toList(),
    'regularMvpPlayerId': regularMvpPlayerId,
    'finalMvpPlayerId': finalMvpPlayerId,
  };

  factory Tournament.fromJson(Map<String, dynamic> json) => Tournament(
    id: json['id'] as String,
    name: json['name'] as String,
    rosterLimit: json['rosterLimit'] as int,
    gamesPerTeam: json['gamesPerTeam'] as int,
    playoffTeams: json['playoffTeams'] as int,
    playoffBestOf: json['playoffBestOf'] as int,
    finalBestOf: json['finalBestOf'] as int,
    targetPoints: json['targetPoints'] as int? ?? 21,
    mode:
        json['periodCount'] == null
            ? 'time'
            : json['mode'] as String? ?? 'time',
    durationSeconds: json['durationSeconds'] as int? ?? 600,
    periodCount: json['periodCount'] as int? ?? 4,
    periodMinutes: json['periodMinutes'] as int? ?? 12,
    playerFoulLimit: json['playerFoulLimit'] as int? ?? 5,
    teamFoulLimit: json['teamFoulLimit'] as int? ?? 8,
    overtimeMinutes: json['overtimeMinutes'] as int? ?? 5,
    teams:
        (json['teams'] as List)
            .map(
              (item) => TournamentTeam.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
    players:
        (json['players'] as List? ?? [])
            .map(
              (item) => TournamentPlayer.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
    games:
        (json['games'] as List? ?? [])
            .map(
              (item) => TournamentGame.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
    series:
        (json['series'] as List? ?? [])
            .map(
              (item) => TournamentSeries.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList(),
    regularMvpPlayerId: json['regularMvpPlayerId'] as String?,
    finalMvpPlayerId: json['finalMvpPlayerId'] as String?,
  );
}

class TournamentStanding {
  TournamentStanding(this.team);

  final TournamentTeam team;
  int wins = 0;
  int losses = 0;
  int pointsFor = 0;
  int pointsAgainst = 0;

  int get pointDifferential => pointsFor - pointsAgainst;
  int get gamesPlayed => wins + losses;
  double get winningPercentage => gamesPlayed == 0 ? 0 : wins / gamesPlayed;
}

class TournamentPlayerAggregate {
  TournamentPlayerAggregate(this.player);

  final TournamentPlayer player;
  int games = 0;
  int points = 0;
  int rebounds = 0;
  int assists = 0;
  int threes = 0;
  int steals = 0;
  int turnovers = 0;
  int blocks = 0;
  int personalFouls = 0;
  int technicalFouls = 0;

  int value(String category) => switch (category) {
    'points' => points,
    'rebounds' => rebounds,
    'assists' => assists,
    'threes' => threes,
    'steals' => steals,
    'turnovers' => turnovers,
    'blocks' => blocks,
    'personalFouls' => personalFouls,
    'technicalFouls' => technicalFouls,
    _ => 0,
  };

  double average(String category) => games == 0 ? 0 : value(category) / games;

  int get rating =>
      points +
      rebounds +
      assists +
      steals +
      blocks -
      turnovers -
      personalFouls -
      technicalFouls;

  double get ratingPerGame => games == 0 ? 0 : rating / games;
}

class TournamentRepository {
  static const storageKey = 'pizarra_tournaments_v1';

  Future<List<Tournament>> load() async {
    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString(storageKey);
    if (encoded == null) return [];
    final decoded = jsonDecode(encoded);
    if (decoded is! List) {
      throw const FormatException('El archivo local de torneos no es válido.');
    }
    return decoded
        .map(
          (item) => Tournament.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<void> save(List<Tournament> tournaments) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      storageKey,
      jsonEncode(tournaments.map((tournament) => tournament.toJson()).toList()),
    );
    if (!saved) {
      throw StateError(
        'No se pudieron guardar los torneos en este dispositivo.',
      );
    }
  }
}

List<TournamentStanding> tournamentStandings(Tournament tournament) {
  final standings = {
    for (final team in tournament.teams) team.id: TournamentStanding(team),
  };
  for (final game in tournament.games.where(
    (game) => game.stage == 'regular' && game.finished,
  )) {
    final home = standings[game.homeTeamId]!;
    final away = standings[game.awayTeamId]!;
    home.pointsFor += game.homeScore;
    home.pointsAgainst += game.awayScore;
    away.pointsFor += game.awayScore;
    away.pointsAgainst += game.homeScore;
    if (game.homeScore > game.awayScore) {
      home.wins++;
      away.losses++;
    } else {
      away.wins++;
      home.losses++;
    }
  }
  final ordered =
      standings.values.toList()..sort((first, second) {
        final percentage = second.winningPercentage.compareTo(
          first.winningPercentage,
        );
        if (percentage != 0) return percentage;
        final wins = second.wins.compareTo(first.wins);
        if (wins != 0) return wins;
        final difference = second.pointDifferential.compareTo(
          first.pointDifferential,
        );
        if (difference != 0) return difference;
        final points = second.pointsFor.compareTo(first.pointsFor);
        if (points != 0) return points;
        return first.team.name.toLowerCase().compareTo(
          second.team.name.toLowerCase(),
        );
      });
  return ordered;
}

double gamesBehind(TournamentStanding leader, TournamentStanding team) {
  final difference =
      (leader.wins - team.wins + team.losses - leader.losses) / 2;
  return difference < 0 ? 0 : difference;
}

List<TournamentPlayerAggregate> tournamentLeaders(
  Tournament tournament,
  String stage,
  String category,
) {
  final players = {
    for (final team in tournament.teams)
      for (final player in team.players)
        player.id: TournamentPlayerAggregate(player),
  };
  for (final game in tournament.games.where(
    (game) => game.finished && (stage == 'all' || game.stage == stage),
  )) {
    final played = {...game.homePlayedPlayerIds, ...game.awayPlayedPlayerIds};
    for (final playerId in played) {
      final aggregate = players[playerId];
      if (aggregate == null) continue;
      aggregate.games++;
      final line = game.lineFor(playerId);
      aggregate.points += line.points;
      aggregate.rebounds += line.rebounds;
      aggregate.assists += line.assists;
      aggregate.threes += line.threes;
      aggregate.steals += line.steals;
      aggregate.turnovers += line.turnovers;
      aggregate.blocks += line.blocks;
      aggregate.personalFouls += line.personalFouls;
      aggregate.technicalFouls += line.technicalFouls;
    }
  }
  final ordered =
      players.values.toList()..sort((first, second) {
        final value = second.value(category).compareTo(first.value(category));
        if (value != 0) return value;
        return first.player.name.toLowerCase().compareTo(
          second.player.name.toLowerCase(),
        );
      });
  return ordered;
}

List<TournamentPlayerAggregate> tournamentMvpCandidates(
  Tournament tournament,
  String stage,
) {
  final candidates =
      tournamentLeaders(
          tournament,
          stage,
          'points',
        ).where((player) => player.games > 0).toList()
        ..sort((first, second) {
          final rating = second.ratingPerGame.compareTo(first.ratingPerGame);
          if (rating != 0) return rating;
          return first.player.name.toLowerCase().compareTo(
            second.player.name.toLowerCase(),
          );
        });
  return candidates;
}

List<TournamentGame> generateRegularFixtures(Tournament tournament) {
  final teamCount = tournament.teams.length;
  if (teamCount < 2) {
    throw ArgumentError('El torneo necesita al menos 2 equipos.');
  }
  if (tournament.teams.any((team) => team.players.length < 5)) {
    throw ArgumentError('Cada equipo debe tener al menos 5 jugadores.');
  }
  if (tournament.teams.any((team) => team.name.trim().isEmpty)) {
    throw ArgumentError('Asigna un nombre a todos los equipos.');
  }
  if (tournament.teams
          .map((team) => team.name.trim().toLowerCase())
          .toSet()
          .length !=
      teamCount) {
    throw ArgumentError('Los nombres de los equipos deben ser distintos.');
  }
  if (tournament.gamesPerTeam < 1 ||
      teamCount * tournament.gamesPerTeam % 2 != 0) {
    throw ArgumentError(
      'La cantidad de juegos por equipo no permite un calendario equilibrado.',
    );
  }

  final matchups = <(String, String)>[];
  final teams = tournament.teams;
  final fullRoundsPerCycle = teamCount - 1;
  final fullCycles = tournament.gamesPerTeam ~/ fullRoundsPerCycle;
  final remainingRounds = tournament.gamesPerTeam % fullRoundsPerCycle;

  if (teamCount.isEven) {
    final rounds = _roundRobinRounds(teams);
    for (var cycle = 0; cycle < fullCycles; cycle++) {
      for (final round in rounds) {
        matchups.addAll(round);
      }
    }
    for (var round = 0; round < remainingRounds; round++) {
      matchups.addAll(rounds[round]);
    }
  } else {
    for (var cycle = 0; cycle < fullCycles; cycle++) {
      for (var first = 0; first < teamCount; first++) {
        for (var second = first + 1; second < teamCount; second++) {
          matchups.add((teams[first].id, teams[second].id));
        }
      }
    }
    for (var offset = 1; offset <= remainingRounds ~/ 2; offset++) {
      for (var first = 0; first < teamCount; first++) {
        final second = (first + offset) % teamCount;
        if (first < second) {
          matchups.add((teams[first].id, teams[second].id));
        } else {
          matchups.add((teams[second].id, teams[first].id));
        }
      }
    }
  }

  final rounds = <Set<String>>[];
  final games = <TournamentGame>[];
  for (var index = 0; index < matchups.length; index++) {
    final (firstId, secondId) = matchups[index];
    var round = rounds.indexWhere(
      (teamsInRound) =>
          !teamsInRound.contains(firstId) && !teamsInRound.contains(secondId),
    );
    if (round == -1) {
      round = rounds.length;
      rounds.add({});
    }
    rounds[round]
      ..add(firstId)
      ..add(secondId);
    final homeFirst = index.isEven;
    games.add(
      TournamentGame(
        id: _newTournamentId(),
        homeTeamId: homeFirst ? firstId : secondId,
        awayTeamId: homeFirst ? secondId : firstId,
        stage: 'regular',
        round: round + 1,
      ),
    );
  }
  return games;
}

List<List<(String, String)>> _roundRobinRounds(List<TournamentTeam> teams) {
  final rotation = teams.map((team) => team.id).toList();
  final rounds = <List<(String, String)>>[];
  for (var round = 0; round < rotation.length - 1; round++) {
    final matchups = <(String, String)>[];
    for (var index = 0; index < rotation.length ~/ 2; index++) {
      matchups.add((rotation[index], rotation[rotation.length - 1 - index]));
    }
    rounds.add(matchups);
    rotation.insert(1, rotation.removeLast());
  }
  return rounds;
}

void createTournamentPlayoffs(Tournament tournament) {
  if (tournament.games.any(
    (game) => game.stage == 'regular' && !game.finished,
  )) {
    throw StateError('Completa todos los partidos de la temporada regular.');
  }
  if (tournament.series.isNotEmpty) {
    throw StateError('Los playoffs de este torneo ya fueron creados.');
  }
  final standings = tournamentStandings(tournament);
  if (tournament.playoffTeams > standings.length ||
      tournament.playoffTeams < 2 ||
      tournament.playoffTeams & (tournament.playoffTeams - 1) != 0) {
    throw StateError('La cantidad de equipos de playoffs no es válida.');
  }
  final seeds =
      standings
          .take(tournament.playoffTeams)
          .map((standing) => standing.team)
          .toList();
  if (seeds.length == 2) {
    _addSeries(
      tournament,
      stage: 'final',
      round: 1,
      first: seeds.first,
      second: seeds.last,
      firstSeed: 1,
      secondSeed: 2,
      bestOf: tournament.finalBestOf,
    );
    return;
  }
  for (var index = 0; index < seeds.length ~/ 2; index++) {
    _addSeries(
      tournament,
      stage: 'playoff',
      round: 1,
      first: seeds[index],
      second: seeds[seeds.length - 1 - index],
      firstSeed: index + 1,
      secondSeed: seeds.length - index,
      bestOf: tournament.playoffBestOf,
    );
  }
}

void advanceTournamentSeries(Tournament tournament, String seriesId) {
  final series = tournament.seriesFor(seriesId);
  final wins = _seriesWins(tournament, series);
  if (wins[series.firstTeamId]! >= series.winsRequired ||
      wins[series.secondTeamId]! >= series.winsRequired) {
    return;
  }
  final nextNumber = series.gameIds.length + 1;
  final game = TournamentGame(
    id: _newTournamentId(),
    homeTeamId: nextNumber.isEven ? series.secondTeamId : series.firstTeamId,
    awayTeamId: nextNumber.isEven ? series.firstTeamId : series.secondTeamId,
    stage: series.stage,
    round: series.round,
    seriesId: series.id,
  );
  tournament.games.add(game);
  series.gameIds.add(game.id);
}

void advanceTournamentBracket(Tournament tournament, String seriesId) {
  final series = tournament.seriesFor(seriesId);
  if (series.stage == 'final') return;
  final roundSeries =
      tournament.series
          .where(
            (item) => item.stage == 'playoff' && item.round == series.round,
          )
          .toList();
  if (roundSeries.any((item) => _seriesWinner(tournament, item) == null)) {
    return;
  }
  final winners =
      roundSeries
          .map(
            (item) => (
              team: tournament.team(_seriesWinner(tournament, item)!),
              seed:
                  _seriesWinner(tournament, item) == item.firstTeamId
                      ? item.firstSeed
                      : item.secondSeed,
            ),
          )
          .toList()
        ..sort((first, second) => first.seed.compareTo(second.seed));
  if (winners.length == 2) {
    _addSeries(
      tournament,
      stage: 'final',
      round: 1,
      first: winners[0].team,
      second: winners[1].team,
      firstSeed: winners[0].seed,
      secondSeed: winners[1].seed,
      bestOf: tournament.finalBestOf,
    );
    return;
  }
  final nextRound = series.round + 1;
  for (var index = 0; index < winners.length ~/ 2; index++) {
    _addSeries(
      tournament,
      stage: 'playoff',
      round: nextRound,
      first: winners[index].team,
      second: winners[winners.length - 1 - index].team,
      firstSeed: winners[index].seed,
      secondSeed: winners[winners.length - 1 - index].seed,
      bestOf: tournament.playoffBestOf,
    );
  }
}

String? tournamentChampionId(Tournament tournament) {
  final finals =
      tournament.series.where((series) => series.stage == 'final').toList();
  if (finals.isEmpty) return null;
  final finalSeries = finals.last;
  return _seriesWinner(tournament, finalSeries);
}

void _addSeries(
  Tournament tournament, {
  required String stage,
  required int round,
  required TournamentTeam first,
  required TournamentTeam second,
  required int firstSeed,
  required int secondSeed,
  required int bestOf,
}) {
  final id = _newTournamentId();
  final series = TournamentSeries(
    id: id,
    stage: stage,
    round: round,
    firstTeamId: first.id,
    secondTeamId: second.id,
    firstSeed: firstSeed,
    secondSeed: secondSeed,
    bestOf: bestOf,
  );
  final game = TournamentGame(
    id: _newTournamentId(),
    homeTeamId: first.id,
    awayTeamId: second.id,
    stage: stage,
    round: round,
    seriesId: id,
  );
  series.gameIds.add(game.id);
  tournament.series.add(series);
  tournament.games.add(game);
}

Map<String, int> _seriesWins(Tournament tournament, TournamentSeries series) {
  final wins = {series.firstTeamId: 0, series.secondTeamId: 0};
  for (final gameId in series.gameIds) {
    final game = tournament.game(gameId);
    if (!game.finished) continue;
    if (game.homeScore > game.awayScore) {
      wins[game.homeTeamId] = wins[game.homeTeamId]! + 1;
    } else if (game.awayScore > game.homeScore) {
      wins[game.awayTeamId] = wins[game.awayTeamId]! + 1;
    }
  }
  return wins;
}

String? _seriesWinner(Tournament tournament, TournamentSeries series) {
  final wins = _seriesWins(tournament, series);
  if (wins[series.firstTeamId]! >= series.winsRequired) {
    return series.firstTeamId;
  }
  if (wins[series.secondTeamId]! >= series.winsRequired) {
    return series.secondTeamId;
  }
  return null;
}

var _tournamentIdSequence = 0;

String _newTournamentId() =>
    '${DateTime.now().microsecondsSinceEpoch}-${_tournamentIdSequence++}';
