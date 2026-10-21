import 'package:flutter/material.dart';
import '../models/app_state.dart';
import '../services/gesture_client.dart';

class HandHud extends StatefulWidget {
  final AppState state;
  final GestureClient gestureClient;
  final VoidCallback onOpenSettings;

  const HandHud({
    super.key,
    required this.state,
    required this.gestureClient,
    required this.onOpenSettings,
  });

  @override
  State<HandHud> createState() => _HandHudState();
}

class _HandHudState extends State<HandHud> {
  Offset _pos = const Offset(20, 70);

  @override
  Widget build(BuildContext context) {
    final client = widget.gestureClient;
    final isCollapsed = widget.state.hudCollapsed;

    return Positioned(
      left: _pos.dx,
      top: _pos.dy,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _pos += details.delta;
          });
        },
        child: Container(
          width: 220,
          decoration: BoxDecoration(
            color: const Color(0xFF1E2024).withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF333740), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: const BoxDecoration(
                  color: Color(0xFF282B33),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(9),
                    topRight: Radius.circular(9),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.drag_indicator, size: 14, color: Color(0xFF888E9B)),
                    const SizedBox(width: 4),
                    const Text(
                      'HAND',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.settings, size: 13, color: Color(0xFFB0B4BE)),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: widget.onOpenSettings,
                      tooltip: 'Server Settings',
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: widget.state.toggleHudCollapsed,
                      child: Icon(
                        isCollapsed ? Icons.expand_more : Icons.remove,
                        size: 16,
                        color: const Color(0xFFB0B4BE),
                      ),
                    ),
                  ],
                ),
              ),

              if (!isCollapsed) ...[
                // Camera preview feed
                Container(
                  height: 140,
                  width: double.infinity,
                  color: Colors.black,
                  child: client.previewImage != null
                      ? Image.memory(
                          client.previewImage!,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        )
                      : Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                client.isConnected ? Icons.videocam : Icons.videocam_off,
                                size: 30,
                                color: const Color(0xFF555964),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                client.isConnected ? 'Waiting for camera frame...' : 'Backend offline',
                                style: const TextStyle(color: Color(0xFF888E9B), fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                ),

                // Metrics / Status bar
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'POSE: ${client.lastCursor?.pose.toUpperCase() ?? "NONE"}',
                            style: const TextStyle(
                              color: Color(0xFFFFD400),
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            '${client.fps.toStringAsFixed(0)} FPS',
                            style: const TextStyle(
                              color: Color(0xFF888E9B),
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'HAND: ${client.lastCursor?.hand ?? "—"}',
                              style: const TextStyle(color: Color(0xFFCCCED4), fontSize: 10),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              client.statusMessage ?? 'Ready',
                              style: const TextStyle(color: Color(0xFF888E9B), fontSize: 9),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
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
