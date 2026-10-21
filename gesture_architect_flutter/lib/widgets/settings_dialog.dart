import 'package:flutter/material.dart';
import '../models/app_state.dart';
import '../models/architectural_model.dart';
import '../services/gesture_client.dart';

class SettingsDialog extends StatefulWidget {
  final AppState state;
  final ArchitecturalModel model;
  final GestureClient gestureClient;

  const SettingsDialog({
    super.key,
    required this.state,
    required this.model,
    required this.gestureClient,
  });

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late TextEditingController _urlController;
  late double _gridSize;
  late bool _snapGrid;
  late bool _ortho;
  late bool _axisLock;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.gestureClient.url);
    _gridSize = widget.state.gridSize;
    _snapGrid = widget.state.snapGrid;
    _ortho = widget.state.ortho;
    _axisLock = widget.state.axisLock;
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF1E2024),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        width: 440,
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.tune, color: Color(0xFFFFD400), size: 20),
                const SizedBox(width: 10),
                const Text(
                  'SETTINGS & BACKEND',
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
            const SizedBox(height: 16),
            const Text(
              'Gesture Server WebSocket URL',
              style: TextStyle(color: Color(0xFFB0B4BE), fontSize: 11, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _urlController,
              style: const TextStyle(color: Colors.white, fontSize: 12),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF14161A),
                hintText: 'ws://127.0.0.1:8765',
                hintStyle: const TextStyle(color: Color(0xFF555964), fontSize: 12),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0xFF333740)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0xFF333740)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0xFFFFD400)),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Snap to Grid', style: TextStyle(color: Colors.white, fontSize: 12)),
              subtitle: Text(
                'Grid size: ${_gridSize.toStringAsFixed(2)} m',
                style: const TextStyle(color: Color(0xFF888E9B), fontSize: 10),
              ),
              value: _snapGrid,
              activeThumbColor: const Color(0xFFFFD400),
              onChanged: (val) => setState(() => _snapGrid = val),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Right-Angle Lock (Ortho 90°)', style: TextStyle(color: Colors.white, fontSize: 12)),
              subtitle: const Text('Keep drawn walls perpendicular', style: TextStyle(color: Color(0xFF888E9B), fontSize: 10)),
              value: _ortho,
              activeThumbColor: const Color(0xFFFFD400),
              onChanged: (val) => setState(() => _ortho = val),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Axis Lock on Drag', style: TextStyle(color: Colors.white, fontSize: 12)),
              subtitle: const Text('Restrict dragging strictly along X or Y', style: TextStyle(color: Color(0xFF888E9B), fontSize: 10)),
              value: _axisLock,
              activeThumbColor: const Color(0xFFFFD400),
              onChanged: (val) => setState(() => _axisLock = val),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB0B4BE)),
                  child: const Text('CANCEL'),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: () {
                    if (_urlController.text.trim().isNotEmpty) {
                      widget.gestureClient.url = _urlController.text.trim();
                    }
                    if (_snapGrid != widget.state.snapGrid) widget.state.toggleSnapGrid();
                    if (_ortho != widget.state.ortho) widget.state.toggleOrtho();
                    if (_axisLock != widget.state.axisLock) widget.state.toggleAxisLock();
                    Navigator.of(context).pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFD400),
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('SAVE & APPLY', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
