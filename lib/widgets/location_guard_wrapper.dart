// CivilHand Location Guard
// Checks device GPS availability on startup and app resume for customers and laborers

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../services/location_service.dart';
import '../core/theme.dart';

class LocationGuardWrapper extends StatefulWidget {
  final Widget child;

  const LocationGuardWrapper({super.key, required this.child});

  @override
  State<LocationGuardWrapper> createState() => _LocationGuardWrapperState();
}

class _LocationGuardWrapperState extends State<LocationGuardWrapper>
    with WidgetsBindingObserver {
  bool _isChecking = true;
  bool _isLocationServiceEnabled = true;
  bool _hasPermission = true;
  Timer? _guardTimeout;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _verifyLocationState(notifyStart: false);
  }

  @override
  void dispose() {
    _guardTimeout?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Check again when user returns from Settings
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _verifyLocationState();
    }
  }

  Future<void> _verifyLocationState({bool notifyStart = true}) async {
    if (notifyStart && mounted) {
      setState(() => _isChecking = true);
    }

    _guardTimeout?.cancel();
    _guardTimeout = Timer(const Duration(seconds: 5), () {
      if (mounted && _isChecking) {
        setState(() => _isChecking = false);
      }
    });

    bool serviceEnabled = true;
    LocationPermission permission = LocationPermission.always;
    try {
      serviceEnabled = await LocationService.isLocationServiceEnabled();
      permission = await LocationService.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await LocationService.requestPermission();
      }
    } catch (_) {}
    _guardTimeout?.cancel();

    final hasPerm = permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;

    if (mounted) {
      setState(() {
        _isLocationServiceEnabled = serviceEnabled;
        _hasPermission = hasPerm;
        _isChecking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Show clean loading spinner while checking GPS & permissions
    if (_isChecking) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.primaryIndigo),
        ),
      );
    }

    // If location is disabled or permission denied, show blocking full-screen guard
    if (!_isLocationServiceEnabled || !_hasPermission) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: AppTheme.dangerRose.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.location_off_rounded,
                    size: 48,
                    color: AppTheme.dangerRose,
                  ),
                ),
                const SizedBox(height: 28),
                const Text(
                  'Location Service Required',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.slate900,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  !_isLocationServiceEnabled
                      ? 'CivilHand needs device GPS turned ON to match customers with nearby verified professionals and enable live tracking.'
                      : 'Please grant location permissions so CivilHand can detect your service location accurately.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: AppTheme.slate500,
                  ),
                ),
                const SizedBox(height: 36),
                ElevatedButton.icon(
                  onPressed: () async {
                    if (!_isLocationServiceEnabled) {
                      await LocationService.openLocationSettings();
                    } else {
                      await LocationService.openAppSettings();
                    }
                    await Future.delayed(const Duration(milliseconds: 500));
                    _verifyLocationState();
                  },
                  icon: const Icon(Icons.settings_rounded, size: 20),
                  label: Text(!_isLocationServiceEnabled
                      ? 'Turn On Location (GPS)'
                      : 'Grant Location Permission'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryIndigo,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _verifyLocationState,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Check Again'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.slate700,
                    side: const BorderSide(color: AppTheme.slate200),
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return widget.child;
  }
}
