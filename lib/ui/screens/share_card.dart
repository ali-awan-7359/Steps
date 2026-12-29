import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_state.dart';
import '../../logic/dates.dart';
import '../../logic/metrics.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/progress_ring.dart';

/// A picture of the day that can be sent to friends.
class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key});

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  final _card = GlobalKey();

  Future<void> _share() async {
    final box = _card.currentContext!.findRenderObject()!;
    final image = await (box as RenderRepaintBoundary).toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(data!.buffer.asUint8List(), mimeType: 'image/png'),
        ],
        fileNameOverrides: ['steps-${dayKey(DateTime.now())}.png'],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Share your day')),
    body: PageList(
      children: [
        RepaintBoundary(key: _card, child: const DayCard()),
        GradientButton(
          label: 'Share picture',
          icon: Icons.ios_share,
          onPressed: _share,
        ),
      ],
    ),
  );
}

class DayCard extends StatelessWidget {
  const DayCard({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final now = DateTime.now();
    final day = app.history.day(now);
    final goal = app.history.goalOn(now);
    final accent = Look.of(context).accent;
    const white = Colors.white;
    Widget stat(String v, String l) => Expanded(
      child: Column(
        children: [
          Text(
            v,
            style: const TextStyle(
              color: white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(l, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xFF0B0F1E), accent.from, .28)!,
            const Color(0xFF0B0F1E),
            Color.lerp(const Color(0xFF0B0F1E), accent.to, .4)!,
          ],
        ),
      ),
      child: Column(
        spacing: 22,
        children: [
          Text(
            shortDay(now),
            style: const TextStyle(color: Colors.white70, fontSize: 18),
          ),
          ProgressRing(
            fraction: day.steps / goal,
            size: 220,
            child: Column(
              children: [
                Text(
                  fmtInt(day.steps),
                  style: const TextStyle(
                    color: white,
                    fontSize: 48,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'steps',
                  style: TextStyle(color: Colors.white70, fontSize: 18),
                ),
              ],
            ),
          ),
          Row(
            children: [
              stat(
                app.units
                    .distance(app.body.distanceM(day.steps))
                    .toStringAsFixed(2),
                app.units.distanceUnit,
              ),
              stat('${app.body.stepKcal(day.steps).round()}', 'kcal'),
              stat('${app.history.currentStreak(now)}', 'day streak'),
            ],
          ),
        ],
      ),
    );
  }
}
