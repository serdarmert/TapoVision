import 'package:flutter/material.dart';

import '../theme/colors.dart';

class ShortcutsDialog extends StatelessWidget {
  const ShortcutsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: SizedBox(
        width: 340,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.keyboard_outlined,
                    color: AppColors.accent,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Keyboard shortcuts',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 17),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const _ShortcutRow(keys: '↑ / ↓', label: 'Switch camera'),
              const _ShortcutRow(keys: 'M', label: 'Mute / Unmute'),
              const _ShortcutRow(keys: 'S', label: 'Save snapshot'),
              const _ShortcutRow(keys: 'V', label: 'Start / Stop recording'),
              const _ShortcutRow(keys: 'R', label: 'Reconnect stream'),
              const _ShortcutRow(keys: 'B', label: 'Toggle sidebar'),
              const _ShortcutRow(keys: 'P', label: 'Pin window on top'),
              const _ShortcutRow(
                keys: 'F11 / Double-click',
                label: 'Toggle fullscreen',
              ),
              const _ShortcutRow(keys: 'Esc', label: 'Exit fullscreen'),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({required this.keys, required this.label});

  final String keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF1F2731),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF2E3845)),
            ),
            child: Text(
              keys,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
