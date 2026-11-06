import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/input_decoration.dart';
import '../../widgets/surface.dart';
import '../sync/sync_controller.dart';
import '../sync/sync_status_card.dart';
import 'settings_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    required this.accountEmail,
    required this.onLeaveAccount,
    this.sync,
  });

  final SettingsController controller;

  /// Null in offline mode.
  final SyncController? sync;

  /// The signed-in user's email, or null in offline mode.
  final String? accountEmail;
  final Future<void> Function() onLeaveAccount;

  Future<void> _save(BuildContext context, Settings next) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.update(next);
    } on BackendException {
      messenger.showSnackBar(
        SnackBar(
          content: Text(tr('Einstellungen konnten nicht gespeichert werden.')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Einstellungen')),
        backgroundColor: colors.page,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final settings = controller.settings;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _AccountGroup(
                email: accountEmail,
                onLeave: onLeaveAccount,
                sync: sync,
              ),
              const SizedBox(height: 14),
              _Group(
                title: tr('Lernen & FSRS'),
                children: [
                  _NewCardsField(
                    value: settings.newCardsPerDay,
                    onChanged: (value) => _save(
                      context,
                      settings.copyWith(newCardsPerDay: value),
                    ),
                  ),
                  _RetentionSlider(
                    value: settings.desiredRetention,
                    onChanged: (value) => _save(
                      context,
                      settings.copyWith(desiredRetention: value),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Group(
                title: tr('Darstellung'),
                children: [
                  _Field(
                    label: tr('Sprache'),
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: 'de', label: Text(tr('Deutsch'))),
                        ButtonSegment(value: 'en', label: Text(tr('Englisch'))),
                      ],
                      selected: {settings.language},
                      onSelectionChanged: (selection) => _save(
                        context,
                        settings.copyWith(language: selection.single),
                      ),
                    ),
                  ),
                  _Field(
                    label: tr('Farbschema'),
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: 'system', label: Text('System')),
                        ButtonSegment(value: 'light', label: Text(tr('Hell'))),
                        ButtonSegment(value: 'dark', label: Text(tr('Dunkel'))),
                      ],
                      selected: {
                        switch (controller.themeMode) {
                          ThemeMode.light => 'light',
                          ThemeMode.dark => 'dark',
                          ThemeMode.system => 'system',
                        },
                      },
                      onSelectionChanged: (selection) => _save(
                        context,
                        settings.copyWith(theme: selection.single),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AccountGroup extends StatelessWidget {
  const _AccountGroup({
    required this.email,
    required this.onLeave,
    required this.sync,
  });

  final String? email;
  final Future<void> Function() onLeave;
  final SyncController? sync;

  Future<void> _signOut(BuildContext context) async {
    final colors = MnemosyneColors.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: colors.background,
        title: Text(tr('Abmelden?')),
        content: Text(
          tr(
            'Deine Karten bleiben auf diesem Gerät. Zum Synchronisieren meldest '
            'du dich wieder an.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Abbrechen')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Abmelden')),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await onLeave();
  }

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final email = this.email;
    return _Group(
      title: tr('Konto'),
      children: [
        Text(
          email == null
              ? tr(
                  'Offline-Modus: Deine Karten sind nur auf diesem Gerät '
                  'gespeichert.',
                )
              : tr('Angemeldet als {email}', {'email': email}),
          style: TextStyle(fontSize: 14, height: 1.4, color: colors.muted),
        ),
        if (sync case final sync?) SyncSettings(controller: sync),
        OutlinedButton(
          onPressed: email == null ? onLeave : () => _signOut(context),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: email == null ? colors.accent : colors.danger,
            side: BorderSide(color: colors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radiusControl),
            ),
          ),
          child: Text(
            email == null ? tr('Anmelden oder registrieren') : tr('Abmelden'),
          ),
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          for (final child in children) ...[const SizedBox(height: 18), child],
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child, this.description});

  final String label;
  final String? description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        if (description case final description?) ...[
          const SizedBox(height: 2),
          Text(
            description,
            style: TextStyle(fontSize: 13, height: 1.4, color: colors.muted),
          ),
        ],
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}

class _NewCardsField extends StatefulWidget {
  const _NewCardsField({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_NewCardsField> createState() => _NewCardsFieldState();
}

class _NewCardsFieldState extends State<_NewCardsField> {
  late final _text = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_NewCardsField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _text.text = '${widget.value}';
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final value = (int.tryParse(_text.text) ?? widget.value).clamp(0, 9999);
    _text.text = '$value';
    if (value != widget.value) widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return _Field(
      label: tr('Neue Karten pro Tag'),
      description: tr(
        'Standard für neue Decks. Das Limit kann pro Deck abweichen.',
      ),
      child: TextField(
        controller: _text,
        focusNode: _focus,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: inputDecoration(context),
        onSubmitted: (_) => _commit(),
      ),
    );
  }
}

class _RetentionSlider extends StatefulWidget {
  const _RetentionSlider({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_RetentionSlider> createState() => _RetentionSliderState();
}

class _RetentionSliderState extends State<_RetentionSlider> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final percent = ((_dragging ?? widget.value) * 100).round();
    return _Field(
      label: tr('Ziel-Retention: {percent} %', {'percent': percent}),
      description: tr(
        'Höhere Werte verbessern die Erinnerung, erzeugen aber mehr Wiederholungen.',
      ),
      child: Slider(
        value: percent.toDouble(),
        min: 50,
        max: 99,
        divisions: 49,
        label: '$percent %',
        onChanged: (value) => setState(() => _dragging = value / 100),
        onChangeEnd: (value) {
          setState(() => _dragging = null);
          widget.onChanged(value.round() / 100);
        },
      ),
    );
  }
}
