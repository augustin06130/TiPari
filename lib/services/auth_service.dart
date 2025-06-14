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

      // Mettre à jour le profil avec le nom
      if (userCredential.user != null) {
        await userCredential.user!.updateDisplayName(displayName);
        await userCredential.user!.reload(); // Recharger les données utilisateur
        print('DisplayName mis à jour'); // Debug

        // Créer automatiquement le document utilisateur dans Firestore
        await _createUserDocument(userCredential.user!, displayName);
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

  // Méthode privée pour créer le document utilisateur
  Future<void> _createUserDocument(User user, String displayName) async {
    try {
      // Vérifier si le document existe déjà
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      
      if (!userDoc.exists) {
        // Créer le document utilisateur avec les informations de base
        await _firestore.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'email': user.email ?? '',
          'name': displayName, // Utilisation de 'name' comme demandé
          'displayName': displayName, // Garder aussi displayName pour compatibilité
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          // Champs supplémentaires optionnels pour les paris
          'totalBets': 0,
          'wonBets': 0,
          'lostBets': 0,
          'favoriteCategory': null,
        });
        print('Document utilisateur créé dans Firestore'); // Debug
      } else {
        print('Document utilisateur existe déjà'); // Debug
      }
    } catch (firestoreError) {
      print('Erreur lors de la création du document Firestore: $firestoreError'); // Debug
      // On lance l'erreur car c'est important pour l'intégrité des données
      throw Exception('Impossible de créer le profil utilisateur: $firestoreError');
    }
  }

  // Connexion avec email et mot de passe
  Future<UserCredential> signInWithEmailPassword(
    String email, 
    String password
  ) async {
    try {
      UserCredential userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Optionnel : vérifier/créer le document utilisateur s'il n'existe pas
      // (utile si l'utilisateur a été créé avant cette version du code)
      if (userCredential.user != null) {
        await _ensureUserDocumentExists(userCredential.user!);
      }

      return userCredential;
    } on FirebaseAuthException catch (e) {
      throw e;
    } catch (e) {
      throw Exception('Erreur lors de la connexion: $e');
    }
  }

  // Méthode pour s'assurer que le document utilisateur existe
  Future<void> _ensureUserDocumentExists(User user) async {
    try {
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      
      if (!userDoc.exists) {
        await _firestore.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'email': user.email ?? '',
          'name': user.displayName ?? 'Utilisateur',
          'displayName': user.displayName ?? 'Utilisateur',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'totalBets': 0,
          'wonBets': 0,
          'lostBets': 0,
          'favoriteCategory': null,
        });
        print('Document utilisateur créé lors de la connexion'); // Debug
      }
    } catch (e) {
      print('Erreur lors de la vérification du document utilisateur: $e'); // Debug
      // On ne lance pas d'erreur ici pour ne pas bloquer la connexion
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
      // Ajouter automatiquement le timestamp de mise à jour
      data['updatedAt'] = FieldValue.serverTimestamp();
      await _firestore.collection('users').doc(uid).update(data);
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour: $e');
    }
  }

  // Méthode utilitaire pour obtenir les statistiques utilisateur
  Future<Map<String, dynamic>?> getUserStats(String uid) async {
    try {
      final userDoc = await _firestore.collection('users').doc(uid).get();
      if (userDoc.exists) {
        final data = userDoc.data() as Map<String, dynamic>;
        return {
          'totalBets': data['totalBets'] ?? 0,
          'wonBets': data['wonBets'] ?? 0,
          'lostBets': data['lostBets'] ?? 0,
          'favoriteCategory': data['favoriteCategory'],
        };
      }
      return null;
    } catch (e) {
      throw Exception('Erreur lors de la récupération des statistiques: $e');
    }
  }

  // Méthode pour mettre à jour les statistiques de paris
  Future<void> updateUserBetStats(String uid, {bool won = false}) async {
    try {
      final userRef = _firestore.collection('users').doc(uid);
      
      await _firestore.runTransaction((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>;
          final totalBets = (data['totalBets'] ?? 0) + 1;
          final wonBets = (data['wonBets'] ?? 0) + (won ? 1 : 0);
          final lostBets = (data['lostBets'] ?? 0) + (won ? 0 : 1);
          
          transaction.update(userRef, {
            'totalBets': totalBets,
            'wonBets': wonBets,
            'lostBets': lostBets,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour des statistiques: $e');
    }
  }
}
