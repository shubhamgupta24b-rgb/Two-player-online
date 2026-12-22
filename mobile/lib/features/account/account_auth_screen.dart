import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config.dart';
import '../../core/auth/account_api.dart';
import '../../core/auth/authentication_manager.dart';
import '../../core/network/socket_manager.dart';
import '../../core/ui/components.dart';
import '../home/home_screen.dart';
import '../leaderboard/official_rules_screen.dart';
import 'account_widgets.dart';

/// Sign in, or create an account with a username and password.
/// [fromStart]: opened from the start page, so success goes to Home; otherwise it pops `true`.
class AccountAuthScreen extends StatefulWidget {
  final bool startWithSignUp;
  final bool fromStart;
  const AccountAuthScreen({
    super.key,
    this.startWithSignUp = false,
    this.fromStart = false,
  });
  @override
  State<AccountAuthScreen> createState() => _AccountAuthScreenState();
}

class _AccountAuthScreenState extends State<AccountAuthScreen> {
  final userCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final pass2Ctrl = TextEditingController();
  late bool signUp = widget.startWithSignUp;
  bool busy = false, show = false, agreed = false;
  String? error;

  @override
  void dispose() {
    userCtrl.dispose();
    passCtrl.dispose();
    pass2Ctrl.dispose();
    super.dispose();
  }

  static final _userRe = RegExp(r'^[A-Za-z][A-Za-z0-9_]{2,19}$');

  /// Checks done on the phone first; the server checks again.
  String? _check() {
    final u = userCtrl.text.trim(), p = passCtrl.text;
    if (u.isEmpty || p.isEmpty) return 'Enter your username and password.';
    if (!signUp) return null;
    if (!_userRe.hasMatch(u)) {
      return 'Username: 3-20 letters, numbers or _, starting with a letter.';
    }
    if (p.length < 8) return 'Password: at least 8 characters.';
    if (!RegExp(r'[A-Za-z]').hasMatch(p) || !RegExp(r'[0-9]').hasMatch(p)) {
      return 'Password: use letters and numbers.';
    }
    if (p.toLowerCase().contains(u.toLowerCase())) {
      return 'Password must not contain your username.';
    }
    if (p != pass2Ctrl.text) return 'The passwords don\'t match.';
    if (!agreed) {
      return 'Please confirm you are 13 or older and accept the Official Rules.';
    }
    return null;
  }

  Future<void> _submit() async {
    final problem = _check();
    if (problem != null) return setState(() => error = problem);
    final auth = context.read<AuthenticationManager>();
    final socket = context.read<SocketManager>();
    final nav = Navigator.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (signUp) {
        await auth.register(userCtrl.text, passCtrl.text);
      } else {
        await auth.signIn(userCtrl.text, passCtrl.text);
      }
      passCtrl.clear();
      pass2Ctrl.clear();
      // Rooms reconnect as the account (wins only count when signed in).
      unawaited(
        socket.connect(AppConfig.serverUrl, auth.token).catchError((_) {}),
      );
      if (!mounted) return;
      showToast(
        context,
        signUp
            ? 'Account created. Welcome, ${auth.displayName}!'
            : 'Signed in as ${auth.displayName}',
        tone: Tone.success,
      );
      if (widget.fromStart) {
        nav.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (_) => false,
        );
      } else {
        nav.pop(true);
      }
    } on AccountException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = AccountException.messageFor('INTERNAL'));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final eye = IconButton(
      tooltip: show ? 'Hide password' : 'Show password',
      onPressed: () => setState(() => show = !show),
      icon: Icon(
        show ? Icons.visibility_off : Icons.visibility,
        color: t.onLight ? FlatPalette.inkMuted : t.label,
      ),
    );
    return AccountPage(
      maxWidth: 460,
      children: [
        PageHeader(
          label: 'Account',
          title: signUp ? 'Create account' : 'Sign in',
        ),
        const SizedBox(height: 10),
        Text(
          'Sign in to be ranked on the online leaderboard. Guests can still play every game.',
          style: t.styles.body.copyWith(color: t.onBgMuted),
        ),
        const SizedBox(height: 16),
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('USERNAME', style: t.styles.label),
              const SizedBox(height: 6),
              AccountField(
                fieldKey: const Key('account_username'),
                controller: userCtrl,
                hint: 'Username',
                autofill: [
                  signUp ? AutofillHints.newUsername : AutofillHints.username,
                ],
              ),
              const SizedBox(height: 12),
              Text('PASSWORD', style: t.styles.label),
              const SizedBox(height: 6),
              AccountField(
                fieldKey: const Key('account_password'),
                controller: passCtrl,
                hint: signUp ? 'At least 8 letters and numbers' : 'Password',
                obscure: !show,
                maxLength: 72,
                suffix: eye,
                autofill: [
                  signUp ? AutofillHints.newPassword : AutofillHints.password,
                ],
                action: signUp ? TextInputAction.next : TextInputAction.go,
                onSubmitted: signUp || busy ? null : (_) => _submit(),
              ),
              if (signUp) ...[
                const SizedBox(height: 12),
                Text('CONFIRM PASSWORD', style: t.styles.label),
                const SizedBox(height: 6),
                AccountField(
                  fieldKey: const Key('account_password2'),
                  controller: pass2Ctrl,
                  hint: 'Type it again',
                  obscure: !show,
                  maxLength: 72,
                  autofill: const [AutofillHints.newPassword],
                  action: TextInputAction.done,
                ),
                const SizedBox(height: 10),
                Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    key: const Key('account_agree'),
                    value: agreed,
                    onChanged: (v) => setState(() => agreed = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    activeColor: Brand.gold,
                    title: Text(
                      'I am 13 or older (under 18: with a parent\'s permission) and accept the Official Rules.',
                      style: t.styles.bodySmall.copyWith(color: t.onBg),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(kTouchTarget, kTouchTarget),
                    ),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const OfficialRulesScreen(),
                      ),
                    ),
                    child: const Text('Read the Official Rules'),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        GoldButton(
          busy ? 'Please wait…' : (signUp ? 'Create account' : 'Sign in'),
          height: 56,
          fontSize: 20,
          onPressed: busy ? null : _submit,
        ),
        // Under the button, not above it: an error arriving after the tap must not move
        // the button the thumb is still on.
        if (error != null) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              error!,
              key: const Key('account_error'),
              textAlign: TextAlign.center,
              style: t.styles.body.copyWith(
                color: StatusColors.danger,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        TextButton(
          key: const Key('account_switch'),
          style: TextButton.styleFrom(
            minimumSize: const Size(kTouchTarget, kTouchTarget),
          ),
          onPressed: busy
              ? null
              : () => setState(() {
                  signUp = !signUp;
                  error = null;
                }),
          child: Text(
            signUp ? 'Have an account? Sign in' : 'New here? Create an account',
            style: const TextStyle(
              fontFamily: Fonts.body,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your password is sent over a secure connection and stored only as a secure hash. '
          'There is no password reset, so keep it safe.',
          textAlign: TextAlign.center,
          style: t.styles.bodySmall.copyWith(
            color: t.onLight ? t.onBg : t.label,
          ),
        ),
      ],
    );
  }
}
