/// One place on a board: equal XP shares a rank.
final class XpPlace {
  const XpPlace({required this.rank, required this.name, required this.points, this.mine = false});

  final int rank;
  final String name;
  final int points;

  /// The student's own.
  final bool mine;
}

/// `GET /api/v1/leaderboard` (F129, F130): the first places, and the student's own wherever it is.
final class XpBoard {
  const XpBoard({required this.places, required this.total, this.me, this.toNext, this.visible = true});

  /// Throws [FormatException] for an answer without what the app shows.
  factory XpBoard.fromJson(Object? json) {
    if (json is! Map || json['entries'] is! List) throw const FormatException('leaderboard');
    final me = json['current_user_entry'];
    final next = json['points_to_next'];
    final (total, visible) = (json['total_participants'], json['visible']);
    if (total is! int || visible is! bool || next is! int?) throw const FormatException('leaderboard');
    return XpBoard(
      places: [for (final e in json['entries'] as List) _place(e)],
      me: me == null ? null : _place(me),
      total: total,
      toNext: next,
      visible: visible,
    );
  }

  final List<XpPlace> places;
  final XpPlace? me;
  final int total;

  /// The XP the student needs to reach the one above; null: nobody is above, or they aren't on the board.
  final int? toNext;

  /// Whether the student lets others see them on the boards.
  final bool visible;

  static XpPlace _place(Object? json) {
    if (json is! Map) throw const FormatException('leaderboard: entry');
    final (rank, name, points) = (json['rank'], json['username'], json['total_points']);
    if (rank is! int || name is! String || points is! int) throw const FormatException('leaderboard: entry');
    return XpPlace(rank: rank, name: name, points: points, mine: json['is_current_user'] == true);
  }
}

/// `GET /api/v1/me/xp`: what the student has, and what earns how much (course-service decides, the app only says it).
final class MyXp {
  const MyXp({required this.total, required this.rules});

  factory MyXp.fromJson(Object? json) {
    if (json is! Map || json['rules'] is! Map) throw const FormatException('xp');
    final total = json['total'];
    if (total is! int) throw const FormatException('xp');
    return MyXp(total: total, rules: XpRules.fromJson(json['rules'] as Map));
  }

  final int total;
  final XpRules rules;
}

final class XpRules {
  const XpRules({
    required this.right,
    required this.fixed,
    required this.mock,
    required this.mockAgain,
    required this.both,
    required this.practiceADay,
  });

  factory XpRules.fromJson(Map<Object?, Object?> json) {
    int of(String key) => switch (json[key]) {
      final int value => value,
      _ => throw FormatException('xp: $key'),
    };
    return XpRules(
      right: of('right'),
      fixed: of('fixed'),
      mock: of('mock'),
      mockAgain: of('mock_again'),
      both: of('both'),
      practiceADay: of('practice_a_day'),
    );
  }

  final int right;
  final int fixed;
  final int mock;
  final int mockAgain;
  final int both;
  final int practiceADay;
}
