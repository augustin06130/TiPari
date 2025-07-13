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
      //TODO: begin generateFriendCode
  // Générer un code ami à 6 chiffres unique pour l'utilisateur
  Future<String> generateFriendCode() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      print('Génération d\'un code pour: ${user.uid}');

      // Vérifier si l'utilisateur a déjà un code
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      
      if (userDoc.exists && userDoc.data()?['friendCode'] != null) {
        final existingCode = userDoc.data()!['friendCode'].toString();
        print('Code existant trouvé: $existingCode');
        return existingCode;
      }

      // Générer un nouveau code à 6 chiffres
      String newCode;
      bool isUnique = false;
      int attempts = 0;
      
      do {
        newCode = _generateRandomCode();
        attempts++;
        
        print('Tentative $attempts: Code généré $newCode');
        
        try {
          // Vérifier l'unicité du code
          final existingCode = await _firestore
              .collection('users')
              .where('friendCode', isEqualTo: newCode)
              .limit(1)
              .get();
              
          isUnique = existingCode.docs.isEmpty;
          print('Code $newCode unique: $isUnique');
        } catch (e) {
          print('Erreur lors de la vérification de l\'unicité: $e');
          // En cas d'erreur de permissions, continuer avec le code généré
          isUnique = true;
        }
        
        // Éviter une boucle infinie
        if (attempts > 10) {
          print('Trop de tentatives, utilisation du dernier code généré');
          isUnique = true;
        }
      } while (!isUnique);

      // Sauvegarder le code pour cet utilisateur
      try {
        await _firestore.collection('users').doc(user.uid).set({
          'friendCode': newCode,
          'friendCodeGeneratedAt': Timestamp.now(),
          'name': user.displayName ?? 'Utilisateur',
          'email': user.email ?? '',
          'createdAt': Timestamp.now(),
        }, SetOptions(merge: true)); // Utiliser merge pour ne pas écraser les données existantes
        
        print('Code $newCode sauvegardé avec succès');
      } catch (e) {
        print('Erreur lors de la sauvegarde: $e');
        throw Exception('Erreur lors de la sauvegarde du code: $e');
      }

      return newCode;
    } catch (e) {
      print('Erreur generateFriendCode: $e');
      throw Exception('Erreur lors de la génération du code: $e');
    }
  }

  // Générer un code aléatoire à 6 chiffres
  String _generateRandomCode() {
    final random = DateTime.now().millisecondsSinceEpoch;
    return (100000 + (random % 900000)).toString();
  }

  // Obtenir le code ami de l'utilisateur actuel
  Future<String> getUserFriendCode() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      print('Récupération du code pour utilisateur: ${user.uid}');

      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      
      if (userDoc.exists && userDoc.data()?['friendCode'] != null) {
        final code = userDoc.data()!['friendCode'].toString();
        print('Code trouvé: $code');
        return code;
      }

      // Générer un nouveau code si il n'en a pas
      print('Aucun code trouvé, génération d\'un nouveau...');
      final newCode = await generateFriendCode();
      print('Nouveau code généré: $newCode');
      return newCode;
    } catch (e) {
      print('Erreur getUserFriendCode: $e');
      throw Exception('Erreur lors de la récupération du code: $e');
    }
  }

  // Régénérer le code ami (si l'utilisateur veut un nouveau code)
  Future<String> regenerateFriendCode() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      // Supprimer l'ancien code
      await _firestore.collection('users').doc(user.uid).update({
        'friendCode': FieldValue.delete(),
      });

      // Générer un nouveau code
      return await generateFriendCode();
    } catch (e) {
      throw Exception('Erreur lors de la régénération du code: $e');
    }
  }

  // Ajouter un ami par code à 6 chiffres
  Future<void> addFriendByCode(String friendCode) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      // Valider le format du code (6 chiffres)
      if (!RegExp(r'^\d{6}').hasMatch(friendCode)) {
        throw Exception('Le code doit contenir exactement 6 chiffres');
      }

      // Chercher l'utilisateur par son code
      final friendQuery = await _firestore
          .collection('users')
          .where('friendCode', isEqualTo: friendCode)
          .get();
      
      if (friendQuery.docs.isEmpty) {
        throw Exception('Code invalide. Aucun utilisateur trouvé avec ce code.');
      }

      final friendDoc = friendQuery.docs.first;
      final friendId = friendDoc.id;
      
      if (friendId == user.uid) {
        throw Exception('Vous ne pouvez pas vous ajouter vous-même');
      }

      // Vérifier si déjà ami
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      final currentFriends = List<String>.from(userDoc.data()?['friends'] ?? []);
      
      if (currentFriends.contains(friendId)) {
        throw Exception('Cet utilisateur est déjà votre ami');
      }

      // Ajouter l'ami
      await _firestore.collection('users').doc(user.uid).update({
        'friends': FieldValue.arrayUnion([friendId])
      });

      await _firestore.collection('users').doc(friendId).update({
        'friends': FieldValue.arrayUnion([user.uid])
      });

    } catch (e) {
      throw Exception('$e');
    }
  }

  // Générer les données QR code pour l'utilisateur
  Future<String> generateQRCodeData() async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Utilisateur non connecté');

      // S'assurer qu'on a un code ami
      final friendCode = await getUserFriendCode();
      
      if (friendCode.isEmpty) {
        throw Exception('Impossible de récupérer le code ami');
      }
      
      // Récupérer le nom de l'utilisateur
      String userName = 'Utilisateur';
      try {
        final userDoc = await _firestore.collection('users').doc(user.uid).get();
        if (userDoc.exists) {
          userName = userDoc.data()?['name'] ?? user.displayName ?? 'Utilisateur';
        } else {
          userName = user.displayName ?? 'Utilisateur';
        }
      } catch (e) {
        print('Erreur lors de la récupération du nom: $e');
        userName = user.displayName ?? 'Utilisateur';
      }
      
      // Créer les données QR au format simple
      final qrData = 'tipari_friend:$friendCode:$userName';
      
      print('QR Data généré: $qrData');
      return qrData;
      
    } catch (e) {
      print('Erreur generateQRCodeData: $e');
      throw Exception('Erreur lors de la génération du QR code: $e');
    }
  }

  // Traiter les données d'un QR code scanné
  Future<void> addFriendFromQRCode(String qrData) async {
    try {
      // Parser les données du QR code
      final parts = qrData.split(':');
      
      if (parts.length < 2 || parts[0] != 'tipari_friend') {
        throw Exception('QR code invalide. Ce n\'est pas un code TiPari.');
      }
      
      final friendCode = parts[1];
      
      // Utiliser la méthode existante pour ajouter par code
      await addFriendByCode(friendCode);
      
    } catch (e) {
      throw Exception('$e');
    }
  }

  // Méthode simplifiée pour ajouter un ami (garde la compatibilité)
  Future<void> addFriend(String input) async {
    // Si c'est un code à 6 chiffres, utiliser addFriendByCode
    if (RegExp(r'^\d{6}').hasMatch(input)) {
      return await addFriendByCode(input);
    }
    
    // Sinon, essayer comme QR code data
    if (input.contains('tipari_friend:')) {
      return await addFriendFromQRCode(input);
    }
    
    // Sinon, traiter comme email (ancienne méthode)
    throw Exception('Format non reconnu. Utilisez un code à 6 chiffres ou un QR code TiPari.');
  }
}