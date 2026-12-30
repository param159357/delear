import 'package:flutter/material.dart';

import '../data/access.dart';
import '../data/app.dart';
import '../data/cloud.dart';
import 'pro_page.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.app});
  final App app;

  @override
  Widget build(BuildContext context) {
    final cloud = app.cloud, access = app.access;
    return Scaffold(
      appBar: AppBar(title: Text(Access.charging ? 'Account and plan' : 'Account')),
      body: ListenableBuilder(
        listenable: Listenable.merge([access, cloud]),
        builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          if (!Access.charging)
            const Card(child: ListTile(title: Text('Everything is free'), subtitle: Text('Unlimited properties, 3D, editing, PDF and video.')))
          else
            Card(
            child: ListTile(
              title: Text(access.pro ? 'Delear Pro' : 'Free plan'),
              subtitle: Text(access.pro ? 'Unlimited properties. Manage it in Google Play.' : '${access.left} of ${Access.freeHomes} free properties left'),
              trailing: access.pro ? null : const Icon(Icons.chevron_right),
              onTap: access.pro ? null : () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ProPage(app: app))),
            ),
          ),
          const SizedBox(height: 16),
          if (cloud == null)
            const Card(child: ListTile(title: Text('Backup is off'), subtitle: Text('Your designs are kept on this phone only.')))
          else if (cloud.signedIn)
            _SignedIn(cloud)
          else
            _SignIn(cloud),
        ]),
      ),
    );
  }
}

class _SignedIn extends StatelessWidget {
  const _SignedIn(this.cloud);
  final Cloud cloud;

  Future<void> _delete(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete your account?'),
        content: Text('This deletes your account and backup for good. Designs on this phone stay.'
            '${Access.charging ? ' A paid plan is not cancelled by this: cancel it in Google Play.' : ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep account')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete account')),
        ],
      ),
    );
    if (!(yes ?? false)) return;
    try {
      await cloud.deleteAccount();
      messenger.showSnackBar(const SnackBar(content: Text('Your account was deleted.')));
    } catch (e) {
      debugPrint('Account deletion failed: $e');
      messenger.showSnackBar(const SnackBar(content: Text('Could not delete the account. Check your connection and try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = cloud.lastBackup;
    final when = last == null ? null : '${MaterialLocalizations.of(context).formatMediumDate(last)}, ${TimeOfDay.fromDateTime(last).format(context)}';
    return Card(
      child: Column(children: [
        ListTile(
          title: Text(cloud.email ?? 'Signed in'),
          subtitle: Text(cloud.syncing
              ? 'Backing up…'
              : cloud.failed
                  ? 'The last backup did not work. It will be tried again.'
                  : when == null ? 'Not backed up yet' : 'Backed up $when'),
          trailing: IconButton(tooltip: 'Back up now', icon: const Icon(Icons.sync), onPressed: cloud.syncing ? null : cloud.sync),
        ),
        ListTile(title: const Text('Sign out'), onTap: cloud.signOut),
        ListTile(title: const Text('Delete account'), onTap: () => _delete(context)),
      ]),
    );
  }
}

class _SignIn extends StatefulWidget {
  const _SignIn(this.cloud);
  final Cloud cloud;

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _email = TextEditingController(), _code = TextEditingController();
  bool _sent = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final email = _email.text.trim(), code = _code.text.trim();
    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(email)) return setState(() => _error = 'Enter your email address.');
    if (_sent && code.isEmpty) return setState(() => _error = 'Enter the code from the email.');
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      _sent ? await widget.cloud.confirm(email, code) : await widget.cloud.sendCode(email);
    } catch (e) {
      debugPrint('Sign-in failed: $e');
      error = _sent ? 'That code did not work. Check it, or ask for a new one.' : 'Could not send the code. Check your connection and try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) _sent = true;
    });
  }

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Back up your designs', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(_sent ? 'We sent a code to ${_email.text.trim()}.' : 'Sign in with your email to keep the designs on this phone safe and open them on another one.'),
            const SizedBox(height: 14),
            _sent
                ? TextField(controller: _code, enabled: !_busy, keyboardType: TextInputType.number, autofillHints: const [AutofillHints.oneTimeCode], decoration: const InputDecoration(labelText: 'Code'))
                : TextField(controller: _email, enabled: !_busy, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'Email')),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(liveRegion: true, child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600))),
              ),
            const SizedBox(height: 14),
            FilledButton(onPressed: _busy ? null : _next, child: Text(_sent ? 'Sign in' : 'Send code')),
            if (_sent)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _sent = false;
                          _error = null;
                          _code.clear();
                        }),
                child: const Text('Use another email or get a new code'),
              ),
          ]),
        ),
      );
}
