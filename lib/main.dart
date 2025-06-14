import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:ti_pari/screens/pari/add_user_screen.dart';
import 'package:ti_pari/screens/pari/build_pari_screen.dart';
import 'firebase_options.dart';
import 'screens/register_screen.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/loading_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Affiche l'écran de chargement immédiatement
  runApp(const LoadingApp());

  // Initialise Firebase avant de lancer l'app principale
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Optionnel : délai minimum pour affichage du splash
  await Future.delayed(const Duration(seconds: 2));

  // Ensuite, lance l'app principale
  runApp(const MyApp());
}

// Widget temporaire de chargement
class LoadingApp extends StatelessWidget {
  const LoadingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: LoadingScreen(),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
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
        '/add_user': (context) => const AddParticipantsScreen(),
      },
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({Key? key}) : super(key: key);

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



// import 'package:flutter/material.dart';
// import 'package:firebase_core/firebase_core.dart';
// import 'package:firebase_auth/firebase_auth.dart';
// import 'firebase_options.dart'; // Généré par FlutterFire CLI
// import 'screens/register_screen.dart';
// import 'screens/login_screen.dart';
// import 'screens/home_screen.dart';
// import 'screens/loading_screen.dart'; // Ajoutez cet import

// void main() async {
//   WidgetsFlutterBinding.ensureInitialized();
//   runApp(const MyApp());
// }

// class MyApp extends StatefulWidget {
//   const MyApp({Key? key}) : super(key: key);

//   @override
//   State<MyApp> createState() => _MyAppState();
// }

// class _MyAppState extends State<MyApp> {
//   bool _isFirebaseInitialized = false;

//   @override
//   void initState() {
//     super.initState();
//     _initializeFirebase();
//   }

//   Future<void> _initializeFirebase() async {
//     try {
//       // Initialiser Firebase
//       await Firebase.initializeApp(
//         options: DefaultFirebaseOptions.currentPlatform,
//       );
      
//       // Optionnel : ajouter un délai minimum pour que l'écran de chargement soit visible
//       await Future.delayed(const Duration(seconds: 2));
      
//       setState(() {
//         _isFirebaseInitialized = true;
//       });
//     } catch (e) {
//       // Gérer les erreurs d'initialisation
//       print('Erreur lors de l\'initialisation de Firebase: $e');
//       setState(() {
//         _isFirebaseInitialized = true; // Continuer même en cas d'erreur
//       });
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       title: 'TiPari',
//       theme: ThemeData(
//         colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
//         useMaterial3: true,
//       ),
//       // Afficher LoadingScreen tant que Firebase n'est pas initialisé
//       home: _isFirebaseInitialized ? const AuthWrapper() : const LoadingScreen(),
//       routes: {
//         '/login': (context) => const LoginScreen(),
//         '/register': (context) => const RegisterScreen(),
//         '/home': (context) => const HomeScreen(),
//       },
//     );
//   }
// }

// class AuthWrapper extends StatelessWidget {
//   const AuthWrapper({Key? key}) : super(key: key);

//   @override
//   Widget build(BuildContext context) {
//     return StreamBuilder<User?>(
//       stream: FirebaseAuth.instance.authStateChanges(),
//       builder: (context, snapshot) {
//         // Vérifier l'état de connexion
//         if (snapshot.connectionState == ConnectionState.waiting) {
//           return const LoadingScreen();
//         }
        
//         // Si l'utilisateur est connecté, aller à l'écran principal
//         if (snapshot.hasData) {
//           return const HomeScreen();
//         }
        
//         // Sinon, aller à l'écran de connexion
//         return const LoginScreen();
//       },
//     );
//   }
// }
