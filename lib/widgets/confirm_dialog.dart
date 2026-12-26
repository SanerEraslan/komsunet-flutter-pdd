// P-1.7 – Onay diyalogu (showConfirmDialog) ve SnackBar (showMessage) yardımcıları
import 'package:flutter/material.dart';

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = 'Onayla',
  String cancelText = 'İptal',
  bool isDestructive = false,
}) async {
  final colorScheme = Theme.of(context).colorScheme;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          key: const Key('confirm_dialog_cancel'),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelText),
        ),
        FilledButton(
          key: const Key('confirm_dialog_confirm'),
          style: isDestructive
              ? FilledButton.styleFrom(
                  backgroundColor: colorScheme.error,
                  foregroundColor: colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmText),
        ),
      ],
    ),
  );

  return result ?? false;
}

void showMessage(BuildContext context, String message, {bool isError = false}) {
  final colorScheme = Theme.of(context).colorScheme;
  final messenger = ScaffoldMessenger.of(context);

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: TextStyle(
          color: isError ? colorScheme.onError : colorScheme.onInverseSurface,
        ),
      ),
      backgroundColor: isError ? colorScheme.error : colorScheme.inverseSurface,
      duration: const Duration(seconds: 3),
    ),
  );
}
