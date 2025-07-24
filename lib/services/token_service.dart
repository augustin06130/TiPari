import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TokenService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Valeurs par défaut
  static const int DEFAULT_TOKENS = 5000; // Jetons de départ
  static const int AD_REWARD_TOKENS = 10; // Jetons par pub regardée
  static const int DAILY_LOGIN_TOKENS = 2; // Bonus quotidien
  static const int MAX_ADS_PER_DAY = 1000; // Limite d'annonces par jour

  User? get currentUser => _auth.currentUser;

  // Initialiser les tokens de l'utilisateur
  Future<void> _initializeUserTokens() async {
    try {
      if (currentUser == null) return;

      final userRef = _firestore.collection('users').doc(currentUser!.uid);
      
      // Vérifier d'abord si le document existe déjà
      final userDoc = await userRef.get();
      if (userDoc.exists) {
        print('Document utilisateur existe déjà');
        return;
      }

      await userRef.set({
        'tokens': DEFAULT_TOKENS,
        'tokenHistory': [{
          'amount': DEFAULT_TOKENS,
          'reason': 'Jetons de bienvenue',
          'timestamp': FieldValue.serverTimestamp(),
          'balanceAfter': DEFAULT_TOKENS,
          'type': 'credit',
        }],
        'lastAdWatch': FieldValue.serverTimestamp(),
        'adsWatchedToday': 0,
        'lastLoginDate': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'name': currentUser!.displayName ?? 'Utilisateur',
        'email': currentUser!.email ?? '',
      });

      print('✅ Jetons initialisés: $DEFAULT_TOKENS');
    } catch (e) {
      print('❌ Erreur lors de l\'initialisation des jetons: $e');
    }
  }

  // Récupérer le solde de l'utilisateur
  Future<int> getUserTokenBalance() async {
    try {
      if (currentUser == null) return 0;

      final userDoc = await _firestore
          .collection('users')
          .doc(currentUser!.uid)
          .get();

      if (!userDoc.exists) {
        await _initializeUserTokens();
        return DEFAULT_TOKENS;
      }

      final tokens = userDoc.data()?['tokens'] ?? 0;
      print('💰 Solde récupéré: $tokens jetons');
      return tokens;
    } catch (e) {
      print('❌ Erreur lors de la récupération des jetons: $e');
      return 0;
    }
  }

  // Déduire des jetons (pour parier)
