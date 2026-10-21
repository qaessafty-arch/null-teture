import 'package:flutter/material.dart';
import '../models/entities.dart';
import '../models/app_state.dart';

class StylePickerDialog extends StatelessWidget {
  final AppState state;
  final ValueChanged<HouseStyle> onStyleSelected;

  const StylePickerDialog({
    super.key,
    required this.state,
    required this.onStyleSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF1E2024),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        width: 540,
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.palette, color: Color(0xFFFFD400), size: 20),
                const SizedBox(width: 10),
                const Text(
                  'ARCHITECTURAL HOUSE STYLE',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    letterSpacing: 1.0,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF888E9B), size: 18),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Select an architectural design language. This transforms the 2D CAD blueprint and 3D building materials in real time:',
              style: TextStyle(color: Color(0xFFB0B4BE), fontSize: 11),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: kHouseStyles.values.map((theme) {
                final isSelected = theme.style == state.houseStyle;
                return InkWell(
                  onTap: () {
                    onStyleSelected(theme.style);
                    Navigator.of(context).pop();
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 238,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF2A2E37) : const Color(0xFF14161A),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected ? const Color(0xFFFFD400) : const Color(0xFF333740),
                        width: isSelected ? 2.0 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: theme.wall3DColor,
                                border: Border.all(color: theme.wallOutline, width: 1.5),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                theme.label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            if (isSelected)
                              const Icon(Icons.check_circle, size: 16, color: Color(0xFFFFD400)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          theme.description,
                          style: const TextStyle(
                            color: Color(0xFF888E9B),
                            fontSize: 10,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _colorDot(theme.canvasBackground, 'Canvas'),
                            const SizedBox(width: 4),
                            _colorDot(theme.wallFill, 'Wall'),
                            const SizedBox(width: 4),
                            _colorDot(theme.slab3DColor, 'Slab'),
                            const SizedBox(width: 4),
                            _colorDot(theme.wall3DColor, '3D Extrusion'),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _colorDot(Color color, String tooltip) {
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white24, width: 0.8),
        ),
      ),
    );
  }
}
