import 'package:flutter/material.dart';
import '../models/architectural_model.dart';
import '../models/app_state.dart';

class AreaScheduleHud extends StatefulWidget {
  final ArchitecturalModel model;
  final AppState state;

  const AreaScheduleHud({
    super.key,
    required this.model,
    required this.state,
  });

  @override
  State<AreaScheduleHud> createState() => _AreaScheduleHudState();
}

class _AreaScheduleHudState extends State<AreaScheduleHud> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.state.showAreaSchedule) return const SizedBox.shrink();

    final activeFloor = widget.state.activeFloor;
    final allRooms = widget.model.rooms;
    final floorRooms = allRooms.where((r) => r.floor == activeFloor).toList();

    final floorTotalArea = floorRooms.fold<double>(0.0, (sum, r) => sum + r.area);
    final buildingTotalArea = allRooms.fold<double>(0.0, (sum, r) => sum + r.area);

    return Positioned(
      bottom: 24,
      right: 20,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: _isExpanded ? 340 : 270,
          decoration: BoxDecoration(
            color: const Color(0xFF14171D).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF2C3240)),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 12, offset: Offset(0, 4)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              InkWell(
                onTap: () => setState(() => _isExpanded = !_isExpanded),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.table_chart, size: 14, color: Color(0xFFFFD400)),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'AREA SCHEDULE',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 10.5,
                            letterSpacing: 0.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00E5FF).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${floorTotalArea.toStringAsFixed(1)} m²',
                          style: const TextStyle(
                            color: Color(0xFF00E5FF),
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _isExpanded ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up,
                        size: 16,
                        color: Colors.white54,
                      ),
                    ],
                  ),
                ),
              ),

              // Expanded Room List Table
              if (_isExpanded) ...[
                const Divider(height: 1, color: Color(0xFF232833)),
                Container(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: floorRooms.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            'No enclosed rooms on this floor.\nDraw closed walls to detect rooms.',
                            style: TextStyle(color: Colors.white54, fontSize: 10),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: floorRooms.length,
                          separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFF1E232E)),
                          itemBuilder: (context, idx) {
                            final room = floorRooms[idx];
                            final sqFt = room.area * 10.7639;
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      room.name,
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${room.area.toStringAsFixed(1)} m²',
                                        style: const TextStyle(
                                          color: Color(0xFFFFD400),
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                      Text(
                                        '${sqFt.toStringAsFixed(0)} sq ft · P: ${room.perimeter.toStringAsFixed(1)}m',
                                        style: const TextStyle(color: Colors.white38, fontSize: 8, fontFamily: 'monospace'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                const Divider(height: 1, color: Color(0xFF232833)),
                // Building Total Footer
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'TOTAL BLDG GIA (ALL FLOORS):',
                        style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${buildingTotalArea.toStringAsFixed(1)} m² (${(buildingTotalArea * 10.7639).toStringAsFixed(0)} sq ft)',
                        style: const TextStyle(
                          color: Color(0xFF00E5FF),
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
