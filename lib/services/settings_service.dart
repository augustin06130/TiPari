import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Mettre à jour le profil utilisateur
  Future<void> updateUserProfile({
    String? name,
    String? bio,
    String? phone,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      Map<String, dynamic> updateData = {};
      
      if (name != null) updateData['name'] = name;
      if (name != null) updateData['displayName'] = name;
      if (bio != null) updateData['bio'] = bio;
      if (phone != null) updateData['phone'] = phone;
      
      updateData['updatedAt'] = Timestamp.now();

      await _firestore
          .collection('users')
          .doc(user.uid)
          .update(updateData);

      // Mettre à jour le displayName Firebase Auth si le nom change
      if (name != null) {
        await user.updateDisplayName(name);
      }
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour du profil: $e');
    }
  }

  // Changer le mot de passe
  Future<void> changePassword(String currentPassword, String newPassword) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      // Ré-authentifier l'utilisateur
      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: currentPassword,
      );

      await user.reauthenticateWithCredential(credential);
      
      // Changer le mot de passe
      await user.updatePassword(newPassword);
    } catch (e) {
      throw Exception('Erreur lors du changement de mot de passe: $e');
    }
  }

  // Supprimer le compte
  Future<void> deleteAccount(String password) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      // Ré-authentifier l'utilisateur
      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );

      await user.reauthenticateWithCredential(credential);

      // Supprimer les données utilisateur de Firestore
      await _firestore.collection('users').doc(user.uid).delete();
      
      // Supprimer tous les paris de l'utilisateur
      final betsSnapshot = await _firestore
          .collection('bets')
          .where('userId', isEqualTo: user.uid)
          .get();

      for (var doc in betsSnapshot.docs) {
        await doc.reference.delete();
      }

      // Supprimer le compte Firebase Auth
      await user.delete();
    } catch (e) {
      throw Exception('Erreur lors de la suppression du compte: $e');
    }
  }

  // Sauvegarder les préférences de notification
  Future<void> saveNotificationSettings({
    required bool pushNotifications,
    required bool emailNotifications,
    required bool betReminders,
    required bool friendNotifications,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('push_notifications', pushNotifications);
      await prefs.setBool('email_notifications', emailNotifications);
      await prefs.setBool('bet_reminders', betReminders);
      await prefs.setBool('friend_notifications', friendNotifications);

      // Sauvegarder aussi dans Firestore pour synchronisation
      final user = _auth.currentUser;
      if (user != null) {
        await _firestore.collection('users').doc(user.uid).update({
          'notificationSettings': {
            'pushNotifications': pushNotifications,
            'emailNotifications': emailNotifications,
            'betReminders': betReminders,
            'friendNotifications': friendNotifications,
          }
        });
      }
    } catch (e) {
      throw Exception('Erreur lors de la sauvegarde des paramètres: $e');
    }
  }

  // Récupérer les préférences de notification
  Future<Map<String, bool>> getNotificationSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      return {
        'pushNotifications': prefs.getBool('push_notifications') ?? true,
        'emailNotifications': prefs.getBool('email_notifications') ?? true,
        'betReminders': prefs.getBool('bet_reminders') ?? true,
        'friendNotifications': prefs.getBool('friend_notifications') ?? true,
      };
    } catch (e) {
      return {
        'pushNotifications': true,
        'emailNotifications': true,
        'betReminders': true,
        'friendNotifications': true,
      };
    }
  }

  // Sauvegarder les préférences de paris
  Future<void> saveBettingPreferences({
    required double defaultBetAmount,
    required bool autoConfirmBets,
    required bool showOddsChanges,
    required String defaultBetType,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('default_bet_amount', defaultBetAmount);
      await prefs.setBool('auto_confirm_bets', autoConfirmBets);
      await prefs.setBool('show_odds_changes', showOddsChanges);
      await prefs.setString('default_bet_type', defaultBetType);

      // Sauvegarder aussi dans Firestore
      final user = _auth.currentUser;
      if (user != null) {
        await _firestore.collection('users').doc(user.uid).update({
          'bettingPreferences': {
            'defaultBetAmount': defaultBetAmount,
            'autoConfirmBets': autoConfirmBets,
            'showOddsChanges': showOddsChanges,
            'defaultBetType': defaultBetType,
          }
        });
      }
    } catch (e) {
      throw Exception('Erreur lors de la sauvegarde des préférences: $e');
    }
  }

  // Récupérer les préférences de paris
  Future<Map<String, dynamic>> getBettingPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      return {
        'defaultBetAmount': prefs.getDouble('default_bet_amount') ?? 10.0,
        'autoConfirmBets': prefs.getBool('auto_confirm_bets') ?? false,
        'showOddsChanges': prefs.getBool('show_odds_changes') ?? true,
        'defaultBetType': prefs.getString('default_bet_type') ?? 'simple',
      };
    } catch (e) {
      return {
        'defaultBetAmount': 10.0,
        'autoConfirmBets': false,
        'showOddsChanges': true,
        'defaultBetType': 'simple',
      };
    }
  }

  // Récupérer les données de l'utilisateur
  Future<Map<String, dynamic>> getUserData() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      final userDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .get();

      Map<String, dynamic> userData;
      
      if (userDoc.exists) {
        userData = userDoc.data()!;
      } else {
        // Créer un profil par défaut
        userData = {
          'name': user.displayName ?? 'Utilisateur',
          'bio': '',
          'phone': '',
          'createdAt': Timestamp.now(),
          'friends': [],
        };
        
        await _firestore
            .collection('users')
            .doc(user.uid)
            .set(userData);
      }
      
      // Toujours inclure l'email actuel de Firebase Auth
      userData['email'] = user.email ?? '';
      
      return userData;
    } catch (e) {
      throw Exception('Erreur lors de la récupération des données: $e');
    }
  }

  // Exporter les données utilisateur
  Future<Map<String, dynamic>> exportUserData() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      // Récupérer le profil utilisateur
      final userDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .get();

      // Récupérer tous les paris
      final betsSnapshot = await _firestore
          .collection('bets')
          .where('userId', isEqualTo: user.uid)
          .get();

      final userData = userDoc.exists ? userDoc.data()! : {};
      final betsData = betsSnapshot.docs.map((doc) => {
        'id': doc.id,
        ...doc.data(),
      }).toList();

      return {
        'profile': userData,
        'bets': betsData,
        'exportDate': DateTime.now().toIso8601String(),
      };
    } catch (e) {
      throw Exception('Erreur lors de l\'export des données: $e');
    }
  }

  // Vider le cache local
  Future<void> clearCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (e) {
      throw Exception('Erreur lors du nettoyage du cache: $e');
    }
  }
}