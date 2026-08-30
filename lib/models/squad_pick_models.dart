/// A single pick from the backend's `/team/my-team` payload (proxying FPL's
/// `/my-team/{entry}/`). `position` 1-11 are starters (in the manager's
/// chosen order), 12-15 are the bench (12 = substitute keeper).
class SquadPick {
  final int element;
  final int position;
  final int multiplier;
  final bool isCaptain;
  final bool isViceCaptain;

  SquadPick({
    required this.element,
    required this.position,
    required this.multiplier,
    required this.isCaptain,
    required this.isViceCaptain,
  });

  factory SquadPick.fromJson(Map<String, dynamic> json) {
    return SquadPick(
      element: json['element'] as int,
      position: json['position'] as int,
      multiplier: json['multiplier'] as int,
      isCaptain: json['is_captain'] as bool,
      isViceCaptain: json['is_vice_captain'] as bool,
    );
  }

  bool get isStarter => position <= 11;
}
