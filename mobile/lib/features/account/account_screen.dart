import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/auth/account_api.dart';
import '../../core/auth/authentication_manager.dart';
import '../../core/network/socket_manager.dart';
import '../../core/ui/components.dart';
import '../leaderboard/leaderboard_screen.dart';
import '../login/login_screen.dart';
import 'account_auth_screen.dart';
import 'account_widgets.dart';

/// Home > Account: who you are signed in as, sign out, and delete the account.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool busy = false;

  Future<void> _signOut() async {
    final sure = await confirmAction(context,
        title: 'Sign out?',
        message: 'You can sign in again any time with your username and password.',
        confirm: 'Sign out',
        cancel: 'Stay',
        emoji: null);
    if (!sure || !mounted) return;
    final auth = context.read<AuthenticationManager>();
    final socket = context.read<SocketManager>();
    final nav = Navigator.of(context);
    socket.disconnect();
    await auth.signOut();
    nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  Future<void> _delete() async {
    final password = await showDialog<String>(
        context: context, builder: (_) => const _DeleteAccountDialog());
    if (password == null || !mounted) return;
    final auth = context.read<AuthenticationManager>();
    final socket = context.read<SocketManager>();
    final nav = Navigator.of(context);
    setState(() => busy = true);
    try {
      await auth.deleteAccount(password);
      socket.disconnect();
      if (!mounted) return;
      showToast(context, 'Your account has been deleted.', tone: Tone.success);
      nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    } on AccountException catch (e) {
      if (mounted) showToast(context, e.message, tone: Tone.warn, duration: const Duration(seconds: 4));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthenticationManager>();
    final t = context.tk;
    if (!auth.isAccount) {
      return AccountPage(children: [
        const PageHeader(label: 'Account', title: 'Playing as guest'),
        const SizedBox(height: 12),
        InfoCard(
            title: 'Guest: ${auth.displayName}',
            child: const Text('Guests can play every game but are not ranked on the leaderboard. '
                'Create an account with a username and password to be ranked.')),
        const SizedBox(height: 8),
        GoldButton('Create account',
            height: 54,
            fontSize: 19,
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const AccountAuthScreen(startWithSignUp: true)))),
        const SizedBox(height: 10),
        KitButton('Sign in',
            height: 52,
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const AccountAuthScreen()))),
      ]);
    }
    return AccountPage(children: [
      const PageHeader(label: 'Account', title: 'Your account'),
      const SizedBox(height: 12),
      InfoCard(
          title: 'Signed in as ${auth.displayName}',
          child: const Text('Your online wins count for the leaderboard while you are signed in.')),
      KitButton('Leaderboard',
          icon: GameIcons.trophy,
          height: 52,
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const LeaderboardScreen()))),
      const SizedBox(height: 10),
      KitButton('Sign out', height: 52, onPressed: busy ? null : _signOut),
      const SizedBox(height: 24),
      const InfoCard(
          title: 'Delete account',
          child: Text('Deletes your username, password and online wins from our server straight away. '
              'You will leave the leaderboard. This cannot be undone. '
              'You can also ask for deletion on the web at the server\'s /delete-account page.')),
      KitButton(busy ? 'Deleting…' : 'Delete account',
          key: const Key('account_delete'),
          style: KitButtonStyle.danger,
          height: 52,
          onPressed: busy ? null : _delete),
      const SizedBox(height: 8),
      Text('Ranks and wins are kept on the server; records on this phone stay on this phone.',
          textAlign: TextAlign.center,
          style: t.styles.bodySmall.copyWith(color: t.onLight ? t.onBg : t.label)),
    ]);
  }
}

/// Asks for the password to confirm deletion. Pops the password, or null.
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();
  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final ctrl = TextEditingController();
  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Delete your account?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Enter your password to confirm. Your username, password and wins are deleted for good.'),
          const SizedBox(height: 12),
          AccountField(
              fieldKey: const Key('delete_password'),
              controller: ctrl,
              hint: 'Password',
              obscure: true,
              maxLength: 72,
              action: TextInputAction.done),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Keep')),
          TextButton(
              key: const Key('delete_confirm'),
              onPressed: () {
                if (ctrl.text.isNotEmpty) Navigator.pop(context, ctrl.text);
              },
              style: TextButton.styleFrom(foregroundColor: StatusColors.danger),
              child: const Text('Delete')),
        ],
      );
}
