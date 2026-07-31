import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/api_client.dart';
import 'core/theme.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/dashboard_screen.dart';
import 'services/auth_service.dart';
import 'services/form_service.dart';
import 'services/macro_service.dart';
import 'services/overview_service.dart';
import 'services/workout_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FitTrackApp());
}

class FitTrackApp extends StatelessWidget {
  const FitTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    final api = ApiClient();
    return MultiProvider(
      providers: [
        Provider.value(value: api),
        ChangeNotifierProvider(create: (_) => AuthService(api)),
        Provider(create: (_) => MacroService(api)),
        Provider(create: (_) => WorkoutService(api)),
        Provider(create: (_) => FormService(api)),
        Provider(create: (_) => OverviewService(api)),
      ],
      child: MaterialApp(
        title: 'FitTrack AI',
        theme: buildTheme(),
        home: const RootGate(),
      ),
    );
  }
}

class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    if (auth.loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return auth.loggedIn ? const DashboardScreen() : const AuthScreen();
  }
}
