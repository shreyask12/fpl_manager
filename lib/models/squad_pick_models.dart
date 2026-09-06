/// A single pick from the backend's `/team/my-team` payload (proxying FPL's
/// `/my-team/{entry}/`). `position` 1-11 are starters (in the manager's
/// chosen order), 12-15 are the bench (12 = substitute keeper).
class SquadPick {
  final int element;
  final int position;
  final int multiplier;
  final bool isCaptain;
  final bool isViceCaptain;

  /// Price the manager would get for selling this pick now, in tenths of
  /// £1m (FPL already applies its profit-halving rule). From the my-team
  /// payload's `selling_price`. 0 if the payload didn't provide it.
  final int sellingPrice;

  /// Original purchase price, in tenths of £1m (my-team `purchase_price`).
  final int purchasePrice;

  SquadPick({
    required this.element,
    required this.position,
    required this.multiplier,
    required this.isCaptain,
    required this.isViceCaptain,
    this.sellingPrice = 0,
    this.purchasePrice = 0,
  });

  factory SquadPick.fromJson(Map<String, dynamic> json) {
    return SquadPick(
      element: json['element'] as int,
      position: json['position'] as int,
      multiplier: json['multiplier'] as int,
      isCaptain: json['is_captain'] as bool,
      isViceCaptain: json['is_vice_captain'] as bool,
      sellingPrice: (json['selling_price'] as num?)?.toInt() ?? 0,
      purchasePrice: (json['purchase_price'] as num?)?.toInt() ?? 0,
    );
  }

  bool get isStarter => position <= 11;
}
