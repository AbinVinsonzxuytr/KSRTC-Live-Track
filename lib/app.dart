import 'package:flutter/material.dart';
import 'theme/app_theme.dart';
import 'screens/splash_screen.dart';
import 'screens/role_selection_screen.dart';
import 'screens/auth/passenger_login_screen.dart';
import 'screens/auth/conductor_login_screen.dart';
import 'screens/auth/passenger_signup_screen.dart';
import 'screens/auth/conductor_signup_screen.dart';
import 'screens/conductor/conductor_dashboard_screen.dart';
import 'screens/conductor/create_route_screen.dart';
import 'screens/conductor/saved_routes_screen.dart';
import 'screens/conductor/saved_route_details_screen.dart';
import 'screens/conductor/create_schedule_screen.dart';
import 'screens/conductor/manage_schedules_screen.dart';
import 'screens/passenger/passenger_search_screen.dart';
import 'screens/passenger/passenger_results_screen.dart';
import 'screens/passenger/passenger_live_tracking_screen.dart';
import 'screens/passenger/passenger_schedule_screen.dart';
import 'widgets/no_internet_banner.dart';

class KsrtcApp extends StatelessWidget {
  const KsrtcApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'KSRTC Live Track',
      theme: AppTheme.lightTheme,
      initialRoute: '/',
      builder: (context, child) => NoInternetBanner(child: child!),
      routes: {
        '/': (context) => const SplashScreen(),
        '/role': (context) => const RoleSelectionScreen(),
        '/passenger-login': (context) => const PassengerLoginScreen(),
        '/passenger-signup': (context) => const PassengerSignupScreen(),
        '/conductor-login': (context) => const ConductorLoginScreen(),
        '/conductor-signup': (context) => const ConductorSignupScreen(),
        '/conductor-dashboard': (context) => const ConductorDashboardScreen(),
        '/create-route': (context) => const CreateRouteScreen(),
        '/saved-routes': (context) => const SavedRoutesScreen(),
        '/saved-route-details': (context) => const SavedRouteDetailsScreen(),
        '/create-schedule': (context) => const CreateScheduleScreen(),
        '/manage-schedules': (context) => const ManageSchedulesScreen(),
        '/passenger-search': (context) => const PassengerSearchScreen(),
        '/passenger-results': (context) => const PassengerResultsScreen(),
        '/passenger-live': (context) => const PassengerLiveTrackingScreen(),
        '/passenger-schedule': (context) => const PassengerScheduleScreen(),
      },
    );
  }
}
