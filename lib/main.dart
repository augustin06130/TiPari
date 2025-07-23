import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:ti_pari/screens/pari/bet_balance_screen.dart';
import 'package:ti_pari/screens/pari/bet_summary_screen.dart';
import 'package:ti_pari/screens/pari/bet_tracking_screen.dart';
import 'package:ti_pari/screens/pari/build_pari_screen.dart';
import 'package:ti_pari/screens/pari/join_bet_screen.dart';
import 'firebase_options.dart';
import 'screens/register_screen.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/loading_screen.dart';
import 'screens/profile/settings_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'services/ads_service.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';  
import 'screens/token_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
 


  // Lance l'app avec initialisation différée
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // Initialise Firebase, AdMob et AdsService
  Future<void> _initializeApp() async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
    );
    await MobileAds.instance.initialize();
    await AdService().initialize();
    await Future.delayed(const Duration(seconds: 2));
  }

 

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _initializeApp(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const MaterialApp(
            home: LoadingScreen(),
          );
        }

        return MaterialApp(
          title: 'TiPari',
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
            useMaterial3: true,
          ),
          home: const AuthWrapper(),
          routes: {
            '/login': (context) => const LoginScreen(),
            '/register': (context) => const RegisterScreen(),
            '/home': (context) => const HomeScreen(),
            '/build_pari': (context) => BuildPariScreen(),
            '/join_bet': (context) => const JoinBetScreen(),
            '/bet_summary': (context) => const BetSummaryScreen(),
            '/bet_tracking': (context) => const BetTrackingScreen(),
            '/bet_balance': (context) => const BetBalanceScreen(),
            '/settings': (context) => const SettingsScreen(),
            '/profile': (context) => const ProfileScreen(),
            '/tokens': (context) => const TokenScreen(),
          },
        );
      },
    );
  }
}


// void main() async {
//   WidgetsFlutterBinding.ensureInitialized();

//   // Affiche l'écran de chargement immédiatement
//   runApp(const LoadingApp());

//   // Initialise Firebase avant de lancer l'app principale
//   await Firebase.initializeApp(
//     options: DefaultFirebaseOptions.currentPlatform,
//   );

//     // Initialiser AdMob
//   await MobileAds.instance.initialize();
  
//   // Initialiser le service de pubs
//   await AdService().initialize();

//   // Optionnel : délai minimum pour affichage du splash
//   await Future.delayed(const Duration(seconds: 2));

//   // Ensuite, lance l'app principale
//   runApp(const MyApp());
// }

// // Widget temporaire de chargement
// class LoadingApp extends StatelessWidget {
//   const LoadingApp({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return const MaterialApp(
//       home: LoadingScreen(),
//     );
//   }
// }

// class MyApp extends StatelessWidget {
//   const MyApp({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       title: 'TiPari',
//       theme: ThemeData(
//         colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
//         useMaterial3: true,
//       ),
//       home: const AuthWrapper(),
//       routes: {
//         '/login': (context) => const LoginScreen(),
//         '/register': (context) => const RegisterScreen(),
//         '/home': (context) => const HomeScreen(),
//         '/build_pari': (context) => BuildPariScreen(),
//         '/join_bet': (context) => const JoinBetScreen(),
//         '/bet_summary': (context) => const BetSummaryScreen(),
//         '/bet_tracking': (context) => const BetTrackingScreen(),
//         '/bet_balance': (context) => const BetBalanceScreen(),
//         '/settings': (context) => const SettingsScreen(),
//         '/profile': (context) => const ProfileScreen(),
//         '/tokens': (context) => const TokenScreen(),
//       },
//     );
//   }
// }

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }
        if (snapshot.hasData) {
          return const HomeScreen();
        }
        return const LoginScreen();
      },
    );
  }
}
