import 'package:flutter/material.dart';
import 'package:voxi/app/services.dart';
import 'package:voxi/app/voxi_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final AppServices services = await AppServices.open();
  runApp(VoxiApp(services: services));
}
