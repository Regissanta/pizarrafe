import 'dart:convert';

import 'finance_protection.dart';

class LocalBackup {
  static const _appName = 'PizarraFe';
  static const _version = 1;

  static Future<String> encodeFull({
    required List<Map<String, dynamic>> players,
    required List<Map<String, dynamic>> games,
    required List<Map<String, dynamic>> financeEntries,
    required int monthlyDues,
    required String contributionName,
    required String password,
    DateTime? exportedAt,
  }) => encodeFullEncrypted(
    players: players,
    games: games,
    financeEntries: financeEntries,
    monthlyDues: monthlyDues,
    contributionName: contributionName,
    password: password,
    exportedAt: exportedAt,
  );

  static Future<String> encodeFullEncrypted({
    required List<Map<String, dynamic>> players,
    required List<Map<String, dynamic>> games,
    required List<Map<String, dynamic>> financeEntries,
    required int monthlyDues,
    required String contributionName,
    required String password,
    DateTime? exportedAt,
  }) async {
    final protectedFinance = await FinanceProtection.encrypt(
      jsonEncode({
        'financeEntries': financeEntries,
        'monthlyDues': monthlyDues,
        'contributionName': contributionName,
      }),
      password: password,
    );
    return jsonEncode({
      'app': _appName,
      'version': _version,
      'type': 'full',
      'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'data': {
        'players': players,
        'games': games,
        'financeEncrypted': protectedFinance,
      },
    });
  }

  static Future<String> encodePaymentsEncrypted({
    required List<Map<String, dynamic>> records,
    required String password,
    DateTime? exportedAt,
  }) async {
    final protectedRecords = await FinanceProtection.encrypt(
      jsonEncode(records),
      password: password,
    );
    return jsonEncode({
      'app': _appName,
      'version': _version,
      'type': 'payments',
      'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'recordsEncrypted': protectedRecords,
    });
  }

  static String encode({
    required String type,
    required List<Map<String, dynamic>> records,
    DateTime? exportedAt,
  }) {
    if (type == 'payments') {
      throw ArgumentError.value(
        type,
        'type',
        'Finance backups require encodePaymentsEncrypted.',
      );
    }
    return jsonEncode({
      'app': _appName,
      'version': _version,
      'type': type,
      'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'records': records,
    });
  }

  static List<Map<String, dynamic>> decode(
    String content, {
    required String expectedType,
  }) {
    final decoded = jsonDecode(content);
    if (decoded is! Map ||
        decoded['app'] != _appName ||
        decoded['version'] != _version ||
        decoded['type'] != expectedType ||
        decoded['records'] is! List) {
      throw const FormatException(
        'El archivo no es un respaldo válido de este tipo.',
      );
    }

    return (decoded['records'] as List).map<Map<String, dynamic>>((record) {
      if (record is! Map) {
        throw const FormatException('El respaldo contiene un dato inválido.');
      }
      return Map<String, dynamic>.from(record);
    }).toList();
  }

  static bool isFullBackup(String content) {
    final decoded = jsonDecode(content);
    return decoded is Map &&
        decoded['app'] == _appName &&
        decoded['version'] == _version &&
        decoded['type'] == 'full';
  }

  static FullBackupData decodeFull(String content) {
    final decoded = jsonDecode(content);
    final data = decoded is Map ? decoded['data'] : null;
    if (decoded is! Map ||
        decoded['app'] != _appName ||
        decoded['version'] != _version ||
        decoded['type'] != 'full' ||
        data is! Map ||
        data['monthlyDues'] is! int ||
        (data['monthlyDues'] as int) < 1 ||
        (data['monthlyDues'] as int) > 100000000 ||
        data['contributionName'] is! String) {
      throw const FormatException(
        'El archivo no es un respaldo completo válido de PizarraFe.',
      );
    }

    return FullBackupData(
      players: _decodeRecords(data['players']),
      games: _decodeRecords(data['games']),
      financeEntries: _decodeRecords(data['financeEntries']),
      monthlyDues: data['monthlyDues'] as int,
      contributionName: data['contributionName'] as String,
    );
  }

  static Future<FullBackupData> decodeFullWithPassword(
    String content, {
    required String password,
  }) async {
    final decoded = jsonDecode(content);
    final data = decoded is Map ? decoded['data'] : null;
    if (data is Map && data['financeEncrypted'] is Map) {
      if (decoded is! Map ||
          decoded['app'] != _appName ||
          decoded['version'] != _version ||
          decoded['type'] != 'full') {
        throw const FormatException(
          'El archivo no es un respaldo completo protegido válido.',
        );
      }
      final financeJson = await FinanceProtection.decrypt(
        Map<String, dynamic>.from(data['financeEncrypted'] as Map),
        password: password,
      );
      final finance = jsonDecode(financeJson);
      if (finance is! Map ||
          finance['monthlyDues'] is! int ||
          (finance['monthlyDues'] as int) < 1 ||
          (finance['monthlyDues'] as int) > 100000000 ||
          finance['contributionName'] is! String) {
        throw const FormatException(
          'La información financiera del respaldo no es válida.',
        );
      }
      return FullBackupData(
        players: _decodeRecords(data['players']),
        games: _decodeRecords(data['games']),
        financeEntries: _decodeRecords(finance['financeEntries']),
        monthlyDues: finance['monthlyDues'] as int,
        contributionName: finance['contributionName'] as String,
      );
    }
    return decodeFull(content);
  }

  static Future<List<Map<String, dynamic>>> decodePayments(
    String content, {
    required String password,
  }) async {
    final decoded = jsonDecode(content);
    if (decoded is Map &&
        decoded['app'] == _appName &&
        decoded['version'] == _version &&
        decoded['type'] == 'payments' &&
        decoded['recordsEncrypted'] is Map) {
      final cleartext = await FinanceProtection.decrypt(
        Map<String, dynamic>.from(decoded['recordsEncrypted'] as Map),
        password: password,
      );
      return _decodeRecords(jsonDecode(cleartext));
    }
    return decode(content, expectedType: 'payments');
  }

  static List<Map<String, dynamic>> _decodeRecords(Object? value) {
    if (value is! List) {
      throw const FormatException(
        'El respaldo completo no contiene listas de datos válidas.',
      );
    }
    return value.map<Map<String, dynamic>>((record) {
      if (record is! Map) {
        throw const FormatException('El respaldo contiene un dato inválido.');
      }
      return Map<String, dynamic>.from(record);
    }).toList();
  }

  static List<T> mergeById<T>(
    List<T> current,
    List<T> imported,
    String Function(T) id,
  ) {
    final merged = <String, T>{for (final item in current) id(item): item};
    for (final item in imported) {
      merged[id(item)] = item;
    }
    return merged.values.toList();
  }
}

class FullBackupData {
  const FullBackupData({
    required this.players,
    required this.games,
    required this.financeEntries,
    required this.monthlyDues,
    required this.contributionName,
  });

  final List<Map<String, dynamic>> players;
  final List<Map<String, dynamic>> games;
  final List<Map<String, dynamic>> financeEntries;
  final int monthlyDues;
  final String contributionName;
}
