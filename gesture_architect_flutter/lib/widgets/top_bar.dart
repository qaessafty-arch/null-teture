import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/architectural_model.dart';
import '../models/app_state.dart';
import '../models/entities.dart';
import '../models/history.dart';
import '../models/gesture_event.dart';
import '../services/gesture_client.dart';
import '../services/cad_exporter.dart';
import '../services/file_saver.dart';

class TopBar extends StatelessWidget {
  final ArchitecturalModel model;
  final AppState state;
  final HistoryManager history;
  final GestureClient gestureClient;
  final VoidCallback onNew;
  final VoidCallback onSample;
  final VoidCallback onOpenBuildingMap;
  final VoidCallback onOpenStylePicker;
  final VoidCallback onExport;
  final VoidCallback onImport;

  const TopBar({
    super.key,
    required this.model,
    required this.state,
    required this.history,
    required this.gestureClient,
    required this.onNew,
    required this.onSample,
    required this.onOpenBuildingMap,
    required this.onOpenStylePicker,
    required this.onExport,
    required this.onImport,
  });

  @override
  Widget build(BuildContext context) {
    final theme = state.currentTheme;

    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Color(0xFF1E2024),
        border: Border(bottom: BorderSide(color: Color(0xFF2C2F36), width: 1)),
      ),
      child: Row(
        children: [
          // Brand
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD400),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Icon(Icons.architecture, size: 16, color: Colors.black),
              ),
              const SizedBox(width: 8),
              const Text(
                'GESTURE ARCHITECT',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          // Action buttons scrollable horizontally
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _BarButton(
                    label: 'BUILDING MAP',
                    icon: Icons.map_outlined,
                    color: const Color(0xFFFFD400),
                    onPressed: onOpenBuildingMap,
                  ),
                  _BarButton(
                    label: 'STYLE: ${theme.label.split(" ").first.toUpperCase()}',
                    icon: Icons.palette_outlined,
                    color: const Color(0xFF00E5FF),
                    onPressed: onOpenStylePicker,
                  ),
                  _FloorButton(model: model, state: state),
                  _CeilingButton(state: state),
                  _WalkthroughButton(state: state),
                  _BarButton(
                    label: 'AREA HUD',
                    icon: Icons.table_chart_outlined,
                    color: state.showAreaSchedule ? const Color(0xFFFFD400) : Colors.white60,
                    onPressed: () => state.toggleAreaSchedule(),
                  ),
                  _ExportMenuButton(model: model),
                  Container(
                    height: 18,
                    width: 1,
                    color: const Color(0xFF383C44),
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  _BarButton(label: 'NEW', icon: Icons.note_add_outlined, onPressed: onNew),
                  _BarButton(label: 'SAMPLE', icon: Icons.folder_open_outlined, onPressed: onSample),
                  _BarButton(label: 'SAVE', icon: Icons.download_outlined, onPressed: onExport),
                  _BarButton(label: 'LOAD', icon: Icons.upload_file_outlined, onPressed: onImport),
                  Container(
                    height: 18,
                    width: 1,
                    color: const Color(0xFF383C44),
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  _BarButton(
                    label: 'UNDO',
                    icon: Icons.undo,
                    onPressed: history.canUndo ? () => history.undo() : null,
                  ),
                  _BarButton(
                    label: 'REDO',
                    icon: Icons.redo,
                    onPressed: history.canRedo ? () => history.redo() : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Tracking state badge
          _TrackingBadge(client: gestureClient),
          const SizedBox(width: 8),
          // View toggles
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF121417),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF333740)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ViewTab(label: '2D', isSelected: state.viewMode == '2d', onTap: () => state.setViewMode('2d')),
                _ViewTab(label: '2D+3D', isSelected: state.viewMode == 'split', onTap: () => state.setViewMode('split')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FloorButton extends StatelessWidget {
  final ArchitecturalModel model;
  final AppState state;

  const _FloorButton({required this.model, required this.state});

  @override
  Widget build(BuildContext context) {
    final currentLevel = state.activeFloor;
    final floorName = currentLevel == 0 ? 'GROUND' : (currentLevel == 1 ? '1ST FL' : 'FL $currentLevel');

    return PopupMenuButton<int>(
      tooltip: 'Select Active Floor Level',
      color: const Color(0xFF1E2024),
      offset: const Offset(0, 36),
      onSelected: (lvl) {
        if (lvl == -1) {
          model.addFloor();
        } else {
          state.setActiveFloor(lvl);
        }
      },
      itemBuilder: (ctx) {
        final items = <PopupMenuEntry<int>>[];
        for (final fl in model.floors) {
          final isSel = fl.level == currentLevel;
          items.add(
            PopupMenuItem<int>(
              value: fl.level,
              child: Row(
                children: [
                  Icon(
                    isSel ? Icons.radio_button_checked : Icons.radio_button_off,
                    size: 14,
                    color: isSel ? const Color(0xFFFFD400) : const Color(0xFF888E9B),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${fl.name.toUpperCase()} (z = ${fl.elevation.toStringAsFixed(1)}m)',
                    style: TextStyle(
                      color: isSel ? Colors.white : const Color(0xFFB0B4BC),
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        items.add(const PopupMenuDivider(height: 1));
        items.add(
          const PopupMenuItem<int>(
            value: -1,
            child: Row(
              children: [
                Icon(Icons.add, size: 14, color: Color(0xFF00E5FF)),
                SizedBox(width: 8),
                Text(
                  '+ ADD NEW STORY / FLOOR',
                  style: TextStyle(color: Color(0xFF00E5FF), fontWeight: FontWeight.bold, fontSize: 11),
                ),
              ],
            ),
          ),
        );
        return items;
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.layers_outlined, size: 14, color: Color(0xFFFF9800)),
            const SizedBox(width: 4),
            Text(
              'FLOOR: $floorName',
              style: const TextStyle(
                color: Color(0xFFFF9800),
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 14, color: Color(0xFFFF9800)),
          ],
        ),
      ),
    );
  }
}

class _CeilingButton extends StatelessWidget {
  final AppState state;

  const _CeilingButton({required this.state});

  @override
  Widget build(BuildContext context) {
    final mode = state.ceilingMode;
    IconData icon;
    Color color;
    String label;

    switch (mode) {
      case CeilingMode.open:
        icon = Icons.roofing_outlined;
        color = const Color(0xFF888E9B);
        label = 'CEILING: OPEN';
        break;
      case CeilingMode.flat:
        icon = Icons.roofing;
        color = const Color(0xFFFFA726);
        label = 'CEILING: FLAT';
        break;
      case CeilingMode.glass:
        icon = Icons.wb_sunny_outlined;
        color = const Color(0xFF00E5FF);
        label = 'CEILING: GLASS';
        break;
    }

    return TextButton.icon(
      onPressed: () => state.cycleCeilingMode(),
      icon: Icon(icon, size: 14, color: color),
      label: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
        ),
      ),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class _WalkthroughButton extends StatelessWidget {
  final AppState state;

  const _WalkthroughButton({required this.state});

  @override
  Widget build(BuildContext context) {
    final isWalk = state.isWalkthrough;
    final color = isWalk ? const Color(0xFF00E5FF) : const Color(0xFF888E9B);

    return TextButton.icon(
      onPressed: () {
        state.toggleWalkthrough();
        if (state.isWalkthrough && state.viewMode == '2d') {
          state.setViewMode('split');
        }
      },
      icon: Icon(isWalk ? Icons.directions_walk : Icons.threed_rotation, size: 14, color: color),
      label: Text(
        isWalk ? 'WALKTHROUGH (FPS)' : '3D ORBIT',
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
        ),
      ),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? color;
  final VoidCallback? onPressed;

  const _BarButton({
    required this.label,
    required this.icon,
    this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final defaultColor = enabled ? const Color(0xFFE2E4E9) : const Color(0xFF555964);
    final activeColor = color ?? defaultColor;

    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 14, color: activeColor),
      label: Text(
        label,
        style: TextStyle(
          color: activeColor,
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
        ),
      ),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class _ViewTab extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _ViewTab({required this.label, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0047FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : const Color(0xFF888E9B),
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _TrackingBadge extends StatelessWidget {
  final GestureClient client;

  const _TrackingBadge({required this.client});

  @override
  Widget build(BuildContext context) {
    Color color;
    String text;

    switch (client.state) {
      case TrackingState.ok:
        color = const Color(0xFF28A745);
        text = 'LIVE';
        break;
      case TrackingState.searching:
        color = const Color(0xFFFFD400);
        text = 'SEARCHING';
        break;
      case TrackingState.connecting:
        color = const Color(0xFF007BFF);
        text = 'CONNECTING';
        break;
      case TrackingState.error:
        color = const Color(0xFFFF3C00);
        text = 'ERROR';
        break;
      case TrackingState.offline:
        color = const Color(0xFF6C757D);
        text = 'OFFLINE';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExportMenuButton extends StatelessWidget {
  final ArchitecturalModel model;

  const _ExportMenuButton({required this.model});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Export CAD & 3D BIM Formats',
      color: const Color(0xFF1E2024),
      offset: const Offset(0, 36),
      onSelected: (format) {
        if (format == 'dxf') {
          final dxf = CadExporter.exportToDxf(model);
          saveTextFile('gesture_architect_blueprint.dxf', dxf);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Exported AutoCAD DXF (.dxf) successfully!')),
          );
        } else if (format == 'obj') {
          final obj = CadExporter.exportToObj(model);
          saveTextFile('gesture_architect_model.obj', obj);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Exported Wavefront OBJ (.obj) 3D Model successfully!')),
          );
        } else if (format == 'json') {
          final json = jsonEncode(model.toMap());
          saveTextFile('gesture_architect_project.json', json);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Saved Gesture Architect project (.json)!')),
          );
        }
      },
      itemBuilder: (ctx) => [
        const PopupMenuItem<String>(
          value: 'dxf',
          child: Row(
            children: [
              Icon(Icons.draw, color: Color(0xFF00E5FF), size: 16),
              SizedBox(width: 8),
              Text('AutoCAD DXF (.dxf) - 2D Blueprint', style: TextStyle(color: Colors.white, fontSize: 11)),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'obj',
          child: Row(
            children: [
              Icon(Icons.view_in_ar, color: Color(0xFFFFD400), size: 16),
              SizedBox(width: 8),
              Text('Wavefront OBJ (.obj) - 3D BIM Mesh', style: TextStyle(color: Colors.white, fontSize: 11)),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'json',
          child: Row(
            children: [
              Icon(Icons.data_object, color: Colors.greenAccent, size: 16),
              SizedBox(width: 8),
              Text('Project Data (.json)', style: TextStyle(color: Colors.white, fontSize: 11)),
            ],
          ),
        ),
      ],
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: const Color(0xFF00E5FF).withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.4)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.file_download_outlined, size: 14, color: Color(0xFF00E5FF)),
            SizedBox(width: 4),
            Text('EXPORT CAD/3D', style: TextStyle(color: Color(0xFF00E5FF), fontSize: 10, fontWeight: FontWeight.bold)),
            Icon(Icons.arrow_drop_down, size: 14, color: Color(0xFF00E5FF)),
          ],
        ),
      ),
    );
  }
}
