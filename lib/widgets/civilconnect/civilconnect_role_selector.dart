// CivilConnect Animated Role Selector (Customer vs Professional)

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
    this.sectionTitle = 'Choose Your Account Type',
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          sectionTitle,
          style: CivilConnectTypography.formLabel(
            color: CivilConnectColors.carbonBlack,
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _RoleCard(
                  title: 'Customer',
                  subtitle: 'Book home services.',
                  icon: Icons.home_rounded,
                  isSelected: selectedRole == 'customer',
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onRoleSelected('customer');
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _RoleCard(
                  title: 'Professional',
                  subtitle: 'Provide services and earn.',
                  icon: Icons.construction_rounded,
                  isSelected: selectedRole == 'professional',
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onRoleSelected('professional');
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RoleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _RoleCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final duration = CivilConnectMotion.effectiveDuration(
      context,
      CivilConnectDurations.roleSelection,
    );

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$title, $subtitle',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedScale(
          scale: isSelected ? 1.0 : 0.985,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isSelected
                  ? CivilConnectColors.signatureYellow
                  : CivilConnectColors.warmWhite,
              borderRadius:
                  BorderRadius.circular(CivilConnectRadius.roleCard),
              border: Border.all(
                color: isSelected
                    ? CivilConnectColors.carbonBlack
                    : CivilConnectColors.borderColor,
                width: isSelected ? 2.0 : 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    AnimatedContainer(
                      duration: duration,
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? CivilConnectColors.carbonBlack
                            : CivilConnectColors.pureWhite,
                        borderRadius: BorderRadius.circular(
                          CivilConnectRadius.smallIcon,
                        ),
                        border: Border.all(
                          color: isSelected
                              ? CivilConnectColors.carbonBlack
                              : CivilConnectColors.borderColor,
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        icon,
                        size: 20,
                        color: isSelected
                            ? CivilConnectColors.signatureYellow
                            : CivilConnectColors.carbonBlack,
                      ),
                    ),
                    AnimatedScale(
                      scale: isSelected ? 1.0 : 0.0,
                      duration: duration,
                      curve: Curves.easeOutBack,
                      child: AnimatedOpacity(
                        opacity: isSelected ? 1.0 : 0.0,
                        duration: duration,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            color: CivilConnectColors.carbonBlack,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: CivilConnectColors.signatureYellow,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: CivilConnectTypography.cardTitle(
                    color: CivilConnectColors.carbonBlack,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: CivilConnectTypography.supporting(
                    color: isSelected
                        ? CivilConnectColors.carbonBlack.withValues(alpha: 0.78)
                        : CivilConnectColors.secondaryText,
                    size: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
