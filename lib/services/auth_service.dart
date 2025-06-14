import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Obtenir l'utilisateur actuel
  User? get currentUser => _auth.currentUser;

  // Stream de l'état d'authentification
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Inscription avec email et mot de passe
  Future<UserCredential> registerWithEmailPassword(
    String email, 
    String password, 
    String displayName
  ) async {
    try {
      print('Début de l\'inscription pour: $email'); // Debug
      
      // Créer l'utilisateur
      UserCredential userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      print('Utilisateur créé avec UID: ${userCredential.user?.uid}'); // Debug

      // Attendre un peu pour que l'utilisateur soit bien créé
      await Future.delayed(const Duration(milliseconds: 500));

      // Mettre à jour le profil avec le nom
      if (userCredential.user != null) {
        await userCredential.user!.updateDisplayName(displayName);
        await userCredential.user!.reload(); // Recharger les données utilisateur
        print('DisplayName mis à jour'); // Debug

        // Sauvegarder les informations supplémentaires dans Firestore
        try {
          await _firestore.collection('users').doc(userCredential.user!.uid).set({
            'uid': userCredential.user!.uid,
            'email': email,
            'displayName': displayName,
            'createdAt': FieldValue.serverTimestamp(),
          });
          print('Données sauvegardées dans Firestore'); // Debug
        } catch (firestoreError) {
          print('Erreur Firestore: $firestoreError'); // Debug
          // On continue même si Firestore échoue
        }
      }

      return userCredential;
    } on FirebaseAuthException catch (e) {
      print('Erreur FirebaseAuth: ${e.code} - ${e.message}'); // Debug
      throw e;
    } catch (e) {
      print('Erreur générale: $e'); // Debug
      throw Exception('Erreur lors de l\'inscription: $e');
    }
  }

  // Connexion avec email et mot de passe
  Future<UserCredential> signInWithEmailPassword(
    String email, 
    String password
  ) async {
    try {
      return await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw e;
    } catch (e) {
      throw Exception('Erreur lors de la connexion: $e');
    }
  }

  // Déconnexion
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (e) {
      throw Exception('Erreur lors de la déconnexion: $e');
    }
  }

  // Réinitialisation du mot de passe
  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw e;
    } catch (e) {
      throw Exception('Erreur lors de la réinitialisation: $e');
    }
  }

  // Obtenir les données utilisateur depuis Firestore
  Future<DocumentSnapshot?> getUserData(String uid) async {
    try {
      return await _firestore.collection('users').doc(uid).get();
    } catch (e) {
      throw Exception('Erreur lors de la récupération des données: $e');
    }
  }

  // Mettre à jour les données utilisateur
  Future<void> updateUserData(String uid, Map<String, dynamic> data) async {
    try {
      await _firestore.collection('users').doc(uid).update(data);
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour: $e');
    }
  }
}