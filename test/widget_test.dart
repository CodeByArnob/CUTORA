import 'package:cutora/core/theme/cutora_theme.dart';
import 'package:cutora/data/models/edit_project.dart';
import 'package:cutora/data/services/model_manager.dart';
import 'package:cutora/data/services/native_bridge.dart';
import 'package:cutora/features/background_editor/background_editor_sheet.dart';
import 'package:cutora/shared/widgets/before_after_slider.dart';
import 'package:cutora/shared/widgets/checkerboard_painter.dart';
import 'package:cutora/shared/widgets/model_download_motion_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('BeforeAfterSlider renders Original and Cutout labels',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CutoraTheme.dark(),
        home: const Scaffold(
          body: SizedBox(
            width: 300,
            height: 300,
            child: BeforeAfterSlider(
              before: ColoredBox(color: Colors.red),
              after: CheckerboardBackground(),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Original'), findsOneWidget);
    expect(find.text('Cutout'), findsOneWidget);
  });

  testWidgets('BackgroundEditorPanel switches modes cleanly',
      (WidgetTester tester) async {
    BackgroundConfig current = const BackgroundConfig();
    await tester.pumpWidget(
      MaterialApp(
        theme: CutoraTheme.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return BackgroundEditorPanel(
                config: current,
                onChanged: (next) => setState(() => current = next),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('None'), findsOneWidget);
    expect(find.text('Color'), findsOneWidget);
    expect(find.text('Gradient'), findsOneWidget);

    await tester.tap(find.text('Color'));
    await tester.pumpAndSettle();
    expect(current.type, BackgroundType.solid);
    expect(find.text('Custom'), findsOneWidget);

    await tester.tap(find.text('Gradient'));
    await tester.pumpAndSettle();
    expect(current.type, BackgroundType.gradient);
    expect(find.text('Radial'), findsOneWidget);
  });

  testWidgets('ModelDownloadMotionCard renders downloading progress & speed',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final mgr = ModelManager(NativeBridge(), prefs);
    mgr.state = ModelInstallState.downloading;
    mgr.downloadedBytes = 200 * 1024 * 1024;
    mgr.totalBytes = 400 * 1024 * 1024;
    mgr.bytesPerSecond = 5 * 1024 * 1024;

    await tester.pumpWidget(
      MaterialApp(
        theme: CutoraTheme.dark(),
        home: Scaffold(
          body: ModelDownloadMotionCard(modelManager: mgr),
        ),
      ),
    );

    expect(find.text('Downloading BEN3 Engine'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });
}
