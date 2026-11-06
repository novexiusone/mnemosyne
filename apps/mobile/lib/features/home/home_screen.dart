import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import 'activity_heatmap.dart';
import 'greeting_header.dart';
import 'home_data.dart';
import 'score_card.dart';
import 'today_card.dart';

/// Loads the home data from [store] and reloads it on pull-to-refresh.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    required this.onStartReview,
    required this.onOpenSettings,
    this.notice,
    this.changes,
    this.onRefresh,
  });

  final LocalStore store;
  final VoidCallback onStartReview;
  final VoidCallback onOpenSettings;

  /// Shown under the greeting, e.g. when sync needs attention.
  final Widget? notice;

  /// Reloads the data whenever it notifies, e.g. after a sync pulled changes.
  final Listenable? changes;

  /// Runs before reloading on pull-to-refresh, e.g. a sync.
  final Future<void> Function()? onRefresh;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<HomeData> _data = HomeData.load(widget.store);

  @override
  void initState() {
    super.initState();
    widget.changes?.addListener(_reload);
  }

  @override
  void dispose() {
    widget.changes?.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final next = HomeData.load(widget.store);
    setState(() {
      _data = next;
    });
    await next;
  }

  Future<void> _refresh() async {
    await widget.onRefresh?.call();
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<HomeData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _LoadError(onRetry: _reload);
        }
        final data = snapshot.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: HomeView(
            data: data,
            onStartReview: widget.onStartReview,
            onOpenSettings: widget.onOpenSettings,
            notice: widget.notice,
          ),
        );
      },
    );
  }
}

class HomeView extends StatelessWidget {
  const HomeView({
    super.key,
    required this.data,
    required this.onStartReview,
    required this.onOpenSettings,
    this.notice,
  });

  final HomeData data;
  final VoidCallback onStartReview;
  final VoidCallback onOpenSettings;
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      children: [
        GreetingHeader(
          now: data.now,
          streak: data.streak,
          onOpenSettings: onOpenSettings,
        ),
        ?notice,
        const SizedBox(height: 14),
        ScoreCard(score: data.score),
        const SizedBox(height: 14),
        TodayCard(data: data, onStart: onStartReview),
        const SizedBox(height: 14),
        ActivityHeatmap(activity: data.activity, today: data.now),
      ],
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr('Übersicht konnte nicht geladen werden.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onRetry,
              child: Text(tr('Erneut versuchen')),
            ),
          ],
        ),
      ),
    );
  }
}
