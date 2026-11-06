import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';

const _weekdays = [
  'Montag',
  'Dienstag',
  'Mittwoch',
  'Donnerstag',
  'Freitag',
  'Samstag',
  'Sonntag',
];
const _months = [
  'Januar',
  'Februar',
  'März',
  'April',
  'Mai',
  'Juni',
  'Juli',
  'August',
  'September',
  'Oktober',
  'November',
  'Dezember',
];

String greetingFor(int hour) {
  if (hour < 11) return tr('Guten Morgen');
  if (hour < 18) return tr('Guten Tag');
  return tr('Guten Abend');
}

String formatLongDate(DateTime date) => tr('{weekday}, {day}. {month}', {
  'weekday': tr(_weekdays[date.weekday - 1]),
  'day': date.day,
  'month': tr(_months[date.month - 1]),
});

class GreetingHeader extends StatelessWidget {
  const GreetingHeader({
    super.key,
    required this.now,
    required this.streak,
    required this.onOpenSettings,
  });

  final DateTime now;
  final int streak;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatLongDate(now),
                  style: TextStyle(fontSize: 13, color: colors.muted),
                ),
                const SizedBox(height: 2),
                Text(
                  greetingFor(now.hour),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                    letterSpacing: -0.6,
                  ),
                ),
              ],
            ),
          ),
          _StreakBadge(streak: streak),
          const SizedBox(width: 8),
          _CircleButton(
            icon: Icons.settings_outlined,
            label: tr('Einstellungen'),
            onPressed: onOpenSettings,
          ),
        ],
      ),
    );
  }
}

class _StreakBadge extends StatelessWidget {
  const _StreakBadge({required this.streak});

  final int streak;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Semantics(
      label: tr('Serie: {streak} {unit}', {
        'streak': streak,
        'unit': tr(streak == 1 ? 'Tag' : 'Tage'),
      }),
      excludeSemantics: true,
      child: Container(
        height: 44,
        padding: const EdgeInsets.only(left: 12, right: 14),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.local_fire_department_outlined,
              size: 20,
              color: colors.warning,
            ),
            const SizedBox(width: 4),
            Text(
              '$streak',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return IconButton(
      onPressed: onPressed,
      tooltip: label,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        fixedSize: const Size.square(44),
        foregroundColor: colors.muted,
        backgroundColor: colors.background,
        side: BorderSide(color: colors.border),
      ),
    );
  }
}
