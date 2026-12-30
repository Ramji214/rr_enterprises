
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rr_enterprises/app/theme.dart';

class RegistrationSuccessScreen extends StatelessWidget {
  const RegistrationSuccessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final extra = GoRouterState.of(context).extra;
    final credentials = extra is Map<String, String> ? extra : null;

    return Scaffold(
      backgroundColor: AppTheme.cream,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/images/rr_logo.png',
                  width: 110,
                  height: 110,
                  errorBuilder: (context, error, stackTrace) => const Icon(
  Icons.business,
  size: 90,
  color: AppTheme.primaryBlue,
),
                ),
                const SizedBox(height: 35),
                Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryBlue.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    color: AppTheme.primaryBlue,
                    size: 82,
                  ),
                ),
                const SizedBox(height: 28),
                const Text(
                  'You’re All Set!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.darkBlue,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Welcome to Samanapern Shakti',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.primaryBlue,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Your registration details have been completed. '
                  'Continue to Login to proceed.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 14,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 30),
                Container(
                  width: 65,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.gold,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: () {
                      context.go('/login', extra: credentials);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryBlue,
                      foregroundColor: AppTheme.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'CONTINUE TO LOGIN',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                        SizedBox(width: 10),
                        Icon(Icons.arrow_forward),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'RR ENTERPRISES',
                  style: TextStyle(
                    color: AppTheme.mutedGray,
                    fontSize: 12,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w600,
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
