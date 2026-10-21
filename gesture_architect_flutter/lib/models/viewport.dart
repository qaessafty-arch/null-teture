import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/geometry.dart';

class PlanViewport {
  double pxPerMetre;
  double panX;
  double panY;

  PlanViewport({
    this.pxPerMetre = 80.0,
    this.panX = 300.0,
    this.panY = 250.0,
  });

  Point2D toWorld(Offset screen) {
    return Point2D(
      (screen.dx - panX) / pxPerMetre,
      (screen.dy - panY) / pxPerMetre,
    );
  }

  Offset toScreen(Point2D world) {
    return Offset(
      world.x * pxPerMetre + panX,
      world.y * pxPerMetre + panY,
    );
  }

  double metresToPx(double metres) => metres * pxPerMetre;
  double pxToMetres(double px) => px / pxPerMetre;

  void zoomAt(Offset pivot, double factor) {
    final worldBefore = toWorld(pivot);
    pxPerMetre = (pxPerMetre * factor).clamp(15.0, 500.0);
    final screenAfter = toScreen(worldBefore);
    panX += pivot.dx - screenAfter.dx;
    panY += pivot.dy - screenAfter.dy;
  }

  void pan(double dx, double dy) {
    panX += dx;
    panY += dy;
  }

  void fit(List<Point2D> points, Size size) {
    if (points.isEmpty) {
      panX = size.width / 2;
      panY = size.height / 2;
      pxPerMetre = 80.0;
      return;
    }

    double minX = points.first.x, maxX = points.first.x;
    double minY = points.first.y, maxY = points.first.y;

    for (final p in points) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }

    final modelW = math.max(1.0, maxX - minX);
    final modelH = math.max(1.0, maxY - minY);
    final margin = 80.0;
    final availW = math.max(50.0, size.width - margin * 2);
    final availH = math.max(50.0, size.height - margin * 2);

    pxPerMetre = math.min(availW / modelW, availH / modelH).clamp(25.0, 300.0);
    panX = size.width / 2 - ((minX + maxX) / 2) * pxPerMetre;
    panY = size.height / 2 - ((minY + maxY) / 2) * pxPerMetre;
  }
}
