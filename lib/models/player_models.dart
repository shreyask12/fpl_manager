/// Squad position, mapped from bootstrap-static's `element_type` (1-4).
enum Position { gkp, def, mid, fwd }

/// Maps bootstrap-static's `element_type` to a [Position].
Position positionFromElementType(int elementType) {
  switch (elementType) {
    case 1:
      return Position.gkp;
    case 2:
      return Position.def;
    case 3:
      return Position.mid;
    case 4:
      return Position.fwd;
    default:
      throw ArgumentError('Unknown element_type: $elementType');
  }
}

/// A gameweek ("event"), from bootstrap-static's `events`.
class GameweekEvent {
  final int id;
  final bool isCurrent;
  final bool isNext;
  final bool finished;

  /// Deadline for this gameweek, from bootstrap's `deadline_time` (ISO).
  final DateTime? deadline;

  GameweekEvent({
    required this.id,
    required this.isCurrent,
    required this.isNext,
    required this.finished,
    this.deadline,
  });

  factory GameweekEvent.fromJson(Map<String, dynamic> json) {
    return GameweekEvent(
      id: json['id'] as int,
      isCurrent: json['is_current'] as bool,
      isNext: json['is_next'] as bool,
      finished: json['finished'] as bool,
      deadline: json['deadline_time'] != null
          ? DateTime.tryParse(json['deadline_time'] as String)
          : null,
    );
  }
}

/// A Premier League club, from bootstrap-static's `teams`.
class FplTeam {
  final int id;
  final String name;
  final String shortName;

  FplTeam({
    required this.id,
    required this.name,
    required this.shortName,
  });

  factory FplTeam.fromJson(Map<String, dynamic> json) {
    return FplTeam(
      id: json['id'] as int,
      name: json['name'] as String,
      shortName: json['short_name'] as String,
    );
  }
}

/// A player, from bootstrap-static's `elements`.
class Player {
  final int id;
  final String webName;
  final String firstName;
  final String secondName;
  final int elementType;
  final int team;

  /// Price in tenths of £1m (e.g. `60` = £6.0m), matching bootstrap-static's
  /// `now_cost` and the backend's `purchase_price` convention.
  final int nowCost;
  final int totalPoints;
  final double pointsPerGame;
  final double form;
  final double selectedByPercent;

  Player({
    required this.id,
    required this.webName,
    required this.firstName,
    required this.secondName,
    required this.elementType,
    required this.team,
    required this.nowCost,
    required this.totalPoints,
    required this.pointsPerGame,
    required this.form,
    required this.selectedByPercent,
  });

  factory Player.fromJson(Map<String, dynamic> json) {
    return Player(
      id: json['id'] as int,
      webName: json['web_name'] as String,
      firstName: json['first_name'] as String,
      secondName: json['second_name'] as String,
      elementType: json['element_type'] as int,
      team: json['team'] as int,
      nowCost: json['now_cost'] as int,
      totalPoints: json['total_points'] as int,
      pointsPerGame: double.tryParse(json['points_per_game'] as String) ?? 0,
      form: double.tryParse(json['form'] as String) ?? 0,
      selectedByPercent:
          double.tryParse(json['selected_by_percent'] as String) ?? 0,
    );
  }

  Position get position => positionFromElementType(elementType);

  /// Price in £m (e.g. `6.0`), derived from [nowCost].
  double get priceInPounds => nowCost / 10;

  String get fullName => '$firstName $secondName';

  /// Two-letter initials shown on a filled slot chip.
  String get initials {
    final parts = webName.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return webName.isNotEmpty
        ? webName.substring(0, webName.length >= 2 ? 2 : 1).toUpperCase()
        : '?';
  }
}
