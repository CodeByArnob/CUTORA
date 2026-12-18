import 'package:cutora/data/services/model_manager.dart';
import 'package:cutora/data/services/native_bridge.dart';
import 'package:cutora/windows/assets/windows_assets.dart';
import 'package:cutora/windows/theme/windows_theme.dart';
import 'package:cutora/windows/widgets/windows_download_experience.dart';
import 'package:cutora/windows/widgets/windows_processing_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('WindowsTheme is exclusively dark Liquid Glass', () {
    final theme = WindowsTheme.dark();
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, WindowsTheme.bgDeep);
    expect(WindowsAssets.appIconPng, 'assets/windows/cutora_win_icon.png');
  });

  testWidgets('WindowsDownloadExperience shows real progress stats',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final mgr = ModelManager(NativeBridge(), prefs);
    mgr.state = ModelInstallState.downloading;
    mgr.totalBytes = 400 * 1024 * 1024;
    mgr.downloadedBytes = 100 * 1024 * 1024;
    mgr.bytesPerSecond = 20 * 1024 * 1024;

    await tester.pumpWidget(
      MaterialApp(
        theme: WindowsTheme.dark(),
        home: Scaffold(
          body: WindowsDownloadExperience(modelManager: mgr),
        ),
      ),
    );

    expect(find.text('Downloading BEN3 Model'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('20.00 MB/s'), findsOneWidget);
    expect(find.text('300.0 MB left'), findsOneWidget);
  });

  testWidgets('WindowsProcessingOverlay displays active stage and cancel',
      (tester) async {
    var cancelled = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: WindowsTheme.dark(),
        home: Scaffold(
          body: WindowsProcessingOverlay(
            imagePath: 'non_existent.png',
            currentStage: 'running_ben3',
            elapsedSeconds: 4,
            onCancel: () => cancelled = true,
          ),
        ),
      ),
    );

    expect(find.text('Removing Background — BEN3 Inference'), findsOneWidget);
    expect(find.text('4s'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    expect(cancelled, isTrue);
  });
}
