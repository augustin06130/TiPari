import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ProfileService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Récupérer les statistiques de l'utilisateur
  Future<Map<String, dynamic>> getUserStats() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      // Récupérer tous les paris de l'utilisateur
      final betsSnapshot = await _firestore
          .collection('bets')
          .where('userId', isEqualTo: user.uid)
          .get();

      int totalBets = betsSnapshot.docs.length;
      int wonBets = 0;
      int lostBets = 0;
      int pendingBets = 0;
      double totalAmount = 0.0;
      double totalWinnings = 0.0;

      for (var doc in betsSnapshot.docs) {
        final data = doc.data();
        final status = data['status'] ?? 'pending';
        final amount = (data['amount'] ?? 0.0).toDouble();
        
        totalAmount += amount;

        switch (status) {
          case 'won':
            wonBets++;
            totalWinnings += (data['potentialWin'] ?? 0.0).toDouble();
            break;
          case 'lost':
            lostBets++;
            break;
          default:
            pendingBets++;
        }
      }

      double winRate = totalBets > 0 ? (wonBets / totalBets) * 100 : 0.0;
      double profit = totalWinnings - totalAmount;

      return {
        'totalBets': totalBets,
        'wonBets': wonBets,
        'lostBets': lostBets,
        'pendingBets': pendingBets,
        'winRate': winRate,
        'totalAmount': totalAmount,
        'totalWinnings': totalWinnings,
        'profit': profit,
      };
    } catch (e) {
      throw Exception('Erreur lors de la récupération des statistiques: $e');
    }
  }

  // Récupérer la liste des paris avec leurs détails
  Future<List<Map<String, dynamic>>> getUserBetsHistory() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      // Utiliser une requête simple sans orderBy pour éviter l'erreur d'index
      final betsSnapshot = await _firestore
          .collection('bets')
          .where('userId', isEqualTo: user.uid)
          .get();

      // Trier les résultats côté client
      final betsList = betsSnapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          'matchName': data['matchName'] ?? 'Match inconnu',
          'betType': data['betType'] ?? 'Pari simple',
          'amount': (data['amount'] ?? 0.0).toDouble(),
          'odds': (data['odds'] ?? 1.0).toDouble(),
          'potentialWin': (data['potentialWin'] ?? 0.0).toDouble(),
          'status': data['status'] ?? 'pending',
          'createdAt': data['createdAt'] as Timestamp?,
          'timesUsed': data['timesUsed'] ?? 1,
        };
      }).toList();

      // Trier par date de création (plus récent en premier)
      betsList.sort((a, b) {
        final dateA = a['createdAt'] as Timestamp?;
        final dateB = b['createdAt'] as Timestamp?;
        if (dateA == null && dateB == null) return 0;
        if (dateA == null) return 1;
        if (dateB == null) return -1;
        return dateB.compareTo(dateA);
      });

      return betsList;

      return betsSnapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'id': doc.id,
          'matchName': data['matchName'] ?? 'Match inconnu',
          'betType': data['betType'] ?? 'Pari simple',
          'amount': (data['amount'] ?? 0.0).toDouble(),
          'odds': (data['odds'] ?? 1.0).toDouble(),
          'potentialWin': (data['potentialWin'] ?? 0.0).toDouble(),
          'status': data['status'] ?? 'pending',
          'createdAt': data['createdAt'] as Timestamp?,
          'timesUsed': data['timesUsed'] ?? 1,
        };
      }).toList();
    } catch (e) {
      throw Exception('Erreur lors de la récupération de l\'historique: $e');
    }
  }

  // Récupérer les informations du profil utilisateur
  Future<Map<String, dynamic>> getUserProfile() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      final userDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .get();

      if (userDoc.exists) {
        return userDoc.data() ?? {};
      } else {
        // Créer un profil par défaut si il n'existe pas
        final defaultProfile = {
          'name': user.displayName ?? 'Utilisateur',
          'email': user.email ?? '',
          'createdAt': Timestamp.now(),
          'friends': [],
        };
        
        await _firestore
            .collection('users')
            .doc(user.uid)
            .set(defaultProfile);
            
        return defaultProfile;
      }
    } catch (e) {
      throw Exception('Erreur lors de la récupération du profil: $e');
    }
  }

  // Mettre à jour le profil utilisateur
  Future<void> updateUserProfile(Map<String, dynamic> profileData) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      await _firestore
          .collection('users')
          .doc(user.uid)
          .update(profileData);
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour du profil: $e');
    }
  }

  // Récupérer la liste d'amis
  Future<List<Map<String, dynamic>>> getFriendsList() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      final userDoc = await _firestore
          .collection('users')
          .doc(user.uid)
          .get();

      if (!userDoc.exists) return [];

      final friendsIds = List<String>.from(userDoc.data()?['friends'] ?? []);
      
      if (friendsIds.isEmpty) return [];

      final friendsData = <Map<String, dynamic>>[];
      
      for (String friendId in friendsIds) {
        final friendDoc = await _firestore
            .collection('users')
            .doc(friendId)
            .get();
            
        if (friendDoc.exists) {
          final friendData = friendDoc.data()!;
          friendData['id'] = friendId;
          friendsData.add(friendData);
        }
      }

      return friendsData;
    } catch (e) {
      throw Exception('Erreur lors de la récupération des amis: $e');
    }
  }

  // Ajouter un ami
  Future<void> addFriend(String friendEmail) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      // Trouver l'utilisateur par email
      final friendQuery = await _firestore
          .collection('users')
          .where('email', isEqualTo: friendEmail)
          .get();

      if (friendQuery.docs.isEmpty) {
        throw Exception('Aucun utilisateur trouvé avec cet email');
      }

      final friendId = friendQuery.docs.first.id;
      
      if (friendId == user.uid) {
        throw Exception('Vous ne pouvez pas vous ajouter vous-même');
      }

      // Ajouter l'ami à la liste
      await _firestore.collection('users').doc(user.uid).update({
        'friends': FieldValue.arrayUnion([friendId])
      });

      // Ajouter l'utilisateur actuel à la liste d'amis de l'autre utilisateur
      await _firestore.collection('users').doc(friendId).update({
        'friends': FieldValue.arrayUnion([user.uid])
      });

    } catch (e) {
      throw Exception('Erreur lors de l\'ajout d\'ami: $e');
    }
  }
}