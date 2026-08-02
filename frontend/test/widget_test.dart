import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:fittrack_ai/core/api_client.dart';
import 'package:fittrack_ai/models/app_user.dart';
import 'package:fittrack_ai/screens/auth/auth_screen.dart';
import 'package:fittrack_ai/screens/dashboard_screen.dart';
import 'package:fittrack_ai/screens/macros/manual_macro_screen.dart';
import 'package:fittrack_ai/services/auth_service.dart';
import 'package:fittrack_ai/services/form_service.dart';
import 'package:fittrack_ai/services/macro_service.dart';
import 'package:fittrack_ai/services/overview_service.dart';
import 'package:fittrack_ai/services/workout_service.dart';
import 'package:fittrack_ai/main.dart';

Widget _wrap(Widget child, {bool loggedIn = false, String name = 'Tester', String email = 't@fittrack.ai'}) {
  final api = ApiClient();
  final auth = AuthService(api);
  if (loggedIn) {
    auth.user = AppUser(
      id: 'u1',
      name: name,
      email: email,
      profile: const {},
      unitPreferences: const {'weightUnit': 'kg', 'heightUnit': 'cm'},
      macroGoals: const {
        'daily': {'calories': 2000, 'protein': 150, 'carbs': 200, 'fat': 60},
        'weekly': {},
      },
    );
  }
  auth.loading = false;
  return MultiProvider(
    providers: [
      Provider.value(value: api),
      ChangeNotifierProvider.value(value: auth),
      Provider(create: (_) => MacroService(api)),
      Provider(create: (_) => WorkoutService(api)),
      Provider(create: (_) => FormService(api)),
      Provider(create: (_) => OverviewService(api)),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  testWidgets('auth screen shows sign-in form', (tester) async {
    await tester.pumpWidget(_wrap(const AuthScreen()));
    expect(find.text('FitTrack AI'), findsOneWidget);
    expect(find.text('Sign in to track macros, workouts & form'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('auth screen toggles to signup', (tester) async {
    await tester.pumpWidget(_wrap(const AuthScreen()));
    await tester.tap(find.text('New here? Create an account'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Create account'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(3));
  });

  testWidgets('dashboard shows feature cards for logged-in user', (tester) async {
    await tester.pumpWidget(_wrap(const DashboardScreen(), loggedIn: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Macro tracking'), findsOneWidget);
    expect(find.text('Workout logging'), findsOneWidget);
    expect(find.text('AI form coach'), findsOneWidget);
    expect(find.text('AI overview'), findsOneWidget);
  });

  testWidgets('RootGate routes to dashboard when logged in', (tester) async {
    await tester.pumpWidget(_wrap(const RootGate(), loggedIn: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('FitTrack AI'), findsOneWidget);
  });

  testWidgets('manual macro screen toggles between search and describe modes', (tester) async {
    await tester.pumpWidget(_wrap(const ManualMacroScreen()));
    await tester.pump();
    expect(find.text('Log meal manually'), findsOneWidget);
    expect(find.text('Search foods'), findsOneWidget);
    expect(find.text('Describe meal'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    await tester.tap(find.text('Describe meal'));
    await tester.pump();
    expect(find.text('Estimate macros'), findsOneWidget);
  });
}
