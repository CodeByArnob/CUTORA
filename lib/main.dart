import 'package:flutter/material.dart';

import 'app/app_controller.dart';
import 'app/cutora_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = await AppController.create();
  runApp(CutoraApp(controller: controller));
}
