// CivilConnect Sign-Out Warning Dialog

import 'package:flutter/material.dart';
import '../../core/civilconnect_tokens.dart';

/// Prompts the user with a confirmation warning before signing out.
/// Returns `true` only when the user explicitly confirms sign out.
Future<bool> showSignOutConfirmationDialog(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: CivilConnectColors.pureWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CivilConnectRadius.card),
      ),
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: CivilConnectColors.warningSurface,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              color: CivilConnectColors.warning,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Sign Out',
              style: CivilConnectTypography.cardTitle(
                color: CivilConnectColors.carbonBlack,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        'Are you sure you want to sign out?',
        style: CivilConnectTypography.body(
          color: CivilConnectColors.secondaryText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(
            'Cancel',
            style: CivilConnectTypography.button(
              color: CivilConnectColors.carbonBlack,
              size: 14,
            ),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: CivilConnectColors.carbonBlack,
            foregroundColor: CivilConnectColors.signatureYellow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );
  return confirmed == true;
}
