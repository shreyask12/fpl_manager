/// A single match, from FPL's `fixtures/` endpoint.
class Fixture {
  final int id;
  final int event;
  final int teamH;
  final int teamA;
  final DateTime? kickoffTime;

  Fixture({
    required this.id,
    required this.event,
    required this.teamH,
    required this.teamA,
    required this.kickoffTime,
  });

  factory Fixture.fromJson(Map<String, dynamic> json) {
    final kickoff = json['kickoff_time'] as String?;
    return Fixture(
      id: json['id'] as int,
      event: json['event'] as int,
      teamH: json['team_h'] as int,
      teamA: json['team_a'] as int,
      kickoffTime: kickoff != null ? DateTime.tryParse(kickoff) : null,
    );
  }

  bool involvesTeam(int teamId) => teamH == teamId || teamA == teamId;
}
