import 'package:flutter/material.dart';
import 'package:siro_nav/src/core/siro_nav_core.dart';

/// Top banner displaying upcoming maneuver, turn distance, and street name.
class NavInstructionBanner extends StatelessWidget {
  final InstructionEvent? instruction;

  const NavInstructionBanner({super.key, required this.instruction});

  @override
  Widget build(BuildContext context) {
    if (instruction == null) return const SizedBox.shrink();

    final inst = instruction!;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B).withOpacity(0.95), // Slate-900
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.25),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(color: const Color(0xFF334155), width: 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
        Row(
          children: [
            // Maneuver Icon Box
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFF0284C7), // Sky blue
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _getManeuverIcon(inst.maneuverType),
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(width: 14),

            // Instruction Details
            Expanded(
              child: Column(
                crossAxisAlignment:
                    isRtl ? CrossEntropyRtl.right : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatDistance(inst.distanceMeters),
                    style: const TextStyle(
                      color: Color(0xFF38BDF8),
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    inst.instruction,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (inst.streetName.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      inst.streetName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
            if (inst.lanes != null && inst.lanes!.length >= 2) ...[
              const SizedBox(height: 10),
              NavLaneStrip(lanes: inst.lanes!, hint: inst.laneHint),
            ],
          ],
        ),
      ),
    );
  }

  IconData _getManeuverIcon(int sign) {
    switch (sign) {
      case -3:
        return Icons.turn_sharp_left;
      case -2:
        return Icons.turn_left;
      case -1:
        return Icons.turn_slight_left;
      case 1:
        return Icons.turn_slight_right;
      case 2:
        return Icons.turn_right;
      case 3:
        return Icons.turn_sharp_right;
      case 4:
      case 5:
        return Icons.place;
      case 6:
        return Icons.rotate_right; // Roundabout
      case 7:
        return Icons.fork_right;
      case -7:
        return Icons.fork_left;
      case 8:
        return Icons.u_turn_right;
      case -8:
      case -98:
        return Icons.u_turn_left;
      case -6:
        return Icons.rotate_right;
      default:
        return Icons.straight;
    }
  }

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return 'بعد ${(meters / 1000).toStringAsFixed(1)} كم';
    }
    return 'بعد ${meters.round()} م';
  }
}

class CrossEntropyRtl {
  static const CrossAxisAlignment right = CrossAxisAlignment.start;
}

/// Lane arrows under the maneuver (Google/Waze style): valid lanes bright,
/// the others dimmed. Lanes are drawn left to right as on the road, whatever
/// the text direction of the app.
class NavLaneStrip extends StatelessWidget {
  final List<NavLane> lanes;
  final String? hint;

  const NavLaneStrip({super.key, required this.lanes, this.hint});

  static IconData iconFor(List<String> ind, bool valid) {
    // A lane with several arrows shows the one that matters for this maneuver
    // when it is valid, else its first arrow.
    const order = [
      'sharp_left', 'left', 'slight_left', 'reverse', 'through', 'none',
      'slight_right', 'right', 'sharp_right', 'merge_to_left', 'merge_to_right',
    ];
    final sorted = [...ind]..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
    final pick = valid ? sorted.firstWhere((x) => x != 'through' && x != 'none', orElse: () => sorted.first) : sorted.first;
    switch (pick) {
      case 'sharp_left':
        return Icons.turn_sharp_left;
      case 'left':
        return Icons.turn_left;
      case 'slight_left':
      case 'merge_to_left':
        return Icons.turn_slight_left;
      case 'slight_right':
      case 'merge_to_right':
        return Icons.turn_slight_right;
      case 'right':
        return Icons.turn_right;
      case 'sharp_right':
        return Icons.turn_sharp_right;
      case 'reverse':
        return Icons.u_turn_left;
      default:
        return Icons.straight;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < lanes.length; i++) ...[
                  if (i > 0)
                    Container(width: 1, height: 26, color: const Color(0xFF475569)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      iconFor(lanes[i].indications, lanes[i].valid),
                      size: 26,
                      color: lanes[i].valid ? Colors.white : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (hint != null && hint!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(hint!, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
        ],
      ],
    );
  }
}
