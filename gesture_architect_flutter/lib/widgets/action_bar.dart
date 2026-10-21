import 'package:flutter/material.dart';
import '../models/architectural_model.dart';
import '../models/app_state.dart';
import '../models/history.dart';

class ActionBar extends StatelessWidget {
  final ArchitecturalModel model;
  final AppState state;
  final HistoryManager history;
  final void Function(String msg, [bool isError]) onNotify;

  const ActionBar({
    super.key,
    required this.model,
    required this.state,
    required this.history,
    required this.onNotify,
  });

  @override
  Widget build(BuildContext context) {
    final sel = state.selection;
    if (sel == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: const Color(0xFF333740)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Item tag
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF0047FF),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              sel.kind.name.toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Wall-specific actions
          if (sel.kind == SelectionKind.wall) ...[
            _ActionButton(
              label: '-10 cm',
              icon: Icons.remove,
              onPressed: () {
                final w = model.getWall(sel.id);
                if (w != null && w.length > 0.20) {
                  history.record('Shorten wall', () {
                    model.scaleWall(w.id, (w.length - 0.10) / w.length);
                  });
                }
              },
            ),
            _ActionButton(
              label: '+10 cm',
              icon: Icons.add,
              onPressed: () {
                final w = model.getWall(sel.id);
                if (w != null) {
                  history.record('Lengthen wall', () {
                    model.scaleWall(w.id, (w.length + 0.10) / w.length);
                  });
                }
              },
            ),
            _ActionButton(
              label: 'ROTATE 90°',
              icon: Icons.rotate_right,
              onPressed: () {
                history.record('Rotate wall 90°', () {
                  model.rotateWall(sel.id, 90);
                });
              },
            ),
            _ActionButton(
              label: 'SPLIT',
              icon: Icons.call_split,
              onPressed: () {
                history.record('Split wall', () {
                  final res = model.splitWall(sel.id);
                  if (res.ok) {
                    onNotify('Wall split into two pieces');
                  }
                });
              },
            ),
          ],

          // Opening-specific actions
          if (sel.kind == SelectionKind.opening) ...[
            _ActionButton(
              label: 'FLIP HINGE',
              icon: Icons.swap_horiz,
              onPressed: () {
                final op = model.getOpening(sel.id);
                if (op != null) {
                  history.record('Flip hinge', () {
                    model.updateOpening(op.id, hinge: op.hinge == 'left' ? 'right' : 'left');
                  });
                }
              },
            ),
            _ActionButton(
              label: 'FLIP SWING',
              icon: Icons.swap_vert,
              onPressed: () {
                final op = model.getOpening(sel.id);
                if (op != null) {
                  history.record('Flip swing', () {
                    model.updateOpening(op.id, swing: op.swing == 'in' ? 'out' : 'in');
                  });
                }
              },
            ),
          ],

          // Furniture-specific actions
          if (sel.kind == SelectionKind.furniture) ...[
            _ActionButton(
              label: 'ROTATE 90°',
              icon: Icons.rotate_right,
              onPressed: () {
                history.record('Rotate furniture 90°', () {
                  model.rotateFurniture(sel.id, 90);
                });
              },
            ),
          ],

          // Lock toggle
          _ActionButton(
            label: _isLocked(sel) ? 'UNLOCK' : 'LOCK',
            icon: _isLocked(sel) ? Icons.lock_open : Icons.lock_outline,
            onPressed: () {
              history.record('Toggle lock', () {
                model.toggleLock(sel.kind.name, sel.id);
              });
            },
          ),

          // Delete
          _ActionButton(
            label: 'DELETE',
            icon: Icons.delete_outline,
            color: const Color(0xFFFF4D4F),
            onPressed: () {
              history.record('Delete selection', () {
                if (sel.kind == SelectionKind.wall) model.removeWall(sel.id);
                if (sel.kind == SelectionKind.opening) model.removeOpening(sel.id);
                if (sel.kind == SelectionKind.furniture) model.removeFurniture(sel.id);
                state.select(null);
              });
            },
          ),

          const SizedBox(width: 4),
          // Nudge arrows
          _NudgeGroup(
            onNudge: (dx, dy) {
              if (sel.kind == SelectionKind.wall) {
                history.record('Nudge wall', () => model.moveWall(sel.id, dx, dy));
              } else if (sel.kind == SelectionKind.furniture) {
                history.record('Nudge furniture', () => model.moveFurniture(sel.id, dx, dy));
              }
            },
          ),
        ],
      ),
    );
  }

  bool _isLocked(SelectedItem sel) {
    if (sel.kind == SelectionKind.wall) return model.getWall(sel.id)?.locked ?? false;
    if (sel.kind == SelectionKind.opening) return model.getOpening(sel.id)?.locked ?? false;
    if (sel.kind == SelectionKind.furniture) return model.getFurnitureItem(sel.id)?.locked ?? false;
    return false;
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? color;
  final VoidCallback onPressed;

  const _ActionButton({
    required this.label,
    required this.icon,
    this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? const Color(0xFFD4D7E0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: TextButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 14, color: c),
        label: Text(
          label,
          style: TextStyle(
            color: c,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          backgroundColor: const Color(0xFF2A2E37),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
    );
  }
}

class _NudgeGroup extends StatelessWidget {
  final void Function(double dx, double dy) onNudge;

  const _NudgeGroup({required this.onNudge});

  @override
  Widget build(BuildContext context) {
    const step = 0.25; // 25 cm per arrow click
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _arrowBtn(Icons.arrow_back, () => onNudge(-step, 0)),
        _arrowBtn(Icons.arrow_upward, () => onNudge(0, -step)),
        _arrowBtn(Icons.arrow_downward, () => onNudge(0, step)),
        _arrowBtn(Icons.arrow_forward, () => onNudge(step, 0)),
      ],
    );
  }

  Widget _arrowBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.all(4),
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(
          color: const Color(0xFF2A2E37),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Icon(icon, size: 12, color: const Color(0xFFB0B4BE)),
      ),
    );
  }
}
