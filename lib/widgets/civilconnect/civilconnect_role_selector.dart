// CivilConnect Compact Segmented Account Type Selector (Customer vs Professional)

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/civilconnect_tokens.dart';

class CivilConnectRoleSelector extends StatelessWidget {
  final String selectedRole; // 'customer' or 'professional'
  final ValueChanged<String> onRoleSelected;
  final String sectionTitle;

  const CivilConnectRoleSelector({
    super.key,
    required this.selectedRole,
    required this.onRoleSelected,
    this.sectionTitle = 'Account type',
  });

  @override
  Widget build(BuildContext context) {
    final duration = CivilConnectMotion.effectiveDuration(
      context,
      CivilConnectDurations.roleSelection,
    );
    final isCustomer = selectedRole == 'customer';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sectionTitle.isNotEmpty) ...[
          Text(
            sectionTitle,
            style: CivilConnectTypography.authLabel(),
          ),
          const SizedBox(height: 8),
        ],
        Container(
          height: 46,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: CivilConnectColors.authNeutralSurface,
            borderRadius: BorderRadius.circular(CivilConnectRadius.authSegmented),
          ),
          child: Stack(
            children: [
              AnimatedAlign(
                duration: duration,
                curve: Curves.easeOutCubic,
                alignment:
                    isCustomer ? Alignment.centerLeft : Alignment.centerRight,
                child: FractionallySizedBox(
                  widthFactor: 0.5,
                  heightFactor: 1.0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: CivilConnectColors.authBackground,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: CivilConnectColors.authBorder,
                        width: 1,
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _SegmentedRoleOption(
                      label: 'Customer',
                      icon: Icons.person_outline_rounded,
                      isSelected: isCustomer,
                      duration: duration,
                      onTap: () {
                        if (!isCustomer) {
                          HapticFeedback.selectionClick();
                          onRoleSelected('customer');
                        }
                      },
                    ),
                  ),
                  Expanded(
                    child: _SegmentedRoleOption(
                      label: 'Professional',
                      icon: Icons.handyman_outlined,
                      isSelected: !isCustomer,
                      duration: duration,
                      onTap: () {
                        if (isCustomer) {
                          HapticFeedback.selectionClick();
                          onRoleSelected('professional');
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          isCustomer
              ? 'Book verified home services.'
              : 'Provide services and earn through CivilConnect.',
          style: CivilConnectTypography.authSupporting(),
        ),
      ],
    );
  }
}

class _SegmentedRoleOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final Duration duration;
  final VoidCallback onTap;

  const _SegmentedRoleOption({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.duration,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = isSelected
        ? CivilConnectColors.authPrimaryText
        : CivilConnectColors.authSecondaryText;

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: textColor),
                  const SizedBox(width: 6),
                  AnimatedDefaultTextStyle(
                    duration: duration,
                    style: CivilConnectTypography.authLabel(color: textColor).copyWith(
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                      fontSize: 13.5,
                    ),
                    child: Text(label, maxLines: 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
