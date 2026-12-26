import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:highway_help/core/theme/app_theme.dart';
import 'package:highway_help/screens/role_selection_screen.dart';
import 'package:highway_help/core/connectivity/connectivity_banner.dart';
import 'package:highway_help/firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    runApp(const HighwayHelpApp());
  } on FirebaseException catch (error) {
    runApp(FirebaseStartupErrorApp(message: error.message ?? error.code));
  } on UnsupportedError catch (error) {
    runApp(
      FirebaseStartupErrorApp(
        message: error.message ?? 'This platform is not configured.',
      ),
    );
  }
}

class HighwayHelpApp extends StatelessWidget {
  const HighwayHelpApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Highway Help',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) =>
          ConnectivityBanner(child: child ?? const SizedBox.shrink()),
      home: const RoleSelectionScreen(),
    );
  }
}

class FirebaseStartupErrorApp extends StatelessWidget {
  const FirebaseStartupErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Highway Help',
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not start Firebase: $message'),
          ),
        ),
      ),
    );
  }
}
