import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:ti_pari/services/bet_service.dart';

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
          'favoriteBets': [], // Liste des paris favoris
          'profilePictureUrl': null, // URL de la photo de profil
          'bio': '', // Biographie de l'utilisateur
          'historyBets': [], // Historique des paris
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
          'historyBets': [], // Ajouter historyBets pour les anciens utilisateurs
        });
        print('Document utilisateur créé lors de la connexion'); // Debug
      } else {
        // S'assurer que historyBets existe pour les anciens utilisateurs
        final data = userDoc.data();
        if (data != null && !data.containsKey('historyBets')) {
          await _firestore.collection('users').doc(user.uid).update({
            'historyBets': [],
          });
          print('Champ historyBets ajouté pour utilisateur existant'); // Debug
        }
      }
    } catch (e) {
      print('Erreur lors de la vérification du document utilisateur: $e'); // Debug
      // On ne lance pas d'erreur ici pour ne pas bloquer la connexion
    }
  }

  // Déconnexion
  Future<void> signOut() async {
    try {
      final user = _auth.currentUser;
      if (user != null && user.isAnonymous) {
        // Supprimer l'utilisateur anonyme pour permettre une nouvelle connexion anonyme
        await user.delete();
      }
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

  // ========== NOUVELLES MÉTHODES POUR HISTORIQUE DES PARIS ==========

  // Ajouter un pari à l'historique de l'utilisateur
  Future<void> addBetToHistory(String uid, String betId, Map<String, dynamic> betInfo) async {
    try {
      final userRef = _firestore.collection('users').doc(uid);
      
      await _firestore.runTransaction((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>;
          List<Map<String, dynamic>> historyBets = [];
          
          // Récupérer l'historique existant
          if (data['historyBets'] != null) {
            historyBets = List<Map<String, dynamic>>.from(data['historyBets']);
          }
          
          // Vérifier si le pari n'est pas déjà dans l'historique
          bool betExists = historyBets.any((bet) => bet['betId'] == betId);
          
          if (!betExists) {
            // Ajouter le nouveau pari avec les informations pertinentes
            Map<String, dynamic> historyEntry = {
              'betId': betId,
              'addedAt': DateTime.now().toIso8601String(),
              'participatedAt': DateTime.now().toIso8601String(),
              'role': 'participant', // ou 'creator' selon le contexte
              ...betInfo, // Inclure les infos du pari (nom, thème, etc.)
            };
            
            historyBets.add(historyEntry);
            
            // Limiter l'historique à 100 entrées pour éviter des documents trop volumineux
            if (historyBets.length > 100) {
              historyBets = historyBets.sublist(historyBets.length - 100);
            }
            
            transaction.update(userRef, {
              'historyBets': historyBets,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            
            print('Pari ajouté à l\'historique utilisateur'); // Debug
          } else {
            print('Pari déjà présent dans l\'historique'); // Debug
          }
        }
      });
    } catch (e) {
      print('Erreur lors de l\'ajout à l\'historique: $e'); // Debug
      throw Exception('Erreur lors de l\'ajout du pari à l\'historique: $e');
    }
  }

  // Obtenir l'historique des paris d'un utilisateur
  Future<List<Map<String, dynamic>>> getUserBetHistory(String uid) async {
    try {
      final userDoc = await _firestore.collection('users').doc(uid).get();
      
      if (userDoc.exists) {
        final data = userDoc.data() as Map<String, dynamic>;
        if (data['historyBets'] != null) {
          return List<Map<String, dynamic>>.from(data['historyBets']);
        }
      }
      
      return [];
    } catch (e) {
      throw Exception('Erreur lors de la récupération de l\'historique: $e');
    }
  }

  // Mettre à jour le statut d'un pari dans l'historique
  Future<void> updateBetStatusInHistory(String uid, String betId, String newStatus) async {
    try {
      final userRef = _firestore.collection('users').doc(uid);
      
      await _firestore.runTransaction((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>;
          
          if (data['historyBets'] != null) {
            List<Map<String, dynamic>> historyBets = List<Map<String, dynamic>>.from(data['historyBets']);
            
            // Trouver et mettre à jour le pari spécifique
            for (int i = 0; i < historyBets.length; i++) {
              if (historyBets[i]['betId'] == betId) {
                historyBets[i]['status'] = newStatus;
                historyBets[i]['statusUpdatedAt'] = DateTime.now().toIso8601String();
                break;
              }
            }
            
            transaction.update(userRef, {
              'historyBets': historyBets,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            
            print('Statut du pari mis à jour dans l\'historique'); // Debug
          }
        }
      });
    } catch (e) {
      throw Exception('Erreur lors de la mise à jour du statut: $e');
    }
  }

// Ajoutez ces méthodes dans votre AuthService pour la synchronisation

  // NOUVELLE MÉTHODE: Synchroniser l'historique avec les données réelles de Firestore
  Future<void> syncHistoryWithFirestore(String uid, BetService betService) async {
    try {
      print('Synchronisation de l\'historique avec Firestore pour $uid');
      
      // 1. Récupérer tous les paris actuels de l'utilisateur depuis Firestore
      final userBets = await betService.getUserParticipatedBetsWithMetadata(uid);
      
      // 2. Récupérer l'historique local actuel
      final currentHistory = await getUserBetHistory(uid);
      
      // 3. Créer une map pour un accès rapide
      Map<String, Map<String, dynamic>> historyMap = {};
      for (var item in currentHistory) {
        if (item['betId'] != null) {
          historyMap[item['betId']] = item;
        }
      }
      
      // 4. Parcourir tous les paris Firestore et créer l'historique synchronisé
      List<Map<String, dynamic>> synchronizedHistory = [];
      
      for (var betData in userBets) {
        final betId = betData['betId'];
        final firestoreStatus = betData['status'] ?? 'active';
        final role = betData['role'];
        final isCreator = betData['isCreator'] ?? false;
        
        Map<String, dynamic> historyItem;
        
        if (historyMap.containsKey(betId)) {
          // Élément existant - mettre à jour
          historyItem = Map<String, dynamic>.from(historyMap[betId]!);
          
          // Vérifier et mettre à jour les champs qui ont pu changer
          if (historyItem['status'] != firestoreStatus) {
            historyItem['status'] = firestoreStatus;
            historyItem['lastUpdated'] = DateTime.now().toIso8601String();
            historyItem['statusUpdatedAt'] = DateTime.now().toIso8601String();
          }
          
          // Mettre à jour d'autres champs
          historyItem['nom'] = betData['nom'] ?? historyItem['nom'] ?? 'Pari sans nom';
          historyItem['description'] = betData['description'] ?? historyItem['description'] ?? '';
          historyItem['theme'] = betData['theme'] ?? historyItem['theme'] ?? 'Sans thème';
          historyItem['role'] = role;
          historyItem['isCreator'] = isCreator;
          historyItem['joinCode'] = betData['joinCode'] ?? historyItem['joinCode'] ?? '';
          historyItem['creatorUid'] = betData['creatorUid'];
          
        } else {
          // Nouvel élément - créer
          historyItem = {
            'betId': betId,
            'nom': betData['nom'] ?? 'Pari sans nom',
            'description': betData['description'] ?? '',
            'theme': betData['theme'] ?? 'Sans thème',
            'status': firestoreStatus,
            'role': role,
            'isCreator': isCreator,
            'joinCode': betData['joinCode'] ?? '',
            'creatorUid': betData['creatorUid'],
            'addedAt': DateTime.now().toIso8601String(),
            'participatedAt': DateTime.now().toIso8601String(),
            'lastUpdated': DateTime.now().toIso8601String(),
          };
        }
        
        synchronizedHistory.add(historyItem);
      }
      
      // 5. Sauvegarder l'historique synchronisé
      await _saveSynchronizedHistory(uid, synchronizedHistory);
      
      print('Historique synchronisé avec ${synchronizedHistory.length} éléments');
      
    } catch (e) {
      print('Erreur lors de la synchronisation de l\'historique: $e');
      throw Exception('Erreur de synchronisation: $e');
    }
  }

  // MÉTHODE PRIVÉE: Sauvegarder l'historique synchronisé
  Future<void> _saveSynchronizedHistory(String uid, List<Map<String, dynamic>> history) async {
    try {
      await updateUserData(uid, {
        'historyBets': history,
        'lastHistorySync': FieldValue.serverTimestamp(),
        'historySyncVersion': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      print('Erreur lors de la sauvegarde de l\'historique synchronisé: $e');
      throw e;
    }
  }

  // NOUVELLE MÉTHODE: Vérifier si l'historique nécessite une synchronisation
  Future<bool> shouldSyncHistory(String uid) async {
    try {
      final userDoc = await _firestore.collection('users').doc(uid).get();
      
      if (!userDoc.exists) return true;
      
      final data = userDoc.data() as Map<String, dynamic>;
      final lastSync = data['lastHistorySync'];
      
      if (lastSync == null) return true;
      
      // Synchroniser si la dernière sync date de plus de 5 minutes
      if (lastSync is Timestamp) {
        final lastSyncTime = lastSync.toDate();
        final now = DateTime.now();
        final difference = now.difference(lastSyncTime);
        
        return difference.inMinutes > 5;
      }
      
      return true;
    } catch (e) {
      print('Erreur shouldSyncHistory: $e');
      return true; // En cas d'erreur, synchroniser par sécurité
    }
  }

  // NOUVELLE MÉTHODE: Mettre à jour le statut de plusieurs paris dans l'historique
  Future<void> updateMultipleBetStatusInHistory(String uid, Map<String, String> statusUpdates) async {
    try {
      if (statusUpdates.isEmpty) return;
      
      final userRef = _firestore.collection('users').doc(uid);
      
      await _firestore.runTransaction((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>;
          
          if (data['historyBets'] != null) {
            List<Map<String, dynamic>> historyBets = 
                List<Map<String, dynamic>>.from(data['historyBets']);
            
            bool hasChanges = false;
            
            // Mettre à jour tous les paris concernés
            for (int i = 0; i < historyBets.length; i++) {
              final betId = historyBets[i]['betId'];
              if (statusUpdates.containsKey(betId)) {
                final newStatus = statusUpdates[betId]!;
                if (historyBets[i]['status'] != newStatus) {
                  historyBets[i]['status'] = newStatus;
                  historyBets[i]['statusUpdatedAt'] = DateTime.now().toIso8601String();
                  historyBets[i]['lastUpdated'] = DateTime.now().toIso8601String();
                  hasChanges = true;
                }
              }
            }
            
            if (hasChanges) {
              transaction.update(userRef, {
                'historyBets': historyBets,
                'updatedAt': FieldValue.serverTimestamp(),
                'lastBatchStatusUpdate': FieldValue.serverTimestamp(),
              });
              
              print('${statusUpdates.length} statuts mis à jour dans l\'historique');
            }
          }
        }
      });
    } catch (e) {
      print('Erreur updateMultipleBetStatusInHistory: $e');
      throw Exception('Erreur lors de la mise à jour des statuts: $e');
    }
  }

  // NOUVELLE MÉTHODE: Nettoyer l'historique des paris supprimés
  Future<void> cleanupDeletedBetsFromHistory(String uid, List<String> existingBetIds) async {
    try {
      final userRef = _firestore.collection('users').doc(uid);
      
      await _firestore.runTransaction((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>;
          
          if (data['historyBets'] != null) {
            List<Map<String, dynamic>> historyBets = 
                List<Map<String, dynamic>>.from(data['historyBets']);
            
            // Filtrer pour garder seulement les paris qui existent encore
            final cleanedHistory = historyBets.where((item) {
              final betId = item['betId'];
              return betId != null && existingBetIds.contains(betId);
            }).toList();
            
            if (cleanedHistory.length != historyBets.length) {
              transaction.update(userRef, {
                'historyBets': cleanedHistory,
                'updatedAt': FieldValue.serverTimestamp(),
                'lastHistoryCleanup': FieldValue.serverTimestamp(),
              });
              
              final removedCount = historyBets.length - cleanedHistory.length;
              print('$removedCount paris supprimés nettoyés de l\'historique');
            }
          }
        }
      });
    } catch (e) {
      print('Erreur cleanupDeletedBetsFromHistory: $e');
    }
  }

  // Supprimer un pari de l'historique (si nécessaire)
  Future<void> removeBetFromHistory(String uid, String betId) async {
    try {
      final userRef = _firestore.collection('users').doc(uid);
      final betRef = _firestore.collection('bets').doc(betId);
      
      await _firestore.runTransaction((transaction) async {
        final userDoc = await transaction.get(userRef);
        
        if (userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>;
          
          if (data['historyBets'] != null) {
            List<Map<String, dynamic>> historyBets = List<Map<String, dynamic>>.from(data['historyBets']);
            
            // Supprimer le pari spécifique
            historyBets.removeWhere((bet) => bet['betId'] == betId);
            
            transaction.update(userRef, {
              'historyBets': historyBets,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            
            print('Pari supprimé de l\'historique'); // Debug
          }
        }
        transaction.delete(betRef);
      });
    } catch (e) {
      throw Exception('Erreur lors de la suppression de l\'historique: $e');
    }
  }


  // Future<void> removeUserFromBet(String uid, String betId) async {
  //   try {
  //     final betRef = _firestore.collection('bets').doc(betId);

  //     await _firestore.runTransaction((transaction) async {
  //       final betDoc = await transaction.get(betRef);

  //       if (!betDoc.exists) return;

  //       final data = betDoc.data() as Map<String, dynamic>;

  //       final updates = <String, dynamic>{};

  //       if (data['creatorUid'] == uid) {
  //         updates['creatorUid'] = null; // ou tu peux choisir de supprimer le pari entier
  //       }

  //       // Exemple : participants est une liste d'UIDs
  //       if (data['participants'] != null) {
  //         List<dynamic> participants = List.from(data['participants']);
  //         participants.remove(uid);
  //         updates['participants'] = participants;
  //       }

  //       if (data['participantNames'] != null) {
  //         List<dynamic> participantNames = List.from(data['participantNames']);
  //         participantNames.remove(uid);
  //         updates['participantNames'] = participantNames;
  //       }

  //       if (data['mise'] != null && data['mise'] is List) {
  //         List<Map<String, dynamic>> mises = List<Map<String, dynamic>>.from(data['mise']);

  //         // Supprime les mises créées par l'utilisateur
  //         mises.removeWhere((mise) => mise['createdBy'] == uid);

  //         transaction.update(betRef, {
  //           'mise': mises,
  //           'updatedAt': FieldValue.serverTimestamp(),
  //         });

  //         print('Toutes les mises créées par l\'utilisateur ont été supprimées.');
  //       }

  //       if (data['userMiseAmounts'] != null) {
  //         List<dynamic> userMiseAmounts = List.from(data['userMiseAmounts']);
  //         userMiseAmounts.remove(uid);
  //         updates['userMiseAmounts'] = userMiseAmounts;
  //       }

  //       if (data['userMiseChoices'] != null) {
  //         List<dynamic> userMiseChoices = List.from(data['userMiseChoices']);
  //         userMiseChoices.remove(uid);
  //         updates['userMiseChoices'] = userMiseChoices;
  //       }

  //       if (data['userTotals'] != null) {
  //         List<dynamic> userTotals = List.from(data['userTotals']);
  //         userTotals.remove(uid);
  //         updates['userTotals'] = userTotals;
  //       }

  //       // Marquer la mise à jour
  //       updates['updatedAt'] = FieldValue.serverTimestamp();

  //       // Appliquer la mise à jour
  //       transaction.update(betRef, updates);

  //       print('Utilisateur supprimé du pari');
  //     });
  //   } catch (e) {
  //     throw Exception('Erreur lors de la suppression de l\'utilisateur dans le pari: $e');
  //   }
  // }

}