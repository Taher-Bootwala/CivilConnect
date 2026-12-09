// CivilConnect Welcome & Onboarding Carousel Screen
// Design Language: Bold Editorial Minimalism with Industrial Pop

import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/theme.dart';
import '../../widgets/civilconnect/civilconnect_auth_header.dart';
import '../../widgets/civilconnect/civilconnect_buttons.dart';
import '../../widgets/civilconnect/civilconnect_onboarding_banner.dart';
import '../../widgets/civilconnect/civilconnect_patterns.dart';
import '../../widgets/civilconnect/civilconnect_progress_indicator.dart';
import 'phone_auth_screen.dart';

class WelcomeScreen extends StatefulWidget {
  final void Function(String role, String name, String phone) onAuthenticated;

  const WelcomeScreen({super.key, required this.onAuthenticated});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const List<OnboardingBannerData> _banners = [
    OnboardingBannerData(
      indexLabel: '01',
      categoryTag: 'TRUSTED HOME CARE',
      headline: 'Good help.\nBetter homes.',
      description:
          'Find the right professionals for your everyday home service needs.',
      backgroundColor: CivilConnectColors.signatureYellow,
      svgAssetPath: 'assets/illustrations/banner_welcome_home.svg',
    ),
    OnboardingBannerData(
      indexLabel: '02',
      categoryTag: 'ALL CORE TRADES',
      headline: 'One app.\nMany services.',
      description:
          'Discover plumbing, electrical work, repairs and more.',
      backgroundColor: CivilConnectColors.softSkyBlue,
      svgAssetPath: 'assets/illustrations/banner_services_grid.svg',
    ),
    OnboardingBannerData(
      indexLabel: '03',
      categoryTag: 'FLEXIBLE BOOKING',
      headline: 'Your home.\nYour schedule.',
      description:
          'Choose a service, select a convenient time and book a professional.',
      backgroundColor: CivilConnectColors.softLime,
      svgAssetPath: 'assets/illustrations/banner_schedule_booking.svg',
    ),
    OnboardingBannerData(
      indexLabel: '04',
      categoryTag: 'CLEAR MILESTONES',
      headline: 'From booking\nto completion.',
      description:
          'Follow your service progress, all in one place.',
      backgroundColor: CivilConnectColors.peachCoral,
      svgAssetPath: 'assets/illustrations/banner_booking_progress.svg',
    ),
    OnboardingBannerData(
      indexLabel: '05',
      categoryTag: 'FOR PROFESSIONALS',
      headline: 'Your skills.\nYour opportunity.',
      description:
          'Join as a professional, connect with customers and grow your work opportunities.',
      backgroundColor: CivilConnectColors.lavender,
      svgAssetPath: 'assets/illustrations/banner_pro_opportunity.svg',
    ),
  ];

  late final PageController _pageController;
  late final AnimationController _autoAdvanceController;
  final GlobalKey _carouselPageViewKey = GlobalKey();
  final ValueNotifier<int> _currentPageNotifier = ValueNotifier<int>(0);
  final ValueNotifier<double> _pagePositionNotifier = ValueNotifier<double>(0.0);

  bool _isUserInteracting = false;
  bool _isAppInForeground = true;
  bool _isNavigating = false;
  bool _isAutoAdvancing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageController = PageController(viewportFraction: 1.0);
    _pageController.addListener(_syncScrollPosition);
    _autoAdvanceController = AnimationController(
      vsync: this,
      duration: CivilConnectDurations.bannerAutoAdvance,
    );
    _autoAdvanceController.addStatusListener(_handleProgressStatus);
    _autoAdvanceController.forward(from: 0.0);
  }

  void _syncScrollPosition() {
    if (_pageController.positions.length != 1) return;
    final pos = _pageController.positions.first;
    if (!pos.haveDimensions) return;
    final page = _pageController.page;
    if (page != null && _pagePositionNotifier.value != page) {
      _pagePositionNotifier.value = page;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isAppInForeground = true;
      if (!_isUserInteracting && !_isNavigating && mounted) {
        _autoAdvanceController.forward();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _isAppInForeground = false;
      _autoAdvanceController.stop(canceled: false);
    }
  }

  void _handleProgressStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed ||
        !mounted ||
        _isUserInteracting ||
        !_isAppInForeground) {
      return;
    }

    final nextPage = (_currentPageNotifier.value + 1) % _banners.length;
    if (_pageController.positions.length == 1) {
      final duration = CivilConnectMotion.effectiveDuration(
        context,
        CivilConnectDurations.bannerTransition,
      );
      if (duration == Duration.zero) {
        _pageController.jumpToPage(nextPage);
      } else {
        _isAutoAdvancing = true;
        _pageController
            .animateToPage(
              nextPage,
              duration: duration,
              curve: CivilConnectDurations.bannerCurve,
            )
            .whenComplete(() {
          _isAutoAdvancing = false;
          if (mounted && !_isUserInteracting && _isAppInForeground) {
            _autoAdvanceController.forward(from: 0.0);
          }
        });
      }
    } else {
      _autoAdvanceController.forward(from: 0.0);
    }
  }

  void _onPageChanged(int index) {
    _currentPageNotifier.value = index;
    if (_pageController.positions.length != 1) {
      _pagePositionNotifier.value = index.toDouble();
    }
    if (!_isAutoAdvancing) {
      _autoAdvanceController.forward(from: 0.0);
      if (_isUserInteracting || !_isAppInForeground) {
        _autoAdvanceController.stop(canceled: false);
      }
    }
  }

  void _jumpToPage(int index) {
    if (_pageController.positions.length != 1) return;
    final duration = CivilConnectMotion.effectiveDuration(
      context,
      CivilConnectDurations.bannerTransition,
    );
    if (duration == Duration.zero) {
      _pageController.jumpToPage(index);
    } else {
      _pageController.animateToPage(
        index,
        duration: duration,
        curve: CivilConnectDurations.bannerCurve,
      );
    }
    _autoAdvanceController.forward(from: 0.0);
  }

  void _pauseForInteraction() {
    if (!_isUserInteracting) {
      _isUserInteracting = true;
      _autoAdvanceController.stop(canceled: false);
    }
  }

  void _resumeAfterInteraction() {
    if (_isUserInteracting) {
      _isUserInteracting = false;
      if (_isAppInForeground && !_isNavigating && mounted) {
        _autoAdvanceController.forward();
      }
    }
  }

  Future<void> _navigateToAuth({required bool isSignUp}) async {
    if (_isNavigating) return;
    _isNavigating = true;
    _autoAdvanceController.stop(canceled: false);

    await Navigator.of(context).push(
      AppTheme.smoothRoute(
        PhoneAuthScreen(
          initialIsSignUp: isSignUp,
          showBackButton: true,
          onAuthenticated: (role, name, phone) {
            // Pop Auth screen(s) if still mounted, then propagate auth callback
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).popUntil((route) => route.isFirst);
            }
            widget.onAuthenticated(role, name, phone);
          },
        ),
      ),
    );

    _isNavigating = false;
    if (mounted && _isAppInForeground && !_isUserInteracting) {
      _autoAdvanceController.forward();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoAdvanceController.removeStatusListener(_handleProgressStatus);
    _autoAdvanceController.dispose();
    _pageController.removeListener(_syncScrollPosition);
    _pageController.dispose();
    _currentPageNotifier.dispose();
    _pagePositionNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: CivilConnectColors.warmWhite,
        body: Stack(
          children: [
            // Full-screen blurred active banner backdrop synchronized with carousel
            Positioned.fill(
              child: _FullScreenBlurredBannerBackground(
                banners: _banners,
                pageListenable: _pagePositionNotifier,
              ),
            ),

            // Soft translucent veil preserving high-contrast readability
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: CivilConnectColors.pureWhite.withValues(alpha: 0.34),
                  ),
                ),
              ),
            ),

            // Foreground SafeArea Layout
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bool isCompactHeight = constraints.maxHeight < 610;

                  final carouselSection = _buildCarouselSection(
                    fixedHeight: isCompactHeight ? 330.0 : null,
                  );

                  final content = Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header with CivilConnect brand mark + wordmark
                        _buildHeader(),
                        const SizedBox(height: 16),

                        // Onboarding Carousel
                        if (isCompactHeight)
                          carouselSection
                        else
                          Expanded(child: carouselSection),

                        const SizedBox(height: 12),

                        // Dot indicators below banners
                        ValueListenableBuilder<int>(
                          valueListenable: _currentPageNotifier,
                          builder: (context, currentIndex, _) {
                            return CivilConnectCarouselDots(
                              count: _banners.length,
                              currentIndex: currentIndex,
                              onDotTap: _jumpToPage,
                            );
                          },
                        ),

                        const SizedBox(height: 14),

                        // Stationary Authentication Actions
                        CivilConnectPrimaryButton(
                          label: 'Create an account',
                          showArrow: true,
                          height: 58,
                          onPressed: () => _navigateToAuth(isSignUp: true),
                        ),
                        const SizedBox(height: 12),
                        CivilConnectSecondaryButton(
                          label: 'Sign in',
                          height: 58,
                          onPressed: () => _navigateToAuth(isSignUp: false),
                        ),
                        const SizedBox(height: 14),
                        Center(
                          child: Text(
                            'Your home. Our connection.',
                            style: CivilConnectTypography.supporting(
                              color: CivilConnectColors.carbonBlack
                                  .withValues(alpha: 0.72),
                              weight: FontWeight.w600,
                              size: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

                  if (isCompactHeight) {
                    return SingleChildScrollView(child: content);
                  }
                  return content;
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return const Row(
      children: [
        Flexible(child: CivilConnectBrandRow()),
      ],
    );
  }

  Widget _buildCarouselSection({double? fixedHeight}) {
    final pageView = Listener(
      onPointerDown: (_) => _pauseForInteraction(),
      onPointerUp: (_) => _resumeAfterInteraction(),
      onPointerCancel: (_) => _resumeAfterInteraction(),
      child: PageView.builder(
        key: _carouselPageViewKey,
        controller: _pageController,
        itemCount: _banners.length,
        allowImplicitScrolling: true,
        onPageChanged: _onPageChanged,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        itemBuilder: (context, index) {
          return RepaintBoundary(
            child: ValueListenableBuilder<double>(
              valueListenable: _pagePositionNotifier,
              builder: (context, page, _) {
                final offset = page - index;
                return CivilConnectOnboardingBanner(
                  data: _banners[index],
                  pageOffset: offset,
                );
              },
            ),
          );
        },
      ),
    );

    if (fixedHeight != null) {
      return SizedBox(height: fixedHeight, child: pageView);
    }
    return pageView;
  }
}

/// Full-screen blurred banner background with GPU-cached layers for 120 Hz transitions
class _FullScreenBlurredBannerBackground extends StatelessWidget {
  final List<OnboardingBannerData> banners;
  final ValueListenable<double> pageListenable;

  const _FullScreenBlurredBannerBackground({
    required this.banners,
    required this.pageListenable,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: pageListenable,
      builder: (context, page, _) {
        final double clampedPage = page.clamp(0.0, (banners.length - 1).toDouble());
        final int leftIndex = clampedPage.floor();
        final int rightIndex = clampedPage.ceil();
        final double t = clampedPage - leftIndex;

        final Color baseColor = Color.lerp(
          banners[leftIndex].backgroundColor,
          banners[rightIndex].backgroundColor,
          t,
        )!;

        return ColoredBox(
          color: baseColor,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Left/Primary blurred banner artwork
              Opacity(
                opacity: (1.0 - t).clamp(0.0, 1.0),
                child: _CachedBlurredBannerLayer(
                  banner: banners[leftIndex],
                ),
              ),
              // Incoming blurred banner artwork during swipe/transition
              if (rightIndex != leftIndex)
                Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: _CachedBlurredBannerLayer(
                    banner: banners[rightIndex],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Cached RepaintBoundary layer so the blur filter is rasterized once per banner
class _CachedBlurredBannerLayer extends StatelessWidget {
  final OnboardingBannerData banner;

  const _CachedBlurredBannerLayer({required this.banner});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: ValueKey('blur_bg_${banner.svgAssetPath}'),
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: banner.backgroundColor),
            const CustomPaint(
              painter: ArchitecturalGridPainter(
                lineColor: Color(0x26141414),
                step: 48,
                showCrosshairs: false,
              ),
            ),
            // Scaled full-screen illustration silhouette of the same banner
            Transform.scale(
              scale: 1.55,
              child: Opacity(
                opacity: 0.72,
                child: SvgPicture.asset(
                  banner.svgAssetPath,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
