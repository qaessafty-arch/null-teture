import 'package:flutter/material.dart';
import '../models/app_state.dart';

class ToolBar extends StatelessWidget {
  final AppState state;
  final VoidCallback onDelete;
  final VoidCallback onFit;
  final VoidCallback onOpenFurniturePicker;

  const ToolBar({
    super.key,
    required this.state,
    required this.onDelete,
    required this.onFit,
    required this.onOpenFurniturePicker,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 76,
      decoration: const BoxDecoration(
        color: Color(0xFF1E2024),
        border: Border(right: BorderSide(color: Color(0xFF2C2F36), width: 1)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    _ToolButton(
                      keyHint: 'V',
                      label: 'SELECT',
                      icon: Icons.near_me_outlined,
                      isSelected: state.tool == ActiveTool.select,
                      onTap: () => state.setTool(ActiveTool.select),
                    ),
                    _ToolButton(
                      keyHint: 'W',
                      label: 'WALL',
                      icon: Icons.border_outer,
                      isSelected: state.tool == ActiveTool.wall,
                      onTap: () => state.setTool(ActiveTool.wall),
                    ),
                    _ToolButton(
                      keyHint: 'Q',
                      label: 'ROOM',
                      icon: Icons.crop_square,
                      isSelected: state.tool == ActiveTool.room,
                      onTap: () => state.setTool(ActiveTool.room),
                    ),
                    _ToolButton(
                      keyHint: 'D',
                      label: 'DOOR',
                      icon: Icons.meeting_room_outlined,
                      isSelected: state.tool == ActiveTool.door,
                      onTap: () => state.setTool(ActiveTool.door),
                    ),
                    _ToolButton(
                      keyHint: 'N',
                      label: 'WINDOW',
                      icon: Icons.window_outlined,
                      isSelected: state.tool == ActiveTool.window,
                      onTap: () => state.setTool(ActiveTool.window),
                    ),
                    _ToolButton(
                      keyHint: 'U',
                      label: 'FURNITURE',
                      icon: Icons.chair_outlined,
                      isSelected: state.tool == ActiveTool.furniture,
                      onTap: () {
                        state.setTool(ActiveTool.furniture);
                        onOpenFurniturePicker();
                      },
                    ),
                    _ToolButton(
                      keyHint: 'S',
                      label: 'STAIRS',
                      icon: Icons.stairs_outlined,
                      isSelected: state.tool == ActiveTool.staircase,
                      onTap: () => state.setTool(ActiveTool.staircase),
                    ),
                    _ToolButton(
                      keyHint: 'R',
                      label: 'ROTATE',
                      icon: Icons.rotate_right,
                      isSelected: state.tool == ActiveTool.rotate,
                      onTap: () => state.setTool(ActiveTool.rotate),
                    ),
                    const Spacer(),
                    _ToolButton(
                      keyHint: 'Del',
                      label: 'DELETE',
                      icon: Icons.delete_outline,
                      isSelected: false,
                      color: const Color(0xFFFF4D4F),
                      onTap: onDelete,
                    ),
                    _ToolButton(
                      keyHint: 'F',
                      label: 'FIT',
                      icon: Icons.fullscreen,
                      isSelected: false,
                      onTap: onFit,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  final String keyHint;
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color? color;
  final VoidCallback onTap;

  const _ToolButton({
    required this.keyHint,
    required this.label,
    required this.icon,
    required this.isSelected,
    this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = color ?? const Color(0xFFFFD400);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      child: Material(
        color: isSelected ? const Color(0xFF2E323B) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(
                color: isSelected ? activeColor : Colors.transparent,
                width: 1.2,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  alignment: Alignment.topRight,
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: isSelected ? activeColor : (color ?? const Color(0xFFB0B4BE)),
                    ),
                    Positioned(
                      right: -7,
                      top: -3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 0.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF121417),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          keyHint,
                          style: TextStyle(
                            color: isSelected ? activeColor : const Color(0xFF727682),
                            fontSize: 7.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? Colors.white : const Color(0xFF90949F),
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
