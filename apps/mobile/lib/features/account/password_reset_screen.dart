import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/input_decoration.dart';
import '../../widgets/surface.dart';
import 'account_service.dart';

/// Requests a reset code by email and sets a new password with it. Pops with
/// `true` once the password was changed.
class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen({
    super.key,
    required this.service,
    required this.server,
    required this.email,
  });

  final AccountService service;
  final Uri server;
  final String email;

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  var _codeSent = false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_email, _code, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestCode() => _run(() async {
    await widget.service.requestPasswordReset(
      server: widget.server,
      email: _email.text,
    );
    setState(() => _codeSent = true);
  });

  Future<void> _reset() => _run(() async {
    await widget.service.resetPassword(
      server: widget.server,
      email: _email.text,
      code: _code.text,
      newPassword: _password.text,
    );
    if (mounted) Navigator.of(context).pop(true);
  });

  String _message(Object error) => switch (error) {
    ApiException(statusCode: 401) => tr(
      'Der Code ist ungültig oder abgelaufen.',
    ),
    _ => accountErrorMessage(error),
  };

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Passwort zurücksetzen')),
        backgroundColor: colors.page,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _codeSent
                      ? tr(
                          'Wenn es ein Konto gibt, haben wir dir einen Code '
                          'geschickt. Gib ihn mit deinem neuen Passwort ein.',
                        )
                      : tr(
                          'Wir schicken dir einen Code, mit dem du ein neues '
                          'Passwort festlegst. Deine synchronisierten Daten '
                          'sind mit dem alten Passwort verschlüsselt: Sie '
                          'bleiben nur erhalten, wenn du dich danach auf '
                          'einem Gerät anmeldest, auf dem du noch '
                          'eingeloggt warst.',
                        ),
                  style: TextStyle(height: 1.4, color: colors.muted),
                ),
                const SizedBox(height: 16),
                if (!_codeSent)
                  TextField(
                    controller: _email,
                    enabled: !_busy,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: inputDecoration(context, hint: tr('E-Mail')),
                  )
                else ...[
                  TextField(
                    controller: _code,
                    enabled: !_busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: inputDecoration(context, hint: 'Code'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    enabled: !_busy,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: inputDecoration(
                      context,
                      hint: tr('Neues Passwort, mindestens 12 Zeichen'),
                    ),
                  ),
                ],
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(error, style: TextStyle(color: colors.danger)),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : (_codeSent ? _reset : _requestCode),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radiusControl),
                    ),
                  ),
                  child: Text(
                    _codeSent ? tr('Passwort ändern') : tr('Code anfordern'),
                  ),
                ),
                if (_codeSent)
                  TextButton(
                    onPressed: _busy ? null : _requestCode,
                    child: Text(tr('Code erneut senden')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
