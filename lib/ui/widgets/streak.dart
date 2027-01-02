import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../logic/history.dart';
import '../theme.dart';
import '../screens/share_story.dart';
import '../stories.dart';
import 'common.dart';

/// Explains the streak and the rest days that protect it.
Future<void> showStreak(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => const _StreakSheet(),
);

class _StreakSheet extends StatelessWidget {
  const _StreakSheet();

  @override
  Widget build(BuildContext context) {
    final h = AppScope.of(context).history;
    final now = DateTime.now();
    final s = h.streak(now);
    final c = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Text(
              s.days == 1 ? '1 day' : '${s.days} days',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 44,
                height: 1.1,
                fontVariations: wide,
              ),
            ),
            Text(
              s.days == 0
                  ? 'Reach your goal today to start a streak.'
                  : 'Your longest streak is ${h.longestStreak(now)}.',
              textAlign: TextAlign.center,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 12,
              children: [
                for (var i = 0; i < Streak.most; i++)
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < s.rests
                          ? Hue.sleep
                          : c.surfaceContainerHighest,
                    ),
                    child: Icon(
                      Icons.bedtime,
                      size: 30,
                      color: i < s.rests ? onAccent : c.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            Text(
              s.rests == 1
                  ? '1 rest day in hand'
                  : '${s.rests} rest days in hand',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (s.rests < Streak.most) ...[
              ProgressBar(1 - s.untilNext / Streak.every, color: Hue.sleep),
              Note(
                'Next one after ${s.untilNext} more goal '
                '${s.untilNext == 1 ? 'day' : 'days'}.',
              ),
            ],
            if (s.days > 1)
              MainButton(
                label: 'Share my streak',
                icon: Icons.ios_share,
                onPressed: () => openStory(context, streakStory(s.days)),
              ),
            const Note(
              'Every 7 goal days in a streak earn a rest day, and you can keep '
              'two. If you miss a day, one is used by itself and your streak '
              'goes on.',
            ),
          ],
        ),
      ),
    );
  }
}
