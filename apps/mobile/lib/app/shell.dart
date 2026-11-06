import 'package:flutter/material.dart';

import 'i18n.dart';
import '../features/create/create_card_screen.dart';
import '../features/decks/decks_screen.dart';
import '../features/home/home_screen.dart';
import '../features/review/review_screen.dart';
import '../features/settings/settings_controller.dart';
import '../features/settings/settings_screen.dart';
import '../features/sync/sync_controller.dart';
import '../features/sync/sync_status_card.dart';
import '../mnemosyne_backend.dart';
import 'theme.dart';

/// Bottom navigation around the app's main screens. Tabs whose screens do not
/// exist yet say so instead of pretending to work.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.backend,
    required this.settings,
    required this.accountEmail,
    required this.onLeaveAccount,
    this.sync,
  });

  final MnemosyneBackend backend;
  final SettingsController settings;

  /// Null in offline mode.
  final SyncController? sync;

  /// The signed-in user's email, or null in offline mode.
  final String? accountEmail;
  final Future<void> Function() onLeaveAccount;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  var _index = 0;
  // Replaced after settings or a review, so the current tab reloads its data.
  var _contentKey = UniqueKey();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => widget.sync?.synchronize(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _syncSoon() => widget.sync?.synchronize();

  static const _destinations = [
    (icon: Icons.home_outlined, selected: Icons.home, label: 'Übersicht'),
    (icon: Icons.layers_outlined, selected: Icons.layers, label: 'Decks'),
    (icon: Icons.add, selected: Icons.add, label: 'Erstellen'),
    (
      icon: Icons.bar_chart_outlined,
      selected: Icons.bar_chart,
      label: 'Statistik',
    ),
  ];

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => SettingsScreen(
          controller: widget.settings,
          accountEmail: widget.accountEmail,
          onLeaveAccount: widget.onLeaveAccount,
          sync: widget.sync,
        ),
      ),
    );
    if (mounted) setState(() => _contentKey = UniqueKey());
  }

  /// The home and deck screens are rebuilt afterwards to show the new state.
  Future<void> _openReview({String? deckId}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            ReviewScreen(store: widget.backend.local, deckId: deckId),
      ),
    );
    if (!mounted) return;
    setState(() => _contentKey = UniqueKey());
    _syncSoon();
  }

  Widget _screen() => switch (_index) {
    0 => HomeScreen(
      key: _contentKey,
      store: widget.backend.local,
      onStartReview: _openReview,
      onOpenSettings: _openSettings,
      notice: switch (widget.sync) {
        final sync? => SyncNotice(controller: sync),
        null => null,
      },
      changes: widget.sync?.revision,
      onRefresh: widget.sync?.synchronize,
    ),
    1 => DecksScreen(
      key: _contentKey,
      store: widget.backend.local,
      onStudy: (deck) => _openReview(deckId: deck.id),
      defaultNewCards: widget.settings.settings.newCardsPerDay,
      onChanged: _syncSoon,
      changes: widget.sync?.revision,
    ),
    2 => CreateCardScreen(
      store: widget.backend.local,
      onCreated: _syncSoon,
      onOpenDecks: () => setState(() => _index = 1),
    ),
    _ => _ComingSoon(title: tr(_destinations[_index].label)),
  };

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Scaffold(
      body: SafeArea(bottom: false, child: _screen()),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.border)),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (index) => setState(() => _index = index),
          destinations: [
            for (final destination in _destinations)
              NavigationDestination(
                icon: Icon(destination.icon),
                selectedIcon: Icon(destination.selected),
                label: tr(destination.label),
              ),
          ],
        ),
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(tr('Kommt bald.'), style: TextStyle(color: colors.muted)),
        ],
      ),
    );
  }
}
