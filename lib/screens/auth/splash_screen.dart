
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';
import 'package:rr_enterprises/models/app_user.dart';
import 'package:rr_enterprises/services/auth_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _start();
  }

  // Checks a stored session (auth.get_logged_user) while the splash shows,
  // then opens the user's dashboard, or login when there is no valid session.
  Future<void> _start() async {
    final results = await Future.wait<Object?>([
      AuthService.instance.restoreSession(),
      Future<void>.delayed(const Duration(seconds: 5)),
    ]);

    if (!mounted) return;

    final user = results.first as AppUser?;
    final role = user?.appRole;
    context.go(role == null ? '/login' : AuthService.routeForRole(role));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF65C9FF),
              Color(0xFF229BF4),
              Color(0xFF0877D1),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: Column(
              children: [
                const Spacer(flex: 2),

                Container(
                  width: 150,
                  height: 150,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.darkBlue,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: AppTheme.lightBlue,
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.35),
                        blurRadius: 35,
                        spreadRadius: 8,
                      ),
                    ],
                  ),
                  child: Image.asset(
                    'assets/images/rr_logo.png',
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(
                        Icons.business,
                        size: 65,
                        color: AppTheme.gold,
                      );
                    },
                  ),
                ),

                const SizedBox(height: 32),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.darkBlue,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        color: AppTheme.gold,
                        size: 10,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'RR ENTERPRISES',
                        style: TextStyle(
                          color: AppTheme.gold,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.8,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                const Text(
                  'SAMANAPERN\nSHAKTI',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFFFFD54F),
                    fontSize: 35,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),

                const SizedBox(height: 26),

                const Text(
                  'Empowering Women Entrepreneurs',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                const Spacer(flex: 3),

                const CircularProgressIndicator(
                  color: AppTheme.gold,
                  strokeWidth: 3,
                ),

                const SizedBox(height: 14),

                const Text(
                  'Preparing your experience...',
                  style: TextStyle(
                    color: AppTheme.white,
                    fontSize: 12,
                  ),
                ),

                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
