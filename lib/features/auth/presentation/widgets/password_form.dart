import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/auth_provider.dart';
import '../../../../core/utils/account_validation.dart';

class PasswordForm extends ConsumerStatefulWidget {
  const PasswordForm({super.key});
  @override
  ConsumerState<PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends ConsumerState<PasswordForm> {
  final fields = List.generate(3, (_) => TextEditingController());
  final hidden = [true, true, true];
  static const labels = [
    'Current password',
    'New password',
    'Confirm new password',
  ];
  bool busy = false, success = false;
  String? feedback;
  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final error = passwordError(fields[0].text, fields[1].text, fields[2].text);
    setState(() {
      success = false;
      feedback = error;
      busy = error == null;
    });
    if (error != null) return;
    try {
      await ref.read(authRepositoryProvider).changePassword(
        fields[0].text,
        fields[1].text,
      );
      if (!mounted) return;
      for (final field in fields) {
        field.clear();
      }
      setState(() {
        feedback = 'Password updated.';
        success = true;
        hidden.fillRange(0, 3, true);
      });
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => feedback = accountError(e.code));
    } catch (_) {
      if (mounted) setState(() => feedback = accountError('unknown'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (int i = 0; i < 3; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: fields[i],
            enabled: !busy,
            obscureText: hidden[i],
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: i == 2
                ? TextInputAction.done
                : TextInputAction.next,
            onSubmitted: i == 2 ? (_) => submit() : null,
            onChanged: (_) {
              if (feedback != null) setState(() => feedback = null);
            },
            decoration: InputDecoration(
              labelText: labels[i],
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: hidden[i] ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => hidden[i] = !hidden[i]),
                icon: Icon(hidden[i] ? Icons.visibility_off : Icons.visibility),
              ),
            ),
          ),
        ),
      if (feedback != null)
        Semantics(
          liveRegion: true,
          child: Text(
            feedback!,
            style: TextStyle(
              color: success
                  ? Colors.green.shade800
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        ),
      FilledButton(
        onPressed: busy ? null : submit,
        child: Text(busy ? 'Updating…' : 'Update Password'),
      ),
    ],
  );
}
