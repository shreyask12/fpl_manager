import 'package:flutter/material.dart';
import '../models/player_models.dart';

/// A single squad slot: a code-drawn jersey silhouette (a '+' when empty,
/// the player's initials when filled) plus a name bar and a price bar
/// underneath, matching the pitch mock layout.
class PlayerSlotChip extends StatelessWidget {
  final Player? player;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  /// Overrides the bottom bar's text (which otherwise shows price). Used to
  /// show live points on the My Team / Points screens instead.
  final String? bottomLabelOverride;

  /// Captain/vice-captain armband letter ('C' / 'V'), or null for none.
  final String? captainBadge;

  const PlayerSlotChip({
    super.key,
    required this.player,
    required this.onTap,
    this.onRemove,
    this.bottomLabelOverride,
    this.captainBadge,
  });

  @override
  Widget build(BuildContext context) {
    final filled = player != null;
    final jerseyColor = filled
        ? Theme.of(context).colorScheme.primary
        : Colors.grey.shade500;

    return GestureDetector(
      onTap: onTap,
      onLongPress: filled ? onRemove : null,
      child: Column(
        mainAxisSize: MainAxisSize.max,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AspectRatio(
                aspectRatio: 0.85,
                child: CustomPaint(
                  painter: _JerseyPainter(color: jerseyColor),
                  child: Center(
                    child: filled
                        ? Text(
                            player!.initials,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          )
                        : const Icon(
                            Icons.add,
                            color: Colors.black54,
                            size: 22,
                          ),
                  ),
                ),
              ),
              if (captainBadge != null)
                Positioned(
                  top: -4,
                  right: -4,
                  child: CircleAvatar(
                    radius: 8,
                    backgroundColor: Colors.amber,
                    child: Text(
                      captainBadge!,
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  height: 18,
                  color: Colors.black87,
                  alignment: Alignment.center,
                  child: Text(
                    player?.webName ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 10),
                  ),
                ),
                Container(
                  width: double.infinity,
                  height: 18,
                  color: Colors.grey.shade700,
                  alignment: Alignment.center,
                  child: Text(
                    bottomLabelOverride ??
                        (filled
                            ? '£${player!.priceInPounds.toStringAsFixed(1)}m'
                            : '£0.0m'),
                    style: const TextStyle(color: Colors.white70, fontSize: 10),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JerseyPainter extends CustomPainter {
  final Color color;

  _JerseyPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(0.30 * w, 0)
      ..lineTo(0.42 * w, 0.08 * h)
      ..lineTo(0.58 * w, 0.08 * h)
      ..lineTo(0.70 * w, 0)
      ..lineTo(w, 0.22 * h)
      ..lineTo(0.82 * w, 0.38 * h)
      ..lineTo(0.82 * w, h)
      ..lineTo(0.18 * w, h)
      ..lineTo(0.18 * w, 0.38 * h)
      ..lineTo(0, 0.22 * h)
      ..close();

    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black26
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _JerseyPainter oldDelegate) =>
      oldDelegate.color != color;
}
