import 'package:flutter/material.dart';
import '../models/app_state.dart';

class ApprovalBanner extends StatelessWidget {
  final AppState state;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const ApprovalBanner({
    super.key,
    required this.state,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final tx = state.pendingApproval;
    if (tx == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFF1E2024),
        border: Border(bottom: BorderSide(color: Color(0xFFFFD400), width: 2)),
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'PREVIEW — NOT SAVED YET',
                style: TextStyle(
                  color: Color(0xFFFFD400),
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
              Text(
                tx.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const Spacer(),
          ElevatedButton.icon(
            onPressed: onAccept,
            icon: const Icon(Icons.check, size: 16),
            label: const Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('✓ ACCEPT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
                Text('FIST · ENTER', style: TextStyle(fontSize: 8, color: Colors.white70)),
              ],
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF28A745),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: onReject,
            icon: const Icon(Icons.close, size: 16),
            label: const Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('✕ REJECT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
                Text('V-SIGN · ESC', style: TextStyle(fontSize: 8, color: Colors.white70)),
              ],
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFFF4D4F),
              side: const BorderSide(color: Color(0xFFFF4D4F)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            ),
          ),
        ],
      ),
    );
  }
}
