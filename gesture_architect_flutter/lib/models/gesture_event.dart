enum TrackingState { offline, connecting, searching, ok, error }

class GestureCursor {
  final double x; // 0..1 normalized
  final double y; // 0..1 normalized
  final String pose;
  final double angle;
  final int hands;
  final double hold;
  final String hand;
  final String? holdPose;

  const GestureCursor({
    required this.x,
    required this.y,
    required this.pose,
    required this.angle,
    required this.hands,
    required this.hold,
    required this.hand,
    this.holdPose,
  });

  factory GestureCursor.fromJson(Map<String, dynamic> json) {
    return GestureCursor(
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      pose: (json['pose'] as String?) ?? 'point',
      angle: (json['angle'] as num?)?.toDouble() ?? 0.0,
      hands: (json['hands'] as num?)?.toInt() ?? 1,
      hold: (json['hold'] as num?)?.toDouble() ?? 0.0,
      hand: (json['hand'] as String?) ?? 'Right',
      holdPose: json['holdPose'] as String?,
    );
  }
}

class TwoHandEvent {
  final double scale;
  final double rotation;
  final double x;
  final double y;

  const TwoHandEvent({
    required this.scale,
    required this.rotation,
    required this.x,
    required this.y,
  });

  factory TwoHandEvent.fromJson(Map<String, dynamic> json) {
    return TwoHandEvent(
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      x: (json['x'] as num?)?.toDouble() ?? 0.5,
      y: (json['y'] as num?)?.toDouble() ?? 0.5,
    );
  }
}
