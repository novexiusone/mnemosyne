import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'mnemosyne_backend.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MnemosyneApp(secrets: FlutterSecureStore()));
}
