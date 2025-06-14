import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class BetService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Obtenir l'utilisateur actuel
  User? get currentUser => _auth.currentUser;

  // Créer un nouveau pari
  Future<String> createBet({
    required String nom,
    required String description,
    required String theme,
    required double devise,
  }) async {
    try {
      // Vérifier que l'utilisateur est connecté
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      print('Début de la création du pari pour: ${currentUser!.uid}'); // Debug

      // Créer les données du pari
      Map<String, dynamic> betData = {
        'nom': nom,
        'description': description,
        'theme': theme.isNotEmpty ? theme : null,
        'devise': devise,
        'creatorUid': currentUser!.uid,
        'creatorEmail': currentUser!.email ?? '',
        'creatorName': currentUser!.displayName ?? 'Utilisateur',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'status': 'active', // active, completed, cancelled
        'participants': [], // Liste des UIDs des participants
        'totalParticipants': 0,
        'isPublic': true, // Par défaut public
      };

      print('Données du pari préparées'); // Debug

      // Ajouter le pari à la collection 'bets'
      DocumentReference betRef = await _firestore.collection('bets').add(betData);
      
      print('Pari créé avec ID: ${betRef.id}'); // Debug

      // Optionnel : Mettre à jour les statistiques utilisateur
      await _updateUserBetCreationStats(currentUser!.uid);

      return betRef.id;
    } on FirebaseException catch (e) {
      print('Erreur Firebase lors de la création du pari: ${e.code} - ${e.message}'); // Debug
      throw Exception('Erreur Firebase: ${e.message}');
    } catch (e) {
      print('Erreur générale lors de la création du pari: $e'); // Debug
      throw Exception('Erreur lors de la création du pari: $e');
    }
  }

  // Mettre à jour les stats de création de paris de l'utilisateur
  Future<void> _updateUserBetCreationStats(String uid) async {
    try {
      final userRef = _firestore.collection('users').doc(uid);
      
      await _firestore.runTransaction((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>;
          final createdBets = (data['createdBets'] ?? 0) + 1;
          
          transaction.update(userRef, {
            'createdBets': createdBets,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          
          print('Statistiques utilisateur mises à jour'); // Debug
        } else {
          print('Document utilisateur non trouvé pour les stats'); // Debug
        }
      });
    } catch (e) {
      print('Erreur lors de la mise à jour des stats utilisateur: $e'); // Debug
      // On ne lance pas d'erreur pour ne pas bloquer la création du pari
    }
  }

  // Obtenir tous les paris
  Stream<QuerySnapshot> getAllBets() {
    return _firestore
        .collection('bets')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  // Obtenir les paris d'un utilisateur spécifique
  Stream<QuerySnapshot> getUserBets(String uid) {
    return _firestore
        .collection('bets')
        .where('creatorUid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  // Obtenir les paris par thème
  Stream<QuerySnapshot> getBetsByTheme(String theme) {
    return _firestore
        .collection('bets')
        .where('theme', isEqualTo: theme)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  // Obtenir un pari spécifique
  Future<DocumentSnapshot?> getBet(String betId) async {
    try {
      return await _firestore.collection('bets').doc(betId).get();
    } catch (e) {
      throw Exception('Erreur lors de la récupération du pari: $e');
    }
  }

  // Mettre à jour un pari (seul le créateur peut le faire)
  Future<void> updateBet(String betId, Map<String, dynamic> updates) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Vérifier que l'utilisateur est le créateur du pari
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      if (!betDoc.exists) {
        throw Exception('Pari non trouvé');
      }

      final betData = betDoc.data() as Map<String, dynamic>;
      if (betData['creatorUid'] != currentUser!.uid) {
        throw Exception('Seul le créateur peut modifier ce pari');
      }

      // Ajouter le timestamp de mise à jour
      updates['updatedAt'] = FieldValue.serverTimestamp();
      
      await _firestore.collection('bets').doc(betId).update(updates);
      print('Pari mis à jour avec succès'); // Debug
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour du pari: $e');
    }
  }

  // Supprimer un pari (seul le créateur peut le faire)
  Future<void> deleteBet(String betId) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Vérifier que l'utilisateur est le créateur du pari
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      if (!betDoc.exists) {
        throw Exception('Pari non trouvé');
      }

      final betData = betDoc.data() as Map<String, dynamic>;
      if (betData['creatorUid'] != currentUser!.uid) {
        throw Exception('Seul le créateur peut supprimer ce pari');
      }

      await _firestore.collection('bets').doc(betId).delete();
      print('Pari supprimé avec succès'); // Debug
    } catch (e) {
      throw Exception('Erreur lors de la suppression du pari: $e');
    }
  }

  // Rejoindre un pari
  Future<void> joinBet(String betId) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      final betRef = _firestore.collection('bets').doc(betId);
      
      await _firestore.runTransaction((transaction) async {
        final betDoc = await transaction.get(betRef);
        
        if (!betDoc.exists) {
          throw Exception('Pari non trouvé');
        }

        final betData = betDoc.data() as Map<String, dynamic>;
        
        // Vérifier que l'utilisateur n'est pas déjà participant
        final participants = List<String>.from(betData['participants'] ?? []);
        if (participants.contains(currentUser!.uid)) {
          throw Exception('Vous participez déjà à ce pari');
        }

        // Vérifier que l'utilisateur n'est pas le créateur
        if (betData['creatorUid'] == currentUser!.uid) {
          throw Exception('Vous ne pouvez pas participer à votre propre pari');
        }

        // Ajouter l'utilisateur aux participants
        participants.add(currentUser!.uid);
        
        transaction.update(betRef, {
          'participants': participants,
          'totalParticipants': participants.length,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

      print('Participation au pari réussie'); // Debug
    } catch (e) {
      throw Exception('Erreur lors de la participation au pari: $e');
    }
  }

  // Obtenir les statistiques des paris
  Future<Map<String, dynamic>> getBetStats() async {
    try {
      final betsSnapshot = await _firestore.collection('bets').get();
      final activeBets = betsSnapshot.docs.where((doc) => doc.data()['status'] == 'active').length;
      final totalBets = betsSnapshot.docs.length;
      
      return {
        'totalBets': totalBets,
        'activeBets': activeBets,
        'completedBets': totalBets - activeBets,
      };
    } catch (e) {
      throw Exception('Erreur lors de la récupération des statistiques: $e');
    }
  }

  // Rechercher des paris
  Future<List<DocumentSnapshot>> searchBets(String searchTerm) async {
    try {
      // Recherche dans les noms et descriptions
      final nameResults = await _firestore
          .collection('bets')
          .where('nom', isGreaterThanOrEqualTo: searchTerm)
          .where('nom', isLessThanOrEqualTo: searchTerm + '\uf8ff')
          .get();

      return nameResults.docs;
    } catch (e) {
      throw Exception('Erreur lors de la recherche: $e');
    }
  }
}