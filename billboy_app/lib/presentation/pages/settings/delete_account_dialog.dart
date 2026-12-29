import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

class DeleteAccountDialog extends StatefulWidget {
  /// True for email/password accounts. Google accounts confirm with Google.
  final bool askForPassword;
  final ValueChanged<String?> onConfirm;

  const DeleteAccountDialog({
    super.key,
    required this.askForPassword,
    required this.onConfirm,
  });

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _confirm() {
    final password = widget.askForPassword ? _passwordController.text : null;
    Navigator.pop(context);
    widget.onConfirm(password);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete Account'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This will permanently delete your account and ALL your bills. '
            'This action cannot be undone.',
          ),
          const SizedBox(height: 16),
          if (widget.askForPassword)
            TextField(
              controller: _passwordController,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Enter your password to confirm',
              ),
            )
          else
            const Text('Google will ask you to confirm your account.'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: widget.askForPassword && _passwordController.text.isEmpty
              ? null
              : _confirm,
          child: const Text('Delete My Account'),
        ),
      ],
    );
  }
}
