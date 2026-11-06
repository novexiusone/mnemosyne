import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../widgets/input_decoration.dart';
import '../../widgets/surface.dart';
import 'account_service.dart';
import 'password_reset_screen.dart';

enum _Mode { signIn, register }

/// The first screen without a chosen connection: sign in or register against
/// a server, or continue offline.
class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.service,
    required this.onConnected,
    required this.onOffline,
    this.initialServer,
  });

  final AccountService service;
  final ValueChanged<Uri> onConnected;
  final VoidCallback onOffline;
  final Uri? initialServer;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  var _mode = _Mode.signIn;
  late final _server = TextEditingController(
    text: widget.initialServer?.toString() ?? '',
  );
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  var _busy = false;
  var _obscured = true;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    for (final controller in [_server, _email, _password, _repeat]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _switchMode(_Mode mode) => setState(() {
    _mode = mode;
    _error = null;
    _notice = null;
  });

  Future<void> _submit() async {
    final server = parseServerUrl(_server.text);
    final error = server == null
        ? tr('Bitte gib die Adresse deines Servers ein.')
        : _mode == _Mode.register && _password.text != _repeat.text
        ? tr('Die Passwörter stimmen nicht überein.')
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      if (_mode == _Mode.signIn) {
        await widget.service.signIn(
          server: server!,
          email: _email.text,
          password: _password.text,
        );
        widget.onConnected(server);
        return;
      }
      final outcome = await widget.service.register(
        server: server!,
        email: _email.text,
        password: _password.text,
      );
      switch (outcome) {
        case SignedUp():
          widget.onConnected(server);
          return;
        case VerificationRequired():
          setState(() {
            _mode = _Mode.signIn;
            _repeat.clear();
            _notice = tr(
              'Fast geschafft: Bestätige den Link in deiner E-Mail und melde '
              'dich dann an.',
            );
          });
      }
    } catch (error) {
      setState(() => _error = accountErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final server = parseServerUrl(_server.text);
    if (server == null) {
      setState(() => _error = tr('Bitte gib die Adresse deines Servers ein.'));
      return;
    }
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PasswordResetScreen(
          service: widget.service,
          server: server,
          email: _email.text,
        ),
      ),
    );
    if (changed == true && mounted) {
      setState(() {
        _password.clear();
        _error = null;
        _notice = tr(
          'Passwort geändert. Melde dich mit dem neuen Passwort an.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final registering = _mode == _Mode.register;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 32, 16, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Welcome(),
                    const SizedBox(height: 24),
                    Surface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<_Mode>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(
                                value: _Mode.signIn,
                                label: Text(tr('Anmelden')),
                              ),
                              ButtonSegment(
                                value: _Mode.register,
                                label: Text(tr('Registrieren')),
                              ),
                            ],
                            selected: {_mode},
                            onSelectionChanged: _busy
                                ? null
                                : (selection) => _switchMode(selection.single),
                          ),
                          const SizedBox(height: 20),
                          _Label('Server'),
                          TextField(
                            controller: _server,
                            enabled: !_busy,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            decoration: inputDecoration(
                              context,
                              hint: 'sync.example.com',
                            ),
                          ),
                          const SizedBox(height: 14),
                          _Label(tr('E-Mail')),
                          TextField(
                            controller: _email,
                            enabled: !_busy,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            autofillHints: const [AutofillHints.email],
                            textInputAction: TextInputAction.next,
                            decoration: inputDecoration(
                              context,
                              hint: 'name@example.com',
                            ),
                          ),
                          const SizedBox(height: 14),
                          _Label(tr('Passwort')),
                          TextField(
                            controller: _password,
                            enabled: !_busy,
                            obscureText: _obscured,
                            autocorrect: false,
                            enableSuggestions: false,
                            autofillHints: [
                              registering
                                  ? AutofillHints.newPassword
                                  : AutofillHints.password,
                            ],
                            textInputAction: registering
                                ? TextInputAction.next
                                : TextInputAction.done,
                            onSubmitted: registering ? null : (_) => _submit(),
                            decoration:
                                inputDecoration(
                                  context,
                                  hint: registering
                                      ? tr('Mindestens 12 Zeichen')
                                      : null,
                                ).copyWith(
                                  suffixIcon: IconButton(
                                    onPressed: () =>
                                        setState(() => _obscured = !_obscured),
                                    tooltip: _obscured
                                        ? tr('Passwort zeigen')
                                        : tr('Passwort verbergen'),
                                    icon: Icon(
                                      _obscured
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                          ),
                          if (registering) ...[
                            const SizedBox(height: 14),
                            _Label(tr('Passwort wiederholen')),
                            TextField(
                              controller: _repeat,
                              enabled: !_busy,
                              obscureText: _obscured,
                              autocorrect: false,
                              enableSuggestions: false,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _submit(),
                              decoration: inputDecoration(context),
                            ),
                          ],
                          if (_error case final error?) ...[
                            const SizedBox(height: 14),
                            _Message(text: error, error: true),
                          ],
                          if (_notice case final notice?) ...[
                            const SizedBox(height: 14),
                            _Message(text: notice, error: false),
                          ],
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _busy ? null : _submit,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  radiusControl,
                                ),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: _busy
                                ? SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: colors.muted,
                                    ),
                                  )
                                : Text(
                                    registering
                                        ? tr('Konto erstellen')
                                        : tr('Anmelden'),
                                  ),
                          ),
                          if (!registering) ...[
                            const SizedBox(height: 4),
                            TextButton(
                              onPressed: _busy ? null : _forgotPassword,
                              child: Text(tr('Passwort vergessen?')),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton(
                      onPressed: _busy ? null : widget.onOffline,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        foregroundColor: colors.foreground,
                        side: BorderSide(color: colors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(radiusControl),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(tr('Offline nutzen')),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        'Ohne Konto bleiben deine Karten nur auf diesem Gerät. '
                        'Anmelden kannst du dich später in den Einstellungen.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.accent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.layers, color: colors.onAccent),
          ),
          const SizedBox(height: 16),
          Text(
            tr('Willkommen bei Mnemosyne'),
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w600,
              height: 1.15,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Melde dich an, um deine Karten mit deinen anderen Geräten zu '
              'synchronisieren.',
            ),
            style: TextStyle(fontSize: 15, height: 1.4, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.error});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: error ? colors.dangerSoft : colors.successSoft,
          borderRadius: BorderRadius.circular(radiusControl),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: error ? colors.danger : colors.success,
          ),
        ),
      ),
    );
  }
}
