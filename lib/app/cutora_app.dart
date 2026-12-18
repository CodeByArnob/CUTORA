import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/cutora_theme.dart';
import '../features/home/home_screen.dart';
import '../windows/screens/windows_studio_shell.dart';
import '../windows/theme/windows_theme.dart';
import 'app_controller.dart';

class CutoraApp extends StatefulWidget {
  final AppController controller;

  const CutoraApp({super.key, required this.controller});

  @override
  State<CutoraApp> createState() => _CutoraAppState();
}

class _CutoraAppState extends State<CutoraApp> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb && Platform.isWindows) {
      return MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: WindowsTheme.dark(),
        themeMode: ThemeMode.dark,
        home: WindowsStudioShell(controller: widget.controller),
      );
    }

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: CutoraTheme.dark(),
      darkTheme: CutoraTheme.dark(),
      themeMode: ThemeMode.dark,
      home: HomeScreen(controller: widget.controller),
    );
  }
}
