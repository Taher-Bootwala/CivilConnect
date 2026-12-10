// CivilConnect Progress Indicators:
// 1. Carousel 5-bar animated timer indicator
// 2. Segmented multi-step registration progress indicator

import 'package:flutter/material.dart';
import '../../core/civilconnect_tokens.dart';

/// Rounded dot indicators placed below the onboarding banners
class CivilConnectCarouselDots extends StatelessWidget {
  final int count;
  final int currentIndex;
  final ValueChanged<int>? onDotTap;

  const CivilConnectCarouselDots({
    super.key,
    required this.count,
    required this.currentIndex,
    this.onDotTap,
  });

  @override
  Widget build(BuildContext context) {
    final duration = CivilConnectMotion.effectiveDuration(
      context,
      CivilConnectDurations.roleSelection,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (index) {
        final bool isActive = index == currentIndex;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onDotTap != null ? () => onDotTap!(index) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              width: isActive ? 22 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: isActive
                    ? CivilConnectColors.carbonBlack
                    : CivilConnectColors.carbonBlack.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(CivilConnectRadius.chip),
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Five rounded progress bars synchronized with the 5-second carousel controller
class CivilConnectProgressIndicator extends StatelessWidget {
  final int count;
  final int currentIndex;
  final Animation<double> progressAnimation;
  final ValueChanged<int>? onBarTap;

  const CivilConnectProgressIndicator({
    super.key,
    required this.count,
    required this.currentIndex,
    required this.progressAnimation,
    this.onBarTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progressAnimation,
      builder: (context, _) {
        return Row(
          children: List.generate(count, (index) {
            final bool isCompleted = index < currentIndex;
            final bool isCurrent = index == currentIndex;
            final double fillFraction = isCompleted
                ? 1.0
                : (isCurrent ? progressAnimation.value.clamp(0.0, 1.0) : 0.0);

            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: index == count - 1 ? 0 : 6),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onBarTap != null ? () => onBarTap!(index) : null,
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: CivilConnectColors.carbonBlack.withValues(alpha: 0.16),
                      borderRadius:
                          BorderRadius.circular(CivilConnectRadius.chip),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: fillFraction,
                      child: Container(
                        decoration: BoxDecoration(
                          color: CivilConnectColors.carbonBlack,
                          borderRadius:
                              BorderRadius.circular(CivilConnectRadius.chip),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Clean linear step progress indicator for multi-step registration
class CivilConnectStepProgressBar extends StatelessWidget {
  final int currentStep; // 1-based
  final int totalSteps;
  final String stepTitle;

  const CivilConnectStepProgressBar({
    super.key,
    required this.currentStep,
    required this.totalSteps,
    required this.stepTitle,
  });

  @override
  Widget build(BuildContext context) {
    final duration = CivilConnectMotion.effectiveDuration(
      context,
      CivilConnectDurations.stepTransition,
    );
    final fraction = (currentStep / totalSteps).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Step $currentStep of $totalSteps',
              style: CivilConnectTypography.authSupporting(
                color: CivilConnectColors.authSecondaryText,
                weight: FontWeight.w500,
                size: 12.5,
              ),
            ),
            Flexible(
              child: Text(
                stepTitle,
                overflow: TextOverflow.ellipsis,
                style: CivilConnectTypography.authSupporting(
                  color: CivilConnectColors.authPrimaryText,
                  weight: FontWeight.w500,
                  size: 12.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          height: 4,
          decoration: BoxDecoration(
            color: CivilConnectColors.authNeutralSurface,
            borderRadius: BorderRadius.circular(CivilConnectRadius.chip),
          ),
          clipBehavior: Clip.antiAlias,
          child: AnimatedFractionallySizedBox(
            duration: duration,
            curve: Curves.easeOutCubic,
            alignment: Alignment.centerLeft,
            widthFactor: fraction,
            child: Container(
              decoration: BoxDecoration(
                color: CivilConnectColors.signatureYellow,
                borderRadius: BorderRadius.circular(CivilConnectRadius.chip),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