Future<bool> deductTokens(int amount, String reason) async {
  try {
    if (currentUser == null) {
      print('❌ Aucun utilisateur connecté pour deductTokens');
      return false;
    }

    if (amount <= 0) {
      print('❌ Montant invalide: $amount');
      return false;
    }

    print('💸 Tentative de déduction de $amount jetons pour: $reason');

    final userRef = _firestore.collection('users').doc(currentUser!.uid);

    // UTILISER TRANSACTION FIRESTORE pour éviter les conflits de concurrence
    return await _firestore.runTransaction<bool>((transaction) async {
      final userDoc = await transaction.get(userRef);
      
      if (!userDoc.exists) {
        print('❌ Document utilisateur inexistant');
        return false;
      }

      final data = userDoc.data() as Map<String, dynamic>;
      final currentTokens = (data['tokens'] as num?)?.toInt() ?? 0;
      
      if (currentTokens < amount) {
        print('❌ Solde insuffisant: $currentTokens < $amount');
        return false;
      }

      final newBalance = currentTokens - amount;
      final now = DateTime.now();
      final timestamp = Timestamp.fromDate(now);

      // Historique de la transaction
      final tokenHistory = List<Map<String, dynamic>>.from(
        data['tokenHistory'] ?? []
      );
      
      tokenHistory.add({
        'amount': -amount,
        'reason': reason,
        'timestamp': timestamp,
        'balanceAfter': newBalance,
        'type': 'debit',
        'transactionId': '${currentUser!.uid}_${now.millisecondsSinceEpoch}', // ID unique
      });

      // Garder seulement les 100 dernières transactions
      if (tokenHistory.length > 100) {
        tokenHistory.removeRange(0, tokenHistory.length - 100);
      }

      // MISE À JOUR ATOMIQUE
      transaction.update(userRef, {
        'tokens': newBalance,
        'tokenHistory': tokenHistory,
        'lastTokenUpdate': timestamp,
        'lastDeduction': {
          'amount': amount,
          'reason': reason,
          'timestamp': timestamp,
        },
      });

      print('✅ Jetons déduits avec succès: -$amount ($reason) - Nouveau solde: $newBalance');
      return true;
    });
  } catch (e) {
    print('❌ Erreur lors de la déduction de jetons: $e');
    print('❌ Stack trace: ${StackTrace.current}');
    return false;
  }
}
  // Vérifier si l'utilisateur peut regarder une pub
  Future<bool> canWatchAd() async {
    try {
      if (currentUser == null) return false;

      final userDoc = await _firestore
          .collection('users')
          .doc(currentUser!.uid)
          .get();

      if (!userDoc.exists) return true;

      final data = userDoc.data()!;
      final adsWatchedToday = data['adsWatchedToday'] ?? 0;
      final lastAdWatch = data['lastAdWatch'] as Timestamp?;

      // Vérifier la limite quotidienne
      if (adsWatchedToday >= MAX_ADS_PER_DAY) {
        print('❌ Limite quotidienne atteinte: $adsWatchedToday/$MAX_ADS_PER_DAY');
        return false;
      }

      // Vérifier le délai entre les pubs (30 secondes)
      if (lastAdWatch != null) {
        final timeSinceLastAd = DateTime.now().difference(lastAdWatch.toDate());
        if (timeSinceLastAd.inSeconds < 30) {
          print('❌ Délai d\'attente: ${30 - timeSinceLastAd.inSeconds}s restantes');
          return false;
        }
      }

      print('✅ L\'utilisateur peut regarder une pub');
      return true;
    } catch (e) {
      print('❌ Erreur lors de la vérification des pubs: $e');
      return false;
    }
  }

 // Méthode recordAdWatched CORRIGÉE - sans FieldValue.serverTimestamp() dans la transaction
  Future<bool> recordAdWatched() async {
    try {
      if (currentUser == null) {
        print('❌ Aucun utilisateur connecté pour recordAdWatched');
        return false;
      }

      print('🎬 Enregistrement de la pub regardée ET ajout des tokens...');

      final userRef = _firestore.collection('users').doc(currentUser!.uid);
      final now = DateTime.now();
      final timestamp = Timestamp.fromDate(now); // Utiliser Timestamp.fromDate au lieu de FieldValue.serverTimestamp()

      // UNE SEULE TRANSACTION pour tout faire
      return await _firestore.runTransaction<bool>((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (!userDoc.exists) {
          // Si le document n'existe pas, on l'initialise avec tout
          final initialData = {
            'tokens': DEFAULT_TOKENS + AD_REWARD_TOKENS,
            'tokenHistory': [
              {
                'amount': DEFAULT_TOKENS,
                'reason': 'Jetons de bienvenue',
                'timestamp': timestamp,
                'balanceAfter': DEFAULT_TOKENS,
                'type': 'credit',
              },
              {
                'amount': AD_REWARD_TOKENS,
                'reason': 'Publicité regardée',
                'timestamp': timestamp,
                'balanceAfter': DEFAULT_TOKENS + AD_REWARD_TOKENS,
                'type': 'credit',
              }
            ],
            'lastAdWatch': timestamp,
            'adsWatchedToday': 1,
            'lastLoginDate': timestamp,
            'createdAt': timestamp,
            'name': currentUser!.displayName ?? 'Utilisateur',
            'email': currentUser!.email ?? '',
            'lastTokenUpdate': timestamp,
          };
          
          transaction.set(userRef, initialData);
          print('📝 Nouveau document créé avec bonus pub: ${DEFAULT_TOKENS + AD_REWARD_TOKENS} jetons');
          return true;
        }

        // Document existe - mettre à jour
        final data = userDoc.data()!;
        final currentTokens = data['tokens'] ?? 0;
        final lastAdWatch = data['lastAdWatch'] as Timestamp?;
        final adsWatchedToday = data['adsWatchedToday'] ?? 0;
        final tokenHistory = List<Map<String, dynamic>>.from(
          data['tokenHistory'] ?? []
        );

        // Réinitialiser le compteur si c'est un nouveau jour
        int newAdsCount = adsWatchedToday;
        if (lastAdWatch != null) {
          final lastAdDate = lastAdWatch.toDate();
          if (!_isSameDay(lastAdDate, now)) {
            newAdsCount = 0;
          }
        }

        newAdsCount++;
        final newBalance = currentTokens + AD_REWARD_TOKENS;

        // Ajouter la transaction à l'historique
        tokenHistory.add({
          'amount': AD_REWARD_TOKENS,
          'reason': 'Publicité regardée',
          'timestamp': timestamp,
          'balanceAfter': newBalance,
          'type': 'credit',
        });

        // Garder seulement les 50 dernières transactions
        if (tokenHistory.length > 50) {
          tokenHistory.removeRange(0, tokenHistory.length - 50);
        }

        // Mettre à jour TOUT en une fois
        transaction.update(userRef, {
          'tokens': newBalance,
          'tokenHistory': tokenHistory,
          'lastAdWatch': timestamp,
          'adsWatchedToday': newAdsCount,
          'lastTokenUpdate': timestamp,
        });

        print('✅ TOUT mis à jour en une transaction:');
        print('   - Jetons: $currentTokens → $newBalance (+${AD_REWARD_TOKENS})');
        print('   - Pubs regardées: ${adsWatchedToday} → $newAdsCount');
        
        return true;
      });

    } catch (e) {
      print('❌ Erreur lors de recordAdWatched: $e');
      print('❌ Stack trace: ${StackTrace.current}');
      return false;
    }
  }

 Future<bool> addTokens(int amount, String reason) async {
  try {
    if (currentUser == null) {
      print('❌ Aucun utilisateur connecté');
      return false;
    }

    if (amount <= 0) {
      print('❌ Montant invalide: $amount');
      return false;
    }

    print('🎯 Tentative d\'ajout de $amount jetons pour: $reason');

    final userRef = _firestore.collection('users').doc(currentUser!.uid);

    return await _firestore.runTransaction<bool>((transaction) async {
      final userDoc = await transaction.get(userRef);
      
      int currentTokens = 0;
      List<Map<String, dynamic>> tokenHistory = [];
      
      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        currentTokens = (userData['tokens'] as num?)?.toInt() ?? 0;
        tokenHistory = List<Map<String, dynamic>>.from(
          userData['tokenHistory'] ?? []
        );
        print('✅ Document utilisateur trouvé. Solde actuel: $currentTokens');
      } else {
        print('⚠️ Document utilisateur n\'existe pas, création en cours...');
        currentTokens = DEFAULT_TOKENS;
      }

      final newBalance = currentTokens + amount;
      final now = DateTime.now();
      final timestamp = Timestamp.fromDate(now);
      
      print('💰 Nouveau solde calculé: $newBalance');

      // Ajouter la transaction à l'historique
      tokenHistory.add({
        'amount': amount,
        'reason': reason,
        'timestamp': timestamp,
        'balanceAfter': newBalance,
        'type': 'credit',
        'transactionId': '${currentUser!.uid}_${now.millisecondsSinceEpoch}',
      });

      // Garder seulement les 100 dernières transactions
      if (tokenHistory.length > 100) {
        tokenHistory.removeRange(0, tokenHistory.length - 100);
      }

      // Préparer les données à sauvegarder
      final dataToSave = {
        'tokens': newBalance,
        'tokenHistory': tokenHistory,
        'lastTokenUpdate': timestamp,
        'lastAddition': {
          'amount': amount,
          'reason': reason,
          'timestamp': timestamp,
        },
      };

      // Si le document n'existe pas, ajouter les champs d'initialisation
      if (!userDoc.exists) {
        dataToSave.addAll({
          'lastAdWatch': timestamp,
          'adsWatchedToday': 0,
          'lastLoginDate': timestamp,
          'createdAt': timestamp,
          'name': currentUser!.displayName ?? 'Utilisateur',
          'email': currentUser!.email ?? '',
        });
        
        transaction.set(userRef, dataToSave);
        print('📝 Document créé avec succès');
      } else {
        transaction.update(userRef, dataToSave);
        print('🔄 Document mis à jour avec succès');
      }

      print('✅ Jetons ajoutés avec succès: +$amount ($reason) - Nouveau solde: $newBalance');
      return true;
    });

  } catch (e) {
    print('❌ Erreur lors de l\'ajout de jetons: $e');
    print('❌ Stack trace: ${StackTrace.current}');
    return false;
  }
}
  // Bonus de connexion quotidienne
  Future<bool> claimDailyLoginBonus() async {
    try {
      if (currentUser == null) return false;

      final userRef = _firestore.collection('users').doc(currentUser!.uid);
      final now = DateTime.now();

      return await _firestore.runTransaction<bool>((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (!userDoc.exists) {
          await _initializeUserTokens();
          return true;
        }

        final lastLoginDate = userDoc.data()?['lastLoginDate'] as Timestamp?;
        
        // Vérifier si le bonus a déjà été réclamé aujourd'hui
        if (lastLoginDate != null) {
          if (_isSameDay(lastLoginDate.toDate(), now)) {
            return false; // Déjà réclamé aujourd'hui
          }
        }

        transaction.update(userRef, {
          'lastLoginDate': FieldValue.serverTimestamp(),
        });

        return true;
      });
    } catch (e) {
      print('❌ Erreur lors du bonus quotidien: $e');
      return false;
    }
  }

  // Obtenir l'historique des transactions
  Future<List<Map<String, dynamic>>> getTokenHistory() async {
    try {
      if (currentUser == null) return [];

      final userDoc = await _firestore
          .collection('users')
          .doc(currentUser!.uid)
          .get();

      if (!userDoc.exists) return [];

      final history = List<Map<String, dynamic>>.from(
        userDoc.data()?['tokenHistory'] ?? []
      );

      // Trier par date (plus récent en premier)
      history.sort((a, b) {
        final timestampA = a['timestamp'] as Timestamp?;
        final timestampB = b['timestamp'] as Timestamp?;
        if (timestampA == null || timestampB == null) return 0;
        return timestampB.compareTo(timestampA);
      });

      return history;
    } catch (e) {
      print('❌ Erreur lors de la récupération de l\'historique: $e');
      return [];
    }
  }

  // Obtenir les statistiques des jetons
  Future<Map<String, dynamic>> getTokenStats() async {
    try {
      if (currentUser == null) return {};

      final userDoc = await _firestore
          .collection('users')
          .doc(currentUser!.uid)
          .get();

      if (!userDoc.exists) {
        return {
          'currentBalance': 0,
          'adsWatchedToday': 0,
          'remainingAds': MAX_ADS_PER_DAY,
          'maxAdsPerDay': MAX_ADS_PER_DAY,
          'adRewardTokens': AD_REWARD_TOKENS,
          'canWatchAd': true,
        };
      }

      final data = userDoc.data()!;
      final adsWatchedToday = data['adsWatchedToday'] ?? 0;
      final remainingAds = MAX_ADS_PER_DAY - adsWatchedToday;
      final canWatch = await canWatchAd();

      return {
        'currentBalance': data['tokens'] ?? 0,
        'adsWatchedToday': adsWatchedToday,
        'remainingAds': remainingAds > 0 ? remainingAds : 0,
        'maxAdsPerDay': MAX_ADS_PER_DAY,
        'adRewardTokens': AD_REWARD_TOKENS,
        'canWatchAd': canWatch,
      };
    } catch (e) {
      print('❌ Erreur lors de la récupération des stats: $e');
      return {};
    }
  }

  // Utilitaires
  bool _isSameDay(DateTime date1, DateTime date2) {
    return date1.year == date2.year &&
           date1.month == date2.month &&
           date1.day == date2.day;
  }

  // Vérifier si un utilisateur a assez de jetons pour un pari
  Future<bool> hasEnoughTokensForBet(int requiredTokens) async {
    final balance = await getUserTokenBalance();
    return balance >= requiredTokens;
  }

  // Stream pour écouter les changements de jetons en temps réel
  Stream<int> watchTokenBalance() {
    if (currentUser == null) {
      return Stream.value(0);
    }

    return _firestore
        .collection('users')
        .doc(currentUser!.uid)
        .snapshots()
        .map((doc) => doc.data()?['tokens'] ?? 0);
  }

  // ✅ NOUVELLE FONCTION À AJOUTER DANS TokenService
  // Rembourser des jetons à n'importe quel utilisateur (pas seulement l'utilisateur actuel)
  Future<bool> refundTokensToUser(String userId, int amount, String reason) async {
    try {
      if (currentUser == null) {
        print('❌ Aucun utilisateur connecté pour effectuer le remboursement');
        return false;
      }

      print('💰 Tentative de remboursement de $amount jetons à $userId pour: $reason');

      // Si c'est l'utilisateur actuel, utiliser la méthode normale
      if (userId == currentUser!.uid) {
        print('🔄 Remboursement pour l\'utilisateur actuel, utilisation d\'addTokens');
        return await addTokens(amount, reason);
      }

      // Pour les autres utilisateurs, ajouter directement à leur document
      final userRef = _firestore.collection('users').doc(userId);
      final timestamp = Timestamp.fromDate(DateTime.now());
      
      return await _firestore.runTransaction<bool>((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (!userDoc.exists) {
          print('⚠️ Document utilisateur $userId n\'existe pas, création avec remboursement...');
          
          // Créer le document utilisateur avec le remboursement comme premier crédit
          final initialData = {
            'tokens': amount,
            'tokenHistory': [
              {
                'amount': amount,
                'reason': reason,
                'timestamp': timestamp,
                'balanceAfter': amount,
                'type': 'refund',
                'refundedBy': currentUser!.uid,
              }
            ],
            'lastAdWatch': timestamp,
            'adsWatchedToday': 0,
            'lastLoginDate': timestamp,
            'createdAt': timestamp,
            'lastTokenUpdate': timestamp,
            'name': 'Utilisateur', // Nom par défaut
            'email': '',
          };
          
          transaction.set(userRef, initialData);
          print('✅ Document créé avec remboursement: $amount jetons pour $userId');
          return true;
        } else {
          // Document existe - ajouter le remboursement
          final data = userDoc.data() as Map<String, dynamic>;
          final currentTokens = data['tokens'] ?? 0;
          final newBalance = currentTokens + amount;
          
          final tokenHistory = List<Map<String, dynamic>>.from(
            data['tokenHistory'] ?? []
          );
          
          // Ajouter la transaction de remboursement
          tokenHistory.add({
            'amount': amount,
            'reason': reason,
            'timestamp': timestamp,
            'balanceAfter': newBalance,
            'type': 'refund',
            'refundedBy': currentUser!.uid,
          });
          
          // Garder seulement les 50 dernières transactions
          if (tokenHistory.length > 50) {
            tokenHistory.removeRange(0, tokenHistory.length - 50);
          }
          
          transaction.update(userRef, {
            'tokens': newBalance,
            'tokenHistory': tokenHistory,
            'lastTokenUpdate': timestamp,
          });
          
          print('✅ Remboursement effectué: +$amount jetons à $userId (${currentTokens} → $newBalance)');
          return true;
        }
      });
      
    } catch (e) {
      print('❌ Erreur lors du remboursement pour $userId: $e');
      print('❌ Stack trace: ${StackTrace.current}');
      return false;
    }
  }

  // ✅ FONCTION BONUS : Rembourser plusieurs utilisateurs en une seule fois
  Future<Map<String, bool>> refundTokensToMultipleUsers(
    Map<String, int> userAmounts, 
    String reason
  ) async {
    final results = <String, bool>{};
    
    print('💰 Remboursement en lot pour ${userAmounts.length} utilisateurs');
    
    for (final entry in userAmounts.entries) {
      final userId = entry.key;
      final amount = entry.value;
      
      if (amount > 0) {
        try {
          final success = await refundTokensToUser(userId, amount, reason);
          results[userId] = success;
          
          if (success) {
            print('✅ Remboursement réussi: $amount jetons à $userId');
          } else {
            print('❌ Échec remboursement: $amount jetons à $userId');
          }
          
          // Petite pause pour éviter de surcharger Firestore
          await Future.delayed(const Duration(milliseconds: 100));
        } catch (e) {
          print('❌ Erreur remboursement $userId: $e');
          results[userId] = false;
        }
      } else {
        results[userId] = true; // Pas besoin de rembourser 0 jeton
      }
    }
    
    final successCount = results.values.where((success) => success).length;
    print('📊 Remboursement terminé: $successCount/${userAmounts.length} réussis');
    
    return results;
  }

  // ✅ FONCTION BONUS : Vérifier le solde d'un autre utilisateur
  Future<int> getUserTokenBalanceById(String userId) async {
    try {
      if (userId.isEmpty) return 0;
      
      final userDoc = await _firestore
          .collection('users')
          .doc(userId)
          .get();

      if (!userDoc.exists) {
        print('⚠️ Utilisateur $userId n\'existe pas');
        return 0;
      }

      final tokens = userDoc.data()?['tokens'] ?? 0;
      print('💰 Solde de $userId: $tokens jetons');
      return tokens;
    } catch (e) {
      print('❌ Erreur lors de la récupération du solde pour $userId: $e');
      return 0;
    }
  }

  // ✅ FONCTION BONUS : Obtenir les statistiques de remboursement
  Future<Map<String, dynamic>> getRefundStats() async {
    try {
      if (currentUser == null) return {};

      final userDoc = await _firestore
          .collection('users')
          .doc(currentUser!.uid)
          .get();

      if (!userDoc.exists) return {};

      final tokenHistory = List<Map<String, dynamic>>.from(
        userDoc.data()?['tokenHistory'] ?? []
      );

      // Calculer les statistiques de remboursement
      int totalRefunds = 0;
      int refundCount = 0;
      int totalRefundsGiven = 0;
      int refundsGivenCount = 0;

      for (final transaction in tokenHistory) {
        if (transaction['type'] == 'refund') {
          final amount = transaction['amount'] ?? 0;
          if (amount > 0) {
            totalRefunds += amount as int;
            refundCount++;
          }
        }
        
        // Compter les remboursements donnés par cet utilisateur
        if (transaction['refundedBy'] == currentUser!.uid && 
            transaction['type'] == 'refund') {
          final amount = transaction['amount'] ?? 0;
          if (amount > 0) {
            totalRefundsGiven += amount as int;
            refundsGivenCount++;
          }
        }
      }

      return {
        'totalRefundsReceived': totalRefunds,
        'refundCountReceived': refundCount,
        'totalRefundsGiven': totalRefundsGiven,
        'refundCountGiven': refundsGivenCount,
      };
    } catch (e) {
      print('❌ Erreur lors du calcul des stats de remboursement: $e');
      return {};
    }
  }

  Future<Map<String, dynamic>> verifyAndFixTokenBalance() async {
    try {
      if (currentUser == null) {
        return {'success': false, 'error': 'Utilisateur non connecté'};
      }

      final userRef = _firestore.collection('users').doc(currentUser!.uid);
      
      return await _firestore.runTransaction<Map<String, dynamic>>((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (!userDoc.exists) {
          return {'success': false, 'error': 'Document utilisateur inexistant'};
        }

        final data = userDoc.data() as Map<String, dynamic>;
        final currentBalance = (data['tokens'] as num?)?.toInt() ?? 0;
        final tokenHistory = List<Map<String, dynamic>>.from(data['tokenHistory'] ?? []);
        
        // Recalculer le solde depuis l'historique
        int calculatedBalance = DEFAULT_TOKENS; // Jetons de départ
        
        for (var transaction in tokenHistory) {
          final amount = (transaction['amount'] as num?)?.toInt() ?? 0;
          final type = transaction['type']?.toString() ?? '';
          
          // Ne pas compter les jetons de bienvenue deux fois
          if (transaction['reason']?.toString().contains('Jetons de bienvenue') == true) {
            continue;
          }
          
          calculatedBalance += amount; // amount est déjà négatif pour les débits
        }
        
        // Si il y a une incohérence, corriger
        if (currentBalance != calculatedBalance) {
          print('⚠️ Incohérence détectée: $currentBalance vs $calculatedBalance calculé');
          
          transaction.update(userRef, {
            'tokens': calculatedBalance,
            'lastTokenUpdate': FieldValue.serverTimestamp(),
            'balanceFixed': {
              'oldBalance': currentBalance,
              'newBalance': calculatedBalance,
              'fixedAt': FieldValue.serverTimestamp(),
            },
          });
          
          return {
            'success': true,
            'fixed': true,
            'oldBalance': currentBalance,
            'newBalance': calculatedBalance,
          };
        }
        
        return {
          'success': true,
          'fixed': false,
          'balance': currentBalance,
        };
      });
      
    } catch (e) {
      print('❌ Erreur vérification solde: $e');
      return {'success': false, 'error': e.toString()};
    }
  }
}