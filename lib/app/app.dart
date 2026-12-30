import 'package:flutter/material.dart';
import 'package:rr_enterprises/app/routes.dart';
import 'package:rr_enterprises/app/theme.dart';

class RRApp extends StatelessWidget {
  const RRApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'RR Enterprises',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: appRouter,
    );
  }
}