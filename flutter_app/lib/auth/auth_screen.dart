import 'package:flutter/material.dart';

import '../core/loader.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../services/invites.dart';

/// Signing in, creating an account or playing as a guest. With [keepGuest], a guest creates the account
/// that keeps what they have.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.keepGuest = false});
  final bool keepGuest;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _username = TextEditingController();
  late bool _registering = widget.keepGuest;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final backend = Services.of(context).backend;
    final messenger = ScaffoldMessenger.of(context);
    await attempt(context, () async {
      final email = _email.text.trim();
      if (widget.keepGuest) {
        final done =
            await backend.registerGuest(email, _password.text, _username.text);
        messenger.showSnackBar(SnackBar(
            content: Text(done
                ? 'Your account is ready. Everything you had is still yours.'
                : 'Check your email to confirm the account. Until then you keep playing as a guest.')));
        if (mounted) Navigator.pop(context);
        return;
      }
      if (!_registering) return backend.signIn(email, _password.text);
      if (!await backend.signUp(email, _password.text, _username.text)) {
        messenger.showSnackBar(const SnackBar(
          content:
              Text('Check your email to confirm the account, then sign in.'),
        ));
        if (mounted) setState(() => _registering = false);
      }
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _playAsGuest() async {
    setState(() => _busy = true);
    await attempt(context, Services.of(context).backend.signInAsGuest);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final action = _registering ? 'Create account' : 'Sign in';
    return Scaffold(
      body: Scene(
        'start',
        child: SafeArea(
          child: Panes(
            leftShare: 54,
            padding: const EdgeInsets.fromLTRB(24, 14, 18, 14),
            left: Align(
              alignment: Alignment.topLeft,
              heightFactor: 1,
              // Raised, so that the car on the picture stays in view.
              child: Padding(
                padding: const EdgeInsets.only(right: 40, bottom: 150),
                child: FittedBox(
                  child: Text('Ultimate\nStreet Racing',
                      style: speedType(86).copyWith(height: 0.84)),
                ),
              ),
            ),
            right: Glass(
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      if (widget.keepGuest)
                        const Heading('Keep my progress', back: true)
                      else
                        ValueListenableBuilder(
                          valueListenable: Invites.pending,
                          builder: (context, code, _) => code == null
                              ? const SizedBox.shrink()
                              : const Text(
                                  'You are invited to a race! Play as a guest or sign in to join.',
                                  style: TextStyle(
                                      color: Palette.sodium,
                                      fontWeight: FontWeight.w600)),
                        ),
                      if (_registering)
                        TextFormField(
                          controller: _username,
                          decoration:
                              const InputDecoration(labelText: 'Racer name'),
                          validator: (v) => RegExp(r'^[A-Za-z0-9_]{3,20}$')
                                  .hasMatch(v ?? '')
                              ? null
                              : 'Use 3 to 20 letters, numbers or underscores',
                        ),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(labelText: 'Email'),
                        validator: (v) => (v ?? '').contains('@')
                            ? null
                            : 'Enter your email address',
                      ),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        autofillHints: const [AutofillHints.password],
                        decoration:
                            const InputDecoration(labelText: 'Password'),
                        validator: (v) => (v ?? '').length >= 8
                            ? null
                            : 'Passwords have at least 8 characters',
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(action),
                      ),
                      if (!widget.keepGuest) ...[
                        OutlinedButton(
                          onPressed: _busy ? null : _playAsGuest,
                          child: const Text('Play as guest'),
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () =>
                                  setState(() => _registering = !_registering),
                          child: Text(_registering
                              ? 'I already have an account'
                              : 'Create an account'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
