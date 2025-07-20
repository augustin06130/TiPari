import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'token_service.dart';
import 'dart:math' as math;

class BetService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final TokenService _tokenService = TokenService();


  // Obtenir l'utilisateur actuel
  User? get currentUser => _auth.currentUser;



// Créer un pari avec des jetons
  Future<String> createBetWithTokens({
    required String nom,
    required String description,
    required String theme,
    required int tokenAmount, // Montant en jetons au lieu de devise
  }) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Vérifier que l'utilisateur a assez de jetons
      final hasEnoughTokens = await _tokenService.hasEnoughTokensForBet(tokenAmount);
      if (!hasEnoughTokens) {
        throw Exception('Solde de jetons insuffisant');
      }

      // Déduire les jetons pour créer le pari
      final deductionSuccess = await _tokenService.deductTokens(
        tokenAmount, 
        'Création du pari: $nom'
      );
      if (!deductionSuccess) {
        throw Exception('Erreur lors de la déduction des jetons');
      }

      // Générer un code de jointure unique
      final joinCode = await generateUniqueJoinCode();

      // Créer les données du pari avec jetons
      Map<String, dynamic> betData = {
        'nom': nom,
        'description': description,
        'theme': theme.isNotEmpty ? theme : null,
        'creatorUid': currentUser!.uid,
        'creatorEmail': currentUser!.email ?? '',
        'creatorName': currentUser!.displayName ?? 'Utilisateur',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'status': 'active',
        'participants': [],
        'totalParticipants': 0,
        'isPublic': true,
        'joinCode': joinCode,
        'tokenBased': true, // Nouveau: indique que c'est un pari en jetons
        'entryTokens': tokenAmount, // Montant d'entrée en jetons
        'totalTokenPot': tokenAmount, // Pot total en jetons
        'tokenDistribution': {}, // Distribution des jetons par utilisateur
      };

      // Ajouter le pari à la collection 'bets'
      DocumentReference betRef = await _firestore.collection('bets').add(betData);
      
      print('Pari en jetons créé avec ID: ${betRef.id}');
      return betRef.id;
    } catch (e) {
      print('Erreur lors de la création du pari en jetons: $e');
      throw Exception('Erreur lors de la création du pari: $e');
    }
  }

  // Rejoindre un pari avec des jetons
  Future<void> joinBetWithTokens(String betId) async {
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
        
        // Vérifier que c'est un pari en jetons
        if (betData['tokenBased'] != true) {
          throw Exception('Ce pari n\'utilise pas le système de jetons');
        }

        final entryTokens = betData['entryTokens'] ?? 0;
        
        // Vérifier que l'utilisateur a assez de jetons
        final hasEnoughTokens = await _tokenService.hasEnoughTokensForBet(entryTokens);
        if (!hasEnoughTokens) {
          throw Exception('Solde de jetons insuffisant ($entryTokens jetons requis)');
        }

        // Vérifier que l'utilisateur n'est pas déjà participant
        final participants = List<String>.from(betData['participants'] ?? []);
        if (participants.contains(currentUser!.uid)) {
          throw Exception('Vous participez déjà à ce pari');
        }

        if (betData['creatorUid'] == currentUser!.uid) {
          throw Exception('Vous ne pouvez pas participer à votre propre pari');
        }

        // Déduire les jetons
        final deductionSuccess = await _tokenService.deductTokens(
          entryTokens, 
          'Participation au pari: ${betData['nom']}'
        );
        if (!deductionSuccess) {
          throw Exception('Erreur lors de la déduction des jetons');
        }

        // Ajouter l'utilisateur aux participants
        participants.add(currentUser!.uid);
        
        // Mettre à jour le pot total
        final currentPot = betData['totalTokenPot'] ?? 0;
        final newPot = currentPot + entryTokens;

        // Récupérer les noms existants
        Map<String, dynamic> participantNames = {};
        if (betData['participantNames'] != null) {
          participantNames = Map<String, dynamic>.from(betData['participantNames']);
        }
        
        participantNames[currentUser!.uid] = currentUser!.displayName ?? 'Utilisateur';

        transaction.update(betRef, {
          'participants': participants,
          'totalParticipants': participants.length,
          'participantNames': participantNames,
          'totalTokenPot': newPot,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        print('Utilisateur ${currentUser!.uid} ajouté au pari en jetons');
      });

      await ensureParticipantNamesUpdated(betId);
      print('Participation au pari en jetons réussie');
    } catch (e) {
      print('Erreur joinBetWithTokens: $e');
      throw Exception('Erreur lors de la participation au pari: $e');
    }
  }

  // Distribuer les jetons aux gagnants à la fin du pari
  Future<void> distributeTokensToWinners(String betId, List<String> winnerIds) async {
    try {
      final betDoc = await getBetById(betId);
      final betData = betDoc.data() as Map<String, dynamic>;

      if (betData['tokenBased'] != true) {
        throw Exception('Ce pari n\'utilise pas le système de jetons');
      }

      final totalPot = betData['totalTokenPot'] ?? 0;
      
      if (winnerIds.isEmpty || totalPot <= 0) {
        print('Aucun gagnant ou pot vide');
        return;
      }

      // Calculer la répartition (pot divisé équitablement entre les gagnants)
      final tokensPerWinner = (totalPot / winnerIds.length).round();
      final remainder = totalPot % winnerIds.length;

      // Distribuer les jetons
      for (int i = 0; i < winnerIds.length; i++) {
        final winnerId = winnerIds[i];
        int tokensToGive = tokensPerWinner;
        
        // Donner le reste au premier gagnant
        if (i == 0) {
          tokensToGive += remainder as int;
        }

        await _tokenService.addTokens(
          tokensToGive,
          'Victoire pari: ${betData['nom']}'
        );
        
        print('$tokensToGive jetons distribués au gagnant $winnerId');
      }

      // Mettre à jour le pari
      await updateBet(betId, {
        'tokensDistributed': true,
        'tokenDistribution': {
          for (String winnerId in winnerIds)
            winnerId: tokensPerWinner + (winnerIds.indexOf(winnerId) == 0 ? remainder : 0)
        },
      });

    } catch (e) {
      print('Erreur lors de la distribution des jetons: $e');
      throw Exception('Erreur lors de la distribution des jetons: $e');
    }
  }

  // Obtenir les informations de jetons d'un pari
  Future<Map<String, dynamic>> getBetTokenInfo(String betId) async {
    try {
      final betDoc = await getBetById(betId);
      final betData = betDoc.data() as Map<String, dynamic>;

      return {
        'isTokenBased': betData['tokenBased'] ?? false,
        'entryTokens': betData['entryTokens'] ?? 0,
        'totalTokenPot': betData['totalTokenPot'] ?? 0,
        'tokensDistributed': betData['tokensDistributed'] ?? false,
        'tokenDistribution': betData['tokenDistribution'] ?? {},
      };
    } catch (e) {
      print('Erreur getBetTokenInfo: $e');
      return {};
    }
  }

  // Annuler un pari et rembourser les jetons
  Future<void> cancelTokenBetAndRefund(String betId) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      final betDoc = await getBetById(betId);
      final betData = betDoc.data() as Map<String, dynamic>;

      // Vérifier que l'utilisateur est le créateur
      if (betData['creatorUid'] != currentUser!.uid) {
        throw Exception('Seul le créateur peut annuler le pari');
      }

      if (betData['tokenBased'] != true) {
        throw Exception('Ce pari n\'utilise pas le système de jetons');
      }

      final entryTokens = betData['entryTokens'] ?? 0;
      final participants = List<String>.from(betData['participants'] ?? []);

      // Rembourser les jetons à tous les participants
      List<String> allParticipants = [betData['creatorUid'], ...participants];
      
      for (String participantId in allParticipants) {
        await _tokenService.addTokens(
          entryTokens,
          'Remboursement pari annulé: ${betData['nom']}'
        );
        print('$entryTokens jetons remboursés à $participantId');
      }

      // Marquer le pari comme annulé
      await updateBet(betId, {
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancelledBy': currentUser!.uid,
        'tokensRefunded': true,
      });

      print('Pari annulé et jetons remboursés');
    } catch (e) {
      print('Erreur lors de l\'annulation du pari: $e');
      throw Exception('Erreur lors de l\'annulation: $e');
    }
  }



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

      // Générer un code de jointure unique
      final joinCode = await generateUniqueJoinCode();

      // Créer les données du pari
      Map<String, dynamic> betData = {
        'nom': nom,
        'description': description,
        'theme': theme.isNotEmpty ? theme : null,
        'creatorUid': currentUser!.uid,
        'creatorEmail': currentUser!.email ?? '',
        'creatorName': currentUser!.displayName ?? 'Utilisateur',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'status': 'active', // active, completed, cancelled
        'participants': [], // Liste des UIDs des participants
        'totalParticipants': 0,
        'isPublic': true, // Par défaut public
        'joinCode': joinCode, // Code de jointure à 6 chiffres
      };

      print('Données du pari préparées avec code: $joinCode'); // Debug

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

  // Obtenir un pari spécifique (ancienne méthode)
  Future<DocumentSnapshot?> getBet(String betId) async {
    try {
      return await _firestore.collection('bets').doc(betId).get();
    } catch (e) {
      throw Exception('Erreur lors de la récupération du pari: $e');
    }
  }

  // Obtenir un pari spécifique avec gestion d'erreur améliorée (NOUVELLE MÉTHODE)
  Future<DocumentSnapshot> getBetById(String betId) async {
    try {
      if (betId.isEmpty) {
        throw Exception('ID du pari invalide');
      }

      print('Recherche du pari avec ID: $betId'); // Debug

      final doc = await _firestore.collection('bets').doc(betId).get();
      
      print('Document trouvé: ${doc.exists}'); // Debug
      
      if (!doc.exists) {
        throw Exception('Pari non trouvé');
      }

      return doc;
    } catch (e) {
      print('Erreur getBetById: $e'); // Debug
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

  Future<Map<String, String>> getUserNamesByUidsOptimized(List<String> uids) async {
    Map<String, String> userNames = {};
    
    try {
      if (uids.isEmpty) {
        return userNames;
      }
      
      print('Récupération des noms pour les UIDs: $uids'); // Debug

      // Récupérer tous les documents en parallèle
      List<Future<DocumentSnapshot>> futures = uids.map((uid) => 
        _firestore.collection('users').doc(uid).get()
      ).toList();
      
      List<DocumentSnapshot> docs = await Future.wait(futures);
      
      // Traiter tous les résultats
      for (int i = 0; i < docs.length; i++) {
        final doc = docs[i];
        final uid = uids[i];
        
        if (doc.exists) {
          final userData = doc.data() as Map<String, dynamic>;
          
          // Essayer plusieurs champs pour le nom avec une priorité
          String userName = userData['displayName'] ?? 
                          userData['name'] ?? 
                          userData['userName'] ?? 
                          userData['email']?.toString().split('@')[0] ??
                          'Utilisateur';
          
          userNames[uid] = userName;
          print('Nom trouvé pour $uid: $userName'); // Debug
        } else {
          userNames[uid] = 'Utilisateur';
          print('Document non trouvé pour $uid, nom par défaut utilisé'); // Debug
        }
      }
      
      print('Tous les noms récupérés: $userNames'); // Debug
      return userNames;
    } catch (e) {
      print('Erreur getUserNamesByUidsOptimized: $e'); // Debug
      
      // En cas d'erreur, essayer la méthode de fallback une par une
      for (String uid in uids) {
        if (!userNames.containsKey(uid)) {
          try {
            final fallbackName = await getUserNameByUidRobust(uid);
            userNames[uid] = fallbackName;
          } catch (fallbackError) {
            print('Erreur fallback pour $uid: $fallbackError');
            userNames[uid] = 'Utilisateur';
          }
        }
      }
      return userNames;
    }
  }

  // MÉTHODE DE FALLBACK - Version plus robuste de la méthode originale
  Future<String> getUserNameByUidRobust(String uid) async {
    try {
      print('Récupération du nom pour UID: $uid'); // Debug
      
      final userDoc = await _firestore.collection('users').doc(uid).get();
      
      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        
        // Essayer plusieurs champs possibles pour le nom
        String userName = userData['name'] ?? 
                        userData['displayName'] ?? 
                        userData['userName'] ?? 
                        userData['email']?.split('@')[0] ?? 
                        'Utilisateur';
        
        print('Nom trouvé pour $uid: $userName'); // Debug
        return userName;
      } else {
        print('Document utilisateur non trouvé pour UID: $uid'); // Debug
        return 'Utilisateur';
      }
    } catch (e) {
      print('Erreur getUserNameByUidRobust pour $uid: $e'); // Debug
      return 'Utilisateur';
    }
  }

  // Rejoindre un pari
  Future<void> joinBet(String betId) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      print('Tentative de rejoindre le pari: $betId par ${currentUser!.uid}'); // Debug

      final betRef = _firestore.collection('bets').doc(betId);
      
      await _firestore.runTransaction((transaction) async {
        final betDoc = await transaction.get(betRef);
        
        if (!betDoc.exists) {
          throw Exception('Pari non trouvé');
        }

        final betData = betDoc.data() as Map<String, dynamic>;
        
        print('Données du pari trouvées: ${betData['nom']}'); // Debug
        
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
        
        // Récupérer le nom de l'utilisateur actuel
        String userName = currentUser!.displayName ?? 'Utilisateur';
        
        // Récupérer les noms existants
        Map<String, dynamic> participantNames = {};
        if (betData['participantNames'] != null) {
          participantNames = Map<String, dynamic>.from(betData['participantNames']);
        }
        
        // Ajouter le nom du nouvel utilisateur
        participantNames[currentUser!.uid] = userName;
        
        transaction.update(betRef, {
          'participants': participants,
          'totalParticipants': participants.length,
          'participantNames': participantNames, // Stocker tous les noms
          'updatedAt': FieldValue.serverTimestamp(),
        });

        print('Utilisateur ${currentUser!.uid} ($userName) ajouté aux participants'); // Debug
      });

      // Après la transaction, s'assurer que les noms sont à jour
      await ensureParticipantNamesUpdated(betId);

      print('Participation au pari réussie'); // Debug
    } catch (e) {
      print('Erreur joinBet: $e'); // Debug
      throw Exception('Erreur lors de la participation au pari: $e');
    }
  }

  // AJOUTEZ aussi cette méthode utilitaire dans BetService pour forcer la mise à jour des noms :

  Future<void> forceUpdateParticipantNames(String betId) async {
    try {
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      
      if (!betDoc.exists) return;
      
      final betData = betDoc.data() as Map<String, dynamic>;
      final participants = List<String>.from(betData['participants'] ?? []);
      final creatorUid = betData['creatorUid'];
      
      // Récupérer tous les UIDs (créateur + participants)
      Set<String> allUserIds = {};
      if (creatorUid != null) allUserIds.add(creatorUid);
      allUserIds.addAll(participants);
      
      // Récupérer les noms via notre méthode optimisée
      final userNames = await getUserNamesByUidsOptimized(allUserIds.toList());
      
      // Mettre à jour le document du pari
      await _firestore.collection('bets').doc(betId).update({
        'participantNames': userNames,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      
      print('Noms des participants forcés pour le pari $betId: $userNames'); // Debug
    } catch (e) {
      print('Erreur lors de la mise à jour forcée des noms: $e'); // Debug
    }
  }

  // MÉTHODE UTILITAIRE pour s'assurer que les noms des participants sont à jour
  Future<void> ensureParticipantNamesUpdated(String betId) async {
    try {
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      
      if (!betDoc.exists) return;
      
      final betData = betDoc.data() as Map<String, dynamic>;
      final participants = List<String>.from(betData['participants'] ?? []);
      final creatorUid = betData['creatorUid'];
      
      // Récupérer tous les UIDs
      Set<String> allUserIds = {};
      if (creatorUid != null) allUserIds.add(creatorUid);
      allUserIds.addAll(participants);
      
      // Récupérer les noms
      final userNames = await getUserNamesByUidsOptimized(allUserIds.toList());
      
      // Mettre à jour le document du pari avec les noms
      Map<String, String> participantNames = {};
      userNames.forEach((uid, name) {
        participantNames[uid] = name;
      });
      
      await _firestore.collection('bets').doc(betId).update({
        'participantNames': participantNames,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      
      print('Noms des participants mis à jour dans le pari'); // Debug
    } catch (e) {
      print('Erreur lors de la mise à jour des noms: $e'); // Debug
    }
  }

  // Rejoindre un pari par code de jointure avec ajout automatique à l'historique
  Future<String> joinBetByCodeWithHistory(String joinCode) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Valider le format du code
      if (!isValidJoinCode(joinCode)) {
        throw Exception('Le code doit contenir exactement 6 chiffres');
      }

      print('Tentative de rejoindre le pari avec le code: $joinCode'); // Debug

      // Trouver le pari par son code de jointure
      final betId = await findBetIdByJoinCode(joinCode);
      if (betId == null) {
        throw Exception('Aucun pari trouvé avec ce code');
      }

      print('Pari trouvé avec ID: $betId'); // Debug

      // Rejoindre le pari via la méthode existante
      await joinBet(betId);

      print('Participation au pari réussie via code'); // Debug
      
      // Retourner l'ID du pari pour permettre l'ajout à l'historique côté UI
      return betId;
    } catch (e) {
      print('Erreur joinBetByCodeWithHistory: $e'); // Debug
      throw Exception('Erreur lors de la participation: $e');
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
          .where('nom', isLessThanOrEqualTo: '$searchTerm\uf8ff')
          .get();

      return nameResults.docs;
    } catch (e) {
      throw Exception('Erreur lors de la recherche: $e');
    }
  }

  // ========== MÉTHODES POUR GESTION DES MISES ==========

  // Obtenir tous les paris avec des mises définies
  Stream<QuerySnapshot> getAllBetsWithMises() {
    return _firestore
        .collection('bets')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  // Ajouter une mise à un pari
  Future<void> addMiseToBet(String betId, String miseText) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      if (miseText.trim().isEmpty) {
        throw Exception('La mise ne peut pas être vide');
      }

      // Récupérer le pari actuel
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      if (!betDoc.exists) {
        throw Exception('Pari non trouvé');
      }

      final betData = betDoc.data() as Map<String, dynamic>;
      
      // Récupérer les mises existantes ou créer un tableau vide
      List<Map<String, dynamic>> mises = [];
      if (betData['mise'] != null) {
        mises = List<Map<String, dynamic>>.from(betData['mise']);
      }

      // Vérifier si la mise n'existe pas déjà
      bool miseExists = mises.any((m) => 
        m['text']?.toString().toLowerCase().trim() == miseText.trim().toLowerCase());
      if (miseExists) {
        throw Exception('Cette mise existe déjà');
      }

      // Ajouter la nouvelle mise
      mises.add({
        'text': miseText.trim(),
        'createdBy': currentUser!.uid,
        'createdByName': currentUser!.displayName ?? 'Utilisateur',
        'createdAt': DateTime.now().toIso8601String(),
      });

      // Mettre à jour le pari (directement, sans vérification de créateur pour les mises)
      await _firestore.collection('bets').doc(betId).update({
        'mise': mises,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      print('Mise ajoutée avec succès'); // Debug
    } catch (e) {
      throw Exception('Erreur lors de l\'ajout de la mise: $e');
    }
  }

  // Mettre à jour toutes les mises d'un pari
  Future<void> updateBetMises(String betId, List<Map<String, dynamic>> mises) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Vérifier que l'utilisateur peut modifier ce pari
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      if (!betDoc.exists) {
        throw Exception('Pari non trouvé');
      }

      // Préparer les mises avec les métadonnées
      List<Map<String, dynamic>> formattedMises = mises.map((mise) {
        return {
          'text': mise['text']?.toString().trim() ?? '',
          'createdBy': currentUser!.uid,
          'createdByName': currentUser!.displayName ?? 'Utilisateur',
          'createdAt': DateTime.now().toIso8601String(),
        };
      }).where((mise) => (mise['text']?.isNotEmpty ?? false)).toList();

      // Mettre à jour le pari
      await _firestore.collection('bets').doc(betId).update({
        'mise': formattedMises,
        'misesDefinedAt': DateTime.now().toIso8601String(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      print('Mises mises à jour avec succès'); // Debug
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour des mises: $e');
    }
  }

  // Obtenir les mises d'un pari spécifique
  Future<List<Map<String, dynamic>>> getBetMises(String betId) async {
    try {
      final betDoc = await getBetById(betId);
      final data = betDoc.data() as Map<String, dynamic>;
      
      if (data['mise'] != null) {
        return List<Map<String, dynamic>>.from(data['mise']);
      }
      return [];
    } catch (e) {
      throw Exception('Erreur lors de la récupération des mises: $e');
    }
  }

  // Vérifier si l'utilisateur peut modifier un pari
  Future<bool> canUserModifyBet(String betId) async {
    try {
      if (currentUser == null) return false;

      final betDoc = await _firestore.collection('bets').doc(betId).get();
      if (!betDoc.exists) return false;

      final betData = betDoc.data() as Map<String, dynamic>;
      return betData['creatorUid'] == currentUser!.uid;
    } catch (e) {
      print('Erreur lors de la vérification des permissions: $e');
      return false;
    }
  }

  // ========== MÉTHODES POUR RECHERCHE PAR CODE ==========

  // Chercher un pari par son code de jointure
  Future<String?> findBetIdByJoinCode(String joinCode) async {
    try {
      if (joinCode.trim().isEmpty) {
        return null;
      }

      print('Recherche par code de jointure: $joinCode'); // Debug

      final querySnapshot = await _firestore
          .collection('bets')
          .where('joinCode', isEqualTo: joinCode.trim())
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        final betId = querySnapshot.docs.first.id;
        print('Pari trouvé avec ID: $betId'); // Debug
        return betId;
      }

      print('Aucun pari trouvé avec ce code'); // Debug
      return null;
    } catch (e) {
      print('Erreur lors de la recherche par code: $e'); // Debug
      throw Exception('Erreur lors de la recherche du pari: $e');
    }
  }

  // Méthode utilitaire pour valider un code de jointure
  bool isValidJoinCode(String code) {
    return RegExp(r'^\d{6}$').hasMatch(code.trim());
  }

  // Méthode pour obtenir tous les paris d'un utilisateur (en tant que créateur ou participant)
  Future<List<DocumentSnapshot>> getUserParticipatedBets(String uid) async {
    try {
      // Récupérer les paris créés par l'utilisateur
      final createdBets = await _firestore
          .collection('bets')
          .where('creatorUid', isEqualTo: uid)
          .get();

      // Récupérer les paris où l'utilisateur est participant
      final participatedBets = await _firestore
          .collection('bets')
          .where('participants', arrayContains: uid)
          .get();

      // Combiner les résultats en évitant les doublons
      Set<String> betIds = {};
      List<DocumentSnapshot> allBets = [];

      for (var doc in createdBets.docs) {
        if (!betIds.contains(doc.id)) {
          betIds.add(doc.id);
          allBets.add(doc);
        }
      }

      for (var doc in participatedBets.docs) {
        if (!betIds.contains(doc.id)) {
          betIds.add(doc.id);
          allBets.add(doc);
        }
      }

      return allBets;
    } catch (e) {
      throw Exception('Erreur lors de la récupération des paris utilisateur: $e');
    }
  }

  // Vérifier si un utilisateur participe à un pari
  Future<bool> isUserParticipating(String betId, String uid) async {
    try {
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      
      if (!betDoc.exists) {
        return false;
      }

      final data = betDoc.data() as Map<String, dynamic>;
      
      // Vérifier si c'est le créateur
      if (data['creatorUid'] == uid) {
        return true;
      }

      // Vérifier si c'est dans la liste des participants
      final participants = List<String>.from(data['participants'] ?? []);
      return participants.contains(uid);
    } catch (e) {
      print('Erreur lors de la vérification de participation: $e');
      return false;
    }
  }

  // Obtenir le nombre de participants d'un pari
  Future<int> getBetParticipantCount(String betId) async {
    try {
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      
      if (!betDoc.exists) {
        return 0;
      }

      final data = betDoc.data() as Map<String, dynamic>;
      final participants = List<String>.from(data['participants'] ?? []);
      
      // +1 pour le créateur
      return participants.length + 1;
    } catch (e) {
      print('Erreur lors du comptage des participants: $e');
      return 0;
    }
  }

  // ========== MÉTHODES POUR GESTION DES CHOIX UTILISATEUR ==========

  // Mettre à jour les choix de mises d'un utilisateur spécifique
  Future<void> updateUserMiseChoices(String betId, List<String> userChoices) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      final currentUserId = currentUser!.uid;
      print('Mise à jour des choix pour utilisateur: $currentUserId'); // Debug

      // Vérifier que le pari existe et que l'utilisateur y participe
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      if (!betDoc.exists) {
        throw Exception('Pari non trouvé');
      }

      final betData = betDoc.data() as Map<String, dynamic>;
      
      // Vérifier que l'utilisateur est soit créateur soit participant
      final participants = List<String>.from(betData['participants'] ?? []);
      final isCreator = betData['creatorUid'] == currentUserId;
      final isParticipant = participants.contains(currentUserId);
      
      if (!isCreator && !isParticipant) {
        throw Exception('Vous devez participer au pari pour faire des choix');
      }

      // Récupérer les choix utilisateur actuels
      Map<String, dynamic> userMiseChoices = {};
      if (betData['userMiseChoices'] != null) {
        userMiseChoices = Map<String, dynamic>.from(betData['userMiseChoices']);
      }

      // Mettre à jour les choix de l'utilisateur actuel
      userMiseChoices[currentUserId] = userChoices;

      // Mettre à jour Firebase (sans restriction de créateur)
      await _firestore.collection('bets').doc(betId).update({
        'userMiseChoices': userMiseChoices,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      print('Choix utilisateur mis à jour avec succès'); // Debug
    } catch (e) {
      print('Erreur updateUserMiseChoices: $e'); // Debug
      throw Exception('Erreur lors de la mise à jour des choix: $e');
    }
  }

  // Ajouter une mise aux choix d'un utilisateur
  Future<void> addMiseToUserChoices(String betId, String mise) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      final currentUserId = currentUser!.uid;
      print('Ajout de mise aux choix: $mise pour $currentUserId'); // Debug

      // Récupérer les choix actuels de l'utilisateur
      final userChoices = await getUserMiseChoices(betId);
      
      // Ajouter la nouvelle mise si elle n'existe pas déjà
      if (!userChoices.contains(mise)) {
        userChoices.add(mise);
        await updateUserMiseChoices(betId, userChoices);
      }

      print('Mise ajoutée aux choix avec succès'); // Debug
    } catch (e) {
      print('Erreur addMiseToUserChoices: $e'); // Debug
      throw Exception('Erreur lors de l\'ajout aux choix: $e');
    }
  }

  // Supprimer une mise des choix d'un utilisateur
  Future<void> removeMiseFromUserChoices(String betId, String mise) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      final currentUserId = currentUser!.uid;
      print('Suppression de mise des choix: $mise pour $currentUserId'); // Debug

      // Récupérer les choix actuels de l'utilisateur
      final userChoices = await getUserMiseChoices(betId);
      
      // Supprimer la mise
      userChoices.remove(mise);
      await updateUserMiseChoices(betId, userChoices);

      print('Mise supprimée des choix avec succès'); // Debug
    } catch (e) {
      print('Erreur removeMiseFromUserChoices: $e'); // Debug
      throw Exception('Erreur lors de la suppression des choix: $e');
    }
  }

  // Obtenir les choix de mises de l'utilisateur actuel
  Future<List<String>> getUserMiseChoices(String betId) async {
    try {
      if (currentUser == null) {
        return [];
      }

      final currentUserId = currentUser!.uid;
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      
      if (!betDoc.exists) {
        return [];
      }

      final data = betDoc.data() as Map<String, dynamic>;
      
      if (data['userMiseChoices'] != null) {
        final userChoices = Map<String, dynamic>.from(data['userMiseChoices']);
        if (userChoices[currentUserId] != null) {
          return List<String>.from(userChoices[currentUserId]);
        }
      }
      
      return [];
    } catch (e) {
      print('Erreur getUserMiseChoices: $e'); // Debug
      return [];
    }
  }

  // Obtenir tous les choix de mises de tous les utilisateurs
  Future<Map<String, List<String>>> getAllUserMiseChoices(String betId) async {
    try {
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      
      if (!betDoc.exists) {
        return {};
      }

      final data = betDoc.data() as Map<String, dynamic>;
      
      if (data['userMiseChoices'] != null) {
        final userChoices = Map<String, dynamic>.from(data['userMiseChoices']);
        return userChoices.map((key, value) => 
          MapEntry(key, List<String>.from(value)));
      }
      
      return {};
    } catch (e) {
      print('Erreur getAllUserMiseChoices: $e'); // Debug
      return {};
    }
  }

  // Vérifier si un utilisateur a fait ses choix de mises
  Future<bool> hasUserMadeChoices(String betId, [String? userId]) async {
    try {
      final targetUserId = userId ?? currentUser?.uid;
      if (targetUserId == null) {
        return false;
      }

      final userChoices = await getUserMiseChoices(betId);
      return userChoices.isNotEmpty;
    } catch (e) {
      print('Erreur hasUserMadeChoices: $e'); // Debug
      return false;
    }
  }

  // ========== MÉTHODES POUR GESTION DES MONTANTS ==========

  // Mettre à jour les montants des mises d'un utilisateur
  Future<void> updateUserMiseAmounts(String betId, Map<String, double> miseAmounts) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      final currentUserId = currentUser!.uid;
      print('Mise à jour des montants pour utilisateur: $currentUserId'); // Debug

      // Vérifier que le pari existe et que l'utilisateur y participe
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      if (!betDoc.exists) {
        throw Exception('Pari non trouvé');
      }

      final betData = betDoc.data() as Map<String, dynamic>;
      
      // Vérifier que l'utilisateur est soit créateur soit participant
      final participants = List<String>.from(betData['participants'] ?? []);
      final isCreator = betData['creatorUid'] == currentUserId;
      final isParticipant = participants.contains(currentUserId);
      
      if (!isCreator && !isParticipant) {
        throw Exception('Vous devez participer au pari pour faire des mises');
      }

      // Récupérer les montants utilisateur actuels
      Map<String, dynamic> userMiseAmounts = {};
      if (betData['userMiseAmounts'] != null) {
        userMiseAmounts = Map<String, dynamic>.from(betData['userMiseAmounts']);
      }

      // Convertir les montants en Map<String, dynamic> pour Firebase
      Map<String, dynamic> amountsForFirebase = {};
      miseAmounts.forEach((mise, amount) {
        amountsForFirebase[mise] = amount;
      });

      // Mettre à jour les montants de l'utilisateur actuel
      userMiseAmounts[currentUserId] = amountsForFirebase;

      // Calculer le total pour l'utilisateur
      double userTotal = miseAmounts.values.fold(0.0, (sum, amount) => sum + amount);

      // Mettre à jour Firebase
      await _firestore.collection('bets').doc(betId).update({
        'userMiseAmounts': userMiseAmounts,
        'userTotals.$currentUserId': userTotal, // Stocker le total par utilisateur
        'updatedAt': FieldValue.serverTimestamp(),
      });

      print('Montants utilisateur mis à jour avec succès'); // Debug
    } catch (e) {
      print('Erreur updateUserMiseAmounts: $e'); // Debug
      throw Exception('Erreur lors de la mise à jour des montants: $e');
    }
  }

  // Obtenir les montants des mises de l'utilisateur actuel
  Future<Map<String, double>> getUserMiseAmounts(String betId) async {
    try {
      if (currentUser == null) {
        return {};
      }

      final currentUserId = currentUser!.uid;
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      
      if (!betDoc.exists) {
        return {};
      }

      final data = betDoc.data() as Map<String, dynamic>;
      
      if (data['userMiseAmounts'] != null) {
        final userAmounts = Map<String, dynamic>.from(data['userMiseAmounts']);
        if (userAmounts[currentUserId] != null) {
          final amounts = Map<String, dynamic>.from(userAmounts[currentUserId]);
          return amounts.map((key, value) => MapEntry(key, (value as num).toDouble()));
        }
      }
      
      return {};
    } catch (e) {
      print('Erreur getUserMiseAmounts: $e'); // Debug
      return {};
    }
  }

  // Obtenir le total des mises d'un utilisateur
  Future<double> getUserTotalAmount(String betId, [String? userId]) async {
    try {
      final targetUserId = userId ?? currentUser?.uid;
      if (targetUserId == null) {
        return 0.0;
      }

      final betDoc = await _firestore.collection('bets').doc(betId).get();
      
      if (!betDoc.exists) {
        return 0.0;
      }

      final data = betDoc.data() as Map<String, dynamic>;
      
      if (data['userTotals'] != null) {
        final userTotals = Map<String, dynamic>.from(data['userTotals']);
        if (userTotals[targetUserId] != null) {
          return (userTotals[targetUserId] as num).toDouble();
        }
      }
      
      return 0.0;
    } catch (e) {
      print('Erreur getUserTotalAmount: $e'); // Debug
      return 0.0;
    }
  }

  // Obtenir tous les montants de tous les utilisateurs pour un pari
  Future<Map<String, Map<String, double>>> getAllUserMiseAmounts(String betId) async {
    try {
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      
      if (!betDoc.exists) {
        return {};
      }

      final data = betDoc.data() as Map<String, dynamic>;
      
      if (data['userMiseAmounts'] != null) {
        final allUserAmounts = Map<String, dynamic>.from(data['userMiseAmounts']);
        
        Map<String, Map<String, double>> result = {};
        allUserAmounts.forEach((userId, amounts) {
          if (amounts is Map<String, dynamic>) {
            result[userId] = amounts.map((mise, amount) => 
              MapEntry(mise, (amount as num).toDouble()));
          }
        });
        
        return result;
      }
      
      return {};
    } catch (e) {
      print('Erreur getAllUserMiseAmounts: $e'); // Debug
      return {};
    }
  }

  // ========== MÉTHODES POUR GESTION DES UTILISATEURS ==========

  // Obtenir le nom d'un utilisateur par son UID
  Future<String> getUserNameByUid(String uid) async {
    try {
      final userDoc = await _firestore.collection('users').doc(uid).get();
      
      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        return userData['name'] ?? userData['displayName'] ?? 'Utilisateur';
      }
      return 'Utilisateur';
    } catch (e) {
      print('Erreur getUserNameByUid: $e'); // Debug
      return 'Utilisateur';
    }
  }

  // Obtenir les noms de plusieurs utilisateurs
  Future<Map<String, String>> getUserNamesByUids(List<String> uids) async {
    Map<String, String> userNames = {};
    
    try {
      for (String uid in uids) {
        final userName = await getUserNameByUid(uid);
        userNames[uid] = userName;
      }
      return userNames;
    } catch (e) {
      print('Erreur getUserNamesByUids: $e'); // Debug
      return userNames;
    }
  }

  // ========== MÉTHODES POUR GESTION DES CODES DE JOINTURE ==========

  // Générer un code de jointure à 6 chiffres unique
  Future<String> generateUniqueJoinCode() async {
    String joinCode;
    bool isUnique = false;
    int attempts = 0;
    const maxAttempts = 100;

    do {
      // Générer un code à 6 chiffres
      joinCode = (100000 + (999999 - 100000) * math.Random().nextDouble()).floor().toString();
      
      // Vérifier l'unicité
      final existingBet = await findBetIdByJoinCode(joinCode);
      isUnique = existingBet == null;
      attempts++;
      
      if (attempts >= maxAttempts) {
        throw Exception('Impossible de générer un code unique après $maxAttempts tentatives');
      }
    } while (!isUnique);

    return joinCode;
  }

  // Mettre à jour le code de jointure d'un pari
  Future<void> updateBetJoinCode(String betId, String joinCode) async {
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
        throw Exception('Seul le créateur peut modifier le code de jointure');
      }

      // Vérifier que le code est valide
      if (!isValidJoinCode(joinCode)) {
        throw Exception('Le code de jointure doit contenir exactement 6 chiffres');
      }

      // Vérifier l'unicité du code
      final existingBetId = await findBetIdByJoinCode(joinCode);
      if (existingBetId != null && existingBetId != betId) {
        throw Exception('Ce code de jointure est déjà utilisé');
      }

      // Mettre à jour le code
      await _firestore.collection('bets').doc(betId).update({
        'joinCode': joinCode,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      print('Code de jointure mis à jour avec succès'); // Debug
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour du code: $e');
    }
  }

  // Rejoindre un pari par code de jointure
  Future<void> joinBetByCode(String joinCode) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Valider le format du code
      if (!isValidJoinCode(joinCode)) {
        throw Exception('Le code doit contenir exactement 6 chiffres');
      }

      print('Tentative de rejoindre le pari avec le code: $joinCode'); // Debug

      // Trouver le pari par son code de jointure
      final betId = await findBetIdByJoinCode(joinCode);
      if (betId == null) {
        throw Exception('Aucun pari trouvé avec ce code');
      }

      print('Pari trouvé avec ID: $betId'); // Debug

      // Rejoindre le pari via la méthode existante
      await joinBet(betId);

      print('Participation au pari réussie via code'); // Debug
    } catch (e) {
      print('Erreur joinBetByCode: $e'); // Debug
      throw Exception('Erreur lors de la participation: $e');
    }
  }

  // Ajoutez ces méthodes dans votre BetService pour améliorer la synchronisation

  // NOUVELLE MÉTHODE: Obtenir les données complètes d'un pari avec gestion d'erreur
  Future<Map<String, dynamic>?> getBetDataSafe(String betId) async {
    try {
      final betDoc = await _firestore.collection('bets').doc(betId).get();
      if (betDoc.exists) {
        return betDoc.data() as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      print('Erreur getBetDataSafe pour $betId: $e');
      return null;
    }
  }

  // NOUVELLE MÉTHODE: Vérifier les changements de statut pour plusieurs paris
  Future<Map<String, String>> checkBetStatusChanges(List<String> betIds) async {
    Map<String, String> statusMap = {};
    
    try {
      // Récupérer tous les paris en parallèle
      List<Future<DocumentSnapshot>> futures = betIds.map((betId) => 
        _firestore.collection('bets').doc(betId).get()
      ).toList();
      
      List<DocumentSnapshot> docs = await Future.wait(futures);
      
      for (int i = 0; i < docs.length; i++) {
        final doc = docs[i];
        final betId = betIds[i];
        
        if (doc.exists) {
          final data = doc.data() as Map<String, dynamic>;
          statusMap[betId] = data['status'] ?? 'active';
        } else {
          statusMap[betId] = 'deleted'; // Le pari n'existe plus
        }
      }
      
      return statusMap;
    } catch (e) {
      print('Erreur checkBetStatusChanges: $e');
      return statusMap;
    }
  }

  // NOUVELLE MÉTHODE: Obtenir les paris avec leurs métadonnées complètes
  Future<List<Map<String, dynamic>>> getUserParticipatedBetsWithMetadata(String uid) async {
    try {
      final userBets = await getUserParticipatedBets(uid);
      List<Map<String, dynamic>> betsWithMetadata = [];
      
      for (var betDoc in userBets) {
        final betData = betDoc.data() as Map<String, dynamic>;
        final isCreator = betData['creatorUid'] == uid;
        
        // Ajouter les métadonnées
        final betWithMetadata = Map<String, dynamic>.from(betData);
        betWithMetadata['betId'] = betDoc.id;
        betWithMetadata['role'] = isCreator ? 'creator' : 'participant';
        betWithMetadata['isCreator'] = isCreator;
        
        betsWithMetadata.add(betWithMetadata);
      }
      
      return betsWithMetadata;
    } catch (e) {
      print('Erreur getUserParticipatedBetsWithMetadata: $e');
      return [];
    }
  }

  // NOUVELLE MÉTHODE: Synchroniser les noms des participants pour un pari
  Future<void> syncParticipantNames(String betId) async {
    try {
      await ensureParticipantNamesUpdated(betId);
      print('Noms des participants synchronisés pour le pari $betId');
    } catch (e) {
      print('Erreur lors de la synchronisation des noms pour $betId: $e');
    }
  }

  // NOUVELLE MÉTHODE: Mettre à jour un pari avec notification aux participants
  Future<void> updateBetWithSync(String betId, Map<String, dynamic> updates) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Mettre à jour le pari
      await updateBet(betId, updates);
      
      // Synchroniser les noms des participants
      await syncParticipantNames(betId);
      
      print('Pari $betId mis à jour et synchronisé');
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour synchronisée: $e');
    }
  }

  // NOUVELLE MÉTHODE: Rejoindre un pari avec synchronisation automatique
  Future<void> joinBetWithSync(String betId) async {
    try {
      if (currentUser == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Rejoindre le pari
      await joinBet(betId);
      
      // Synchroniser les noms des participants
      await syncParticipantNames(betId);
      
      print('Pari $betId rejoint et synchronisé');
    } catch (e) {
      throw Exception('Erreur lors de la participation synchronisée: $e');
    }
  }

Future<Map<String, int>> getUserBettingStats(String uid) async {
  try {
    final userBets = await getUserParticipatedBets(uid);
    
    int totalBets = 0;
    int wonBets = 0;
    int lostBets = 0;
    
    for (var betDoc in userBets) {
      final betData = betDoc.data() as Map<String, dynamic>;
      final status = betData['status'] ?? 'active';
      
      print('🔍 Traitement du pari: ${betData['nom'] ?? 'Sans nom'}, status: $status'); // DEBUG
      
      // Ne compter que les paris terminés (completed/closed)
      if (status == 'completed' || status == 'closed') {
        totalBets++;
        
        // Vérifier si l'utilisateur a gagné ou perdu
        final winners = betData['winners'] as List<dynamic>? ?? [];
        print('🏆 Winners: $winners'); // DEBUG
        
        // Gestion flexible des participants selon la structure
        dynamic participantsData = betData['participants'];
        bool userParticipated = false;
        
        if (participantsData is Map<String, dynamic>) {
          // Structure: participants = {userId: {...}}
          userParticipated = participantsData.containsKey(uid);
          print('📝 Participants (Map): ${participantsData.keys.toList()}'); // DEBUG
        } else if (participantsData is List<dynamic>) {
          // Structure: participants = [userId1, userId2, ...]
          userParticipated = participantsData.contains(uid);
          print('📝 Participants (List): $participantsData'); // DEBUG
        } else {
          print('⚠️ Structure participants inconnue: ${participantsData.runtimeType}'); // DEBUG
        }
        
        // Vérifier si l'utilisateur est dans les gagnants
        if (winners.contains(uid)) {
          wonBets++;
          print('✅ Utilisateur a GAGNÉ ce pari'); // DEBUG
        } else if (userParticipated) {
          // L'utilisateur a participé mais n'est pas dans les gagnants = perte
          lostBets++;
          print('❌ Utilisateur a PERDU ce pari'); // DEBUG
        } else {
          print('🤷 Utilisateur n\'a pas participé à ce pari'); // DEBUG
        }
      }
    }
    
    print('📊 Résultat final: totalBets=$totalBets, wonBets=$wonBets, lostBets=$lostBets'); // DEBUG
    
    return {
      'totalBets': totalBets,
      'wonBets': wonBets,
      'lostBets': lostBets,
    };
  } catch (e) {
    print('❌ Erreur getUserBettingStats: $e');
    print('❌ Stack trace: ${StackTrace.current}'); // DEBUG détaillé
    return {
      'totalBets': 0,
      'wonBets': 0,
      'lostBets': 0,
    };
  }
}

  // NOUVELLE MÉTHODE: Obtenir les statistiques en temps réel d'un utilisateur
  Future<Map<String, int>> getUserRealTimeStats(String uid) async {
    try {
      final userBets = await getUserParticipatedBets(uid);
      
      int active = 0;
      int ongoing = 0;
      int completed = 0;
      int cancelled = 0;
      
      for (var betDoc in userBets) {
        final betData = betDoc.data() as Map<String, dynamic>;
        final status = betData['status'] ?? 'active';
        
        switch (status) {
          case 'active':
            active++;
            break;
          case 'ongoing':
            ongoing++;
            break;
          case 'completed':
          case 'closed':
            completed++;
            break;
          case 'cancelled':
            cancelled++;
            break;
        }
      }
      
      return {
        'total': userBets.length,
        'active': active,
        'ongoing': ongoing,
        'completed': completed,
        'cancelled': cancelled,
      };
    } catch (e) {
      print('Erreur getUserRealTimeStats: $e');
      return {
        'total': 0,
        'active': 0,
        'ongoing': 0,
        'completed': 0,
        'cancelled': 0,
      };
    }
  }

  // Obtenir le code de jointure d'un pari
  Future<String> getBetJoinCode(String betId) async {
    try {
      final betDoc = await getBetById(betId);
      final betData = betDoc.data() as Map<String, dynamic>;
      
      return betData['joinCode']?.toString() ?? '';
    } catch (e) {
      print('Erreur getBetJoinCode: $e'); // Debug
      return '';
    }
  }
}


