// CivilConnect Editorial Onboarding Banner Poster

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/civilconnect_tokens.dart';
import 'civilconnect_patterns.dart';

class OnboardingBannerData {
  final String indexLabel;
  final String categoryTag;
  final String headline;
  final String description;
  final Color backgroundColor;
  final String svgAssetPath;

  const OnboardingBannerData({
    required this.indexLabel,
    required this.categoryTag,
    required this.headline,
    required this.description,
    required this.backgroundColor,
    required this.svgAssetPath,
  });
}

class CivilConnectOnboardingBanner extends StatelessWidget {
  final OnboardingBannerData data;
  final double pageOffset; // currentPage - index for subtle parallax & entrance

  const CivilConnectOnboardingBanner({
    super.key,
    required this.data,
    required this.pageOffset,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = CivilConnectMotion.reduceMotion(context);
    final clampedDelta = pageOffset.clamp(-1.0, 1.0);
    final visibilityFactor = (1.0 - clampedDelta.abs()).clamp(0.0, 1.0);
    final smoothVisibility = Curves.easeOutCubic.transform(visibilityFactor);
    final double illustrationScale =
        reduceMotion ? 1.0 : (0.93 + 0.07 * smoothVisibility);
    final double illustrationParallaxX =
        reduceMotion ? 0.0 : (clampedDelta * 18.0);
    final double textVerticalShift =
        reduceMotion ? 0.0 : ((1.0 - smoothVisibility) * 10.0);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: data.backgroundColor,
        borderRadius:
            BorderRadius.circular(CivilConnectRadius.onboardingBanner),
        border: Border.all(
          color: CivilConnectColors.carbonBlack,
          width: 2.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Subtle architectural grid background
          const Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: ArchitecturalGridPainter(
                  lineColor: Color(0x12141414),
                  step: 32,
                  showCrosshairs: true,
                ),
              ),
            ),
          ),

          // Content Column (responsive to banner height & text scale)
          LayoutBuilder(
            builder: (context, bannerConstraints) {
              final bool isTight = bannerConstraints.maxHeight < 340;
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  isTight ? 16 : 20,
                  isTight ? 14 : 18,
                  isTight ? 16 : 20,
                  isTight ? 14 : 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top category pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: CivilConnectColors.pureWhite,
                        borderRadius:
                            BorderRadius.circular(CivilConnectRadius.chip),
                        border: Border.all(
                          color: CivilConnectColors.carbonBlack,
                          width: 1.4,
                        ),
                      ),
                      child: Text(
                        data.categoryTag,
                        style: CivilConnectTypography.supporting(
                          color: CivilConnectColors.carbonBlack,
                          weight: FontWeight.w700,
                          size: 11.5,
                        ),
                      ),
                    ),

                    // Illustration stage (flexible to adapt cleanly to any screen height)
                    Expanded(
                      child: Center(
                        child: Transform.translate(
                          offset: Offset(illustrationParallaxX, 0),
                          child: Transform.scale(
                            scale: illustrationScale,
                            child: Opacity(
                              opacity: reduceMotion
                                  ? 1.0
                                  : (0.4 + 0.6 * smoothVisibility),
                              child: Padding(
                                padding:
                                    EdgeInsets.symmetric(vertical: isTight ? 4 : 8),
                                child: RepaintBoundary(
                                  child: SvgPicture.asset(
                                    data.svgAssetPath,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Left-aligned Editorial Headline + Description
                    Transform.translate(
                      offset: Offset(0, textVerticalShift),
                      child: Opacity(
                        opacity: reduceMotion
                            ? 1.0
                            : (0.35 + 0.65 * smoothVisibility),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              data.headline,
                              style: CivilConnectTypography.heroHeading(
                                color: CivilConnectColors.carbonBlack,
                              ).copyWith(fontSize: isTight ? 28 : 36),
                            ),
                            SizedBox(height: isTight ? 6 : 8),
                            Text(
                              data.description,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: CivilConnectTypography.body(
                                color: CivilConnectColors.carbonBlack
                                    .withValues(alpha: 0.82),
                                weight: FontWeight.w500,
                                size: isTight ? 13.5 : 14.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
