import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/bet_service.dart';
import '../../services/auth_service.dart';

class BetTrackingScreen extends StatefulWidget {
  const BetTrackingScreen({Key? key}) : super(key: key);

  @override
  State<BetTrackingScreen> createState() => _BetTrackingScreenState();
}

class _BetTrackingScreenState extends State<BetTrackingScreen> {
  final BetService _betService = BetService();
  final AuthService _authService = AuthService();
  
  late String betId;
  bool isLoading = true;
  String? errorMessage;
  Map<String, dynamic>? betData;
  Map<String, String> userNames = {};
  String currencySymbol = '€';
  bool isCreator = false;
  String? currentUserId;
  
  // Données des mises et montants
  Map<String, Map<String, double>> allUserAmounts = {};
  Map<String, double> userTotals = {};
  List<Map<String, dynamic>> availableMises = [];
  
  // Sélection des mises gagnantes
  Set<String> selectedWinningMises = {};
  bool isSelectingWinners = false;
  
  // Calculs de balance
  Map<String, Map<String, double>> balanceCalculations = {};
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_initialized) {
      final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;

      if (args == null || args['betId'] == null) {
        setState(() {
          errorMessage = 'Aucun ID de pari fourni.';
          isLoading = false;
        });
      } else {
        betId = args['betId'];
        _initialized = true;
        currentUserId = _betService.currentUser?.uid;
        _loadBetData();
      }
    }
  }

  Future<void> _loadBetData() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      // Charger les données du pari
      final bet = await _betService.getBetById(betId);
      betData = bet.data() as Map<String, dynamic>;

      // Vérifier si l'utilisateur est le créateur
      isCreator = betData!['creatorUid'] == currentUserId;

      // Récupérer la devise
      if (betData!['deviseInfo'] != null && betData!['deviseInfo'] is Map) {
        currencySymbol = betData!['deviseInfo']['symbol'] ?? '€';
      }

      // IMPORTANT: Forcer la mise à jour des noms AVANT de charger le reste
      await _betService.forceUpdateParticipantNames(betId);

      // Charger toutes les données nécessaires
      await Future.wait([
        _loadUserAmounts(),
        _loadAvailableMises(),
        _loadUserNames(),
      ]);

      setState(() {
        isLoading = false;
      });

    } catch (e) {
      setState(() {
        errorMessage = 'Erreur lors du chargement: $e';
        isLoading = false;
      });
    }
  }

  Future<void> _loadUserAmounts() async {
    allUserAmounts = await _betService.getAllUserMiseAmounts(betId);
    _calculateUserTotals();
  }

  Future<void> _loadAvailableMises() async {
    availableMises = await _betService.getBetMises(betId);
  }

  Future<void> _loadUserNames() async {
    try {
      Set<String> userIds = {};
      
      // Ajouter le créateur
      if (betData!['creatorUid'] != null) {
        userIds.add(betData!['creatorUid']);
      }
      
      // Ajouter tous les participants
      final participants = List<String>.from(betData!['participants'] ?? []);
      userIds.addAll(participants);
      
      // Ajouter les utilisateurs présents dans allUserAmounts
      userIds.addAll(allUserAmounts.keys);
      
      print('IDs utilisateurs à récupérer: $userIds');
      
      Map<String, String> loadedUserNames = {};
      
      if (userIds.isNotEmpty) {
        // Méthode 1: Récupérer depuis participantNames du pari (priorité)
        if (betData!['participantNames'] != null) {
          final participantNames = Map<String, dynamic>.from(betData!['participantNames']);
          participantNames.forEach((uid, name) {
            if (name != null && name.toString().isNotEmpty && userIds.contains(uid)) {
              loadedUserNames[uid] = name.toString();
            }
          });
        }
        
        // Méthode 2: Pour les noms manquants, récupérer depuis Firestore
        for (String uid in userIds) {
          if (!loadedUserNames.containsKey(uid) || 
              loadedUserNames[uid] == null || 
              loadedUserNames[uid]!.isEmpty ||
              loadedUserNames[uid] == 'Utilisateur') {
            try {
              final userDoc = await FirebaseFirestore.instance
                  .collection('users')
                  .doc(uid)
                  .get();
              
              if (userDoc.exists) {
                final userData = userDoc.data();
                String displayName = '';
                
                // Essayer displayName en premier
                if (userData?['displayName'] != null && userData!['displayName'].toString().isNotEmpty) {
                  displayName = userData['displayName'].toString();
                }
                // Sinon essayer name
                else if (userData?['name'] != null && userData!['name'].toString().isNotEmpty) {
                  displayName = userData['name'].toString();
                }
                // Sinon utiliser l'email
                else if (userData?['email'] != null && userData!['email'].toString().isNotEmpty) {
                  final email = userData['email'].toString();
                  displayName = email.split('@')[0];
                }
                
                if (displayName.isNotEmpty) {
                  loadedUserNames[uid] = displayName;
                }
              }
            } catch (e) {
              print('Erreur lors de la récupération du nom pour $uid: $e');
            }
          }
        }
        
        // Méthode 3: Utiliser la méthode du BetService comme fallback final
        final missingIds = userIds.where((uid) => 
          !loadedUserNames.containsKey(uid) || 
          loadedUserNames[uid] == null || 
          loadedUserNames[uid]!.isEmpty ||
          loadedUserNames[uid] == 'Utilisateur'
        ).toList();
        
        if (missingIds.isNotEmpty) {
          final serviceNames = await _betService.getUserNamesByUidsOptimized(missingIds);
          serviceNames.forEach((uid, name) {
            if (name.isNotEmpty && name != 'Utilisateur') {
              loadedUserNames[uid] = name;
            }
          });
        }
        
        // Méthode 4: Pour l'utilisateur actuel, utiliser FirebaseAuth
        if (currentUserId != null && userIds.contains(currentUserId)) {
          final currentUser = FirebaseAuth.instance.currentUser;
          if (currentUser?.displayName != null && currentUser!.displayName!.isNotEmpty) {
            loadedUserNames[currentUserId!] = currentUser.displayName!;
          } else if (currentUser?.email != null && currentUser!.email!.isNotEmpty) {
            // Si pas de displayName, utiliser l'email
            loadedUserNames[currentUserId!] = currentUser.email!.split('@')[0];
          }
        }
        
        // Créer des noms par défaut pour les utilisateurs manquants
        for (String uid in userIds) {
          if (!loadedUserNames.containsKey(uid) || 
              loadedUserNames[uid] == null || 
              loadedUserNames[uid]!.isEmpty || 
              loadedUserNames[uid] == 'Utilisateur') {
            // Utiliser les 8 premiers caractères de l'UID comme fallback
            loadedUserNames[uid] = 'User_${uid.substring(0, 8)}';
          }
        }
        
        print('Noms finaux récupérés: $loadedUserNames');
        
        setState(() {
          userNames = loadedUserNames;
        });
      }
    } catch (e) {
      print('Erreur lors du chargement des noms: $e');
      
      // En cas d'erreur, créer des noms par défaut
      Set<String> userIds = {};
      if (betData!['creatorUid'] != null) {
        userIds.add(betData!['creatorUid']);
      }
      final participants = List<String>.from(betData!['participants'] ?? []);
      userIds.addAll(participants);
      userIds.addAll(allUserAmounts.keys);
      
      Map<String, String> fallbackNames = {};
      for (String uid in userIds) {
        fallbackNames[uid] = 'User_${uid.substring(0, 8)}';
      }
      
      setState(() {
        userNames = fallbackNames;
      });
    }
  }

  // Nouvelle méthode pour rafraîchir les noms d'utilisateurs
  Future<void> _refreshUserNames() async {
    try {
      // Forcer la mise à jour dans le document du pari
      await _betService.forceUpdateParticipantNames(betId);
      
      // Recharger les données du pari
      final bet = await _betService.getBetById(betId);
      betData = bet.data() as Map<String, dynamic>;
      
      // Recharger les noms
      await _loadUserNames();
    } catch (e) {
      print('Erreur lors du rafraîchissement des noms: $e');
    }
  }

  // Obtenir le nom d'utilisateur avec gestion robuste
  String _getUserDisplayName(String userId) {
    // Vérifier d'abord dans userNames
    if (userNames.containsKey(userId) && 
        userNames[userId] != null && 
        userNames[userId]!.isNotEmpty &&
        userNames[userId] != 'Utilisateur') {
      return userNames[userId]!;
    }
    
    // Si c'est l'utilisateur actuel, essayer avec FirebaseAuth
    if (userId == currentUserId) {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser?.displayName != null && currentUser!.displayName!.isNotEmpty) {
        return currentUser.displayName!;
      } else if (currentUser?.email != null && currentUser!.email!.isNotEmpty) {
        return currentUser.email!.split('@')[0];
      }
    }
    
    // Vérifier dans participantNames du betData
    if (betData != null && betData!['participantNames'] != null) {
      final participantNames = Map<String, dynamic>.from(betData!['participantNames']);
      final name = participantNames[userId]?.toString();
      if (name != null && name.isNotEmpty && name != 'Utilisateur') {
        return name;
      }
    }
    
    // Fallback
    return 'User_${userId.substring(0, 8)}';
  }

  void _calculateUserTotals() {
    userTotals.clear();
    
    allUserAmounts.forEach((userId, amounts) {
      double total = amounts.values.fold(0.0, (sum, amount) => sum + amount);
      userTotals[userId] = total;
    });
  }

  // Calculer les balances entre utilisateurs
  Map<String, Map<String, double>> _calculateBalances() {
    if (selectedWinningMises.isEmpty) return {};

    Map<String, Map<String, double>> balances = {};
    
    // Initialiser les balances
    for (String userId in allUserAmounts.keys) {
      balances[userId] = {};
      for (String otherUserId in allUserAmounts.keys) {
        if (userId != otherUserId) {
          balances[userId]![otherUserId] = 0.0;
        }
      }
    }

    // Pour chaque mise gagnante
    for (String winningMise in selectedWinningMises) {
      Map<String, double> winnersAmounts = {};
      Map<String, double> losersAmounts = {};
      
      // Identifier les gagnants et perdants pour cette mise
      allUserAmounts.forEach((userId, userMises) {
        if (userMises.containsKey(winningMise)) {
          winnersAmounts[userId] = userMises[winningMise]!;
        } else {
          // Calculer le montant total misé par cet utilisateur sur d'autres mises
          double totalOtherBets = userMises.values.fold(0.0, (sum, amount) => sum + amount);
          if (totalOtherBets > 0) {
            losersAmounts[userId] = totalOtherBets;
          }
        }
      });

      // Calculer la redistribution pour cette mise
      double totalWinningsPool = losersAmounts.values.fold(0.0, (sum, amount) => sum + amount);
      double totalWinnersStake = winnersAmounts.values.fold(0.0, (sum, amount) => sum + amount);

      if (totalWinnersStake > 0 && totalWinningsPool > 0) {
        // Chaque gagnant récupère sa mise + une part proportionnelle des pertes
        winnersAmounts.forEach((winnerId, winnerStake) {
          double proportionalShare = (winnerStake / totalWinnersStake) * totalWinningsPool;
          
          // Répartir les pertes de chaque perdant vers ce gagnant
          losersAmounts.forEach((loserId, loserAmount) {
            double amountToTransfer = (proportionalShare / totalWinningsPool) * loserAmount;
            balances[loserId]![winnerId] = (balances[loserId]![winnerId] ?? 0.0) + amountToTransfer;
          });
        });
      }
    }

    return balances;
  }

  // Simplifier les balances (A doit 10 à B, B doit 5 à A = A doit 5 à B)
  Map<String, Map<String, double>> _simplifyBalances(Map<String, Map<String, double>> rawBalances) {
    Map<String, Map<String, double>> simplified = {};
    Set<String> processedPairs = {};
    
    for (String userId in rawBalances.keys) {
      simplified[userId] = {};
    }

    rawBalances.forEach((userId, debts) {
      debts.forEach((creditorId, amount) {
        if (amount > 0) {
          String pairKey = '${userId}_$creditorId';
          String reversePairKey = '${creditorId}_$userId';
          
          if (!processedPairs.contains(pairKey) && !processedPairs.contains(reversePairKey)) {
            // Vérifier s'il y a une dette inverse
            double reverseDebt = rawBalances[creditorId]?[userId] ?? 0.0;
            
            if (reverseDebt > 0) {
              // Simplifier: garder seulement la différence
              double netAmount = amount - reverseDebt;
              if (netAmount > 0) {
                simplified[userId]![creditorId] = netAmount;
              } else if (netAmount < 0) {
                simplified[creditorId]![userId] = -netAmount;
              }
              // Si netAmount == 0, aucune dette nette
            } else {
              simplified[userId]![creditorId] = amount;
            }
            
            processedPairs.add(pairKey);
            processedPairs.add(reversePairKey);
          }
        }
      });
    });

    return simplified;
  }

  Future<void> _closeBet() async {
    if (selectedWinningMises.isEmpty) {
      _showSnackBar('Veuillez sélectionner au moins une mise gagnante', isError: true);
      return;
    }

    // Confirmer la clôture
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        title: const Text('Clôturer le pari', style: TextStyle(color: Colors.white)),
        content: Text(
          'Êtes-vous sûr de vouloir clôturer ce pari ?\n\nMises gagnantes sélectionnées:\n${selectedWinningMises.join(", ")}\n\nCette action est irréversible.',
          style: const TextStyle(color: Color(0xFFCBD5E1)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler', style: TextStyle(color: Color(0xFF9CA3AF))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFF00FFAA)),
            child: const Text('Clôturer le pari'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      isLoading = true;
    });

    try {
      // Calculer les balances finales
      final rawBalances = _calculateBalances();
      final finalBalances = _simplifyBalances(rawBalances);

      // Mettre à jour le pari avec les résultats
      await _betService.updateBet(betId, {
        'status': 'completed',
        'completedAt': FieldValue.serverTimestamp(),
        'completedBy': currentUserId,
        'winningMises': selectedWinningMises.toList(),
        'finalBalances': finalBalances,
        'balanceCalculations': rawBalances, // Garder le détail des calculs
      });

      // Mettre à jour le statut dans l'historique de tous les participants
      await _updateBetStatusInAllHistories('completed');

      _showSnackBar('Pari clôturé avec succès !');
      
      // Naviguer vers l'écran des balances
      Navigator.pushReplacementNamed(
        context,
        '/bet_balance',
        arguments: {'betId': betId},
      );

    } catch (e) {
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _updateBetStatusInAllHistories(String newStatus) async {
    try {
      Set<String> allUserIds = {};
      
      if (betData!['creatorUid'] != null) {
        allUserIds.add(betData!['creatorUid']);
      }
      
      final participants = List<String>.from(betData!['participants'] ?? []);
      allUserIds.addAll(participants);

      for (String userId in allUserIds) {
        try {
          await _authService.updateBetStatusInHistory(userId, betId, newStatus);
        } catch (e) {
          print('Erreur mise à jour historique pour $userId: $e');
        }
      }
    } catch (e) {
      print('Erreur lors de la mise à jour des historiques: $e');
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Colors.red : const Color(0xFF10B981),
          duration: Duration(seconds: isError ? 4 : 2),
        ),
      );
    }
  }

  bool _isBetCompleted() {
    return betData?['status'] == 'completed';
  }

  @override
  Widget build(BuildContext context) {
    if (errorMessage != null) {
      return _buildErrorScreen();
    }

    if (isLoading && betData == null) {
      return _buildLoadingScreen();
    }

    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadBetData,
                color: const Color(0xFF10B981),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildBetInfoCard(),
                      const SizedBox(height: 16),
                      _buildParticipantsOverview(),
                      const SizedBox(height: 16),
                      _buildMisesSection(),
                      const SizedBox(height: 16),
                      if (!_isBetCompleted() && isCreator) ...[
                        _buildWinnerSelectionSection(),
                        const SizedBox(height: 16),
                      ],
                      if (selectedWinningMises.isNotEmpty || _isBetCompleted()) ...[
                        _buildBalanceCalculations(),
                        const SizedBox(height: 16),
                      ],
                      if (!_isBetCompleted() && isCreator && selectedWinningMises.isNotEmpty) ...[
                        _buildCloseButton(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Column(
              children: [
                RichText(
                  text: const TextSpan(
                    children: [
                      TextSpan(
                        text: 'Ti',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      TextSpan(
                        text: 'Pari',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  'Suivi du pari',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[400],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _refreshUserNames,
            tooltip: 'Rafraîchir les noms',
          ),
        ],
      ),
    );
  }

  Widget _buildBetInfoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isBetCompleted() 
              ? const Color(0xFF00FFAA)
              : Colors.orange,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  betData!['nom'] ?? 'Pari',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _isBetCompleted() 
                      ? const Color(0xFF00FFAA)
                      : Colors.orange,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _isBetCompleted() ? 'TERMINÉ' : 'EN COURS',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (betData!['description'] != null) ...[
            Text(
              betData!['description'],
              style: const TextStyle(
                fontSize: 14,
                color: Color(0xFFCBD5E1),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_isBetCompleted()) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF064E3B),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF00FFAA)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Mises gagnantes :',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF00FFAA),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    (betData!['winningMises'] as List?)?.join(', ') ?? 'Aucune',
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildParticipantsOverview() {
    final totalPot = userTotals.values.fold(0.0, (sum, amount) => sum + amount);
    final participantCount = allUserAmounts.length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF374151)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Vue d\'ensemble',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildStatItem('Participants', '$participantCount', Icons.people),
              ),
              Expanded(
                child: _buildStatItem('Pot total', '$currencySymbol${totalPot.toStringAsFixed(2)}', Icons.account_balance_wallet),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF374151),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Icon(icon, color: const Color(0xFF10B981), size: 20),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF9CA3AF),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMisesSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF374151)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Détail des mises par participant',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          ...allUserAmounts.entries.map((entry) {
            final userId = entry.key;
            final userMises = entry.value;
            final userName = _getUserDisplayName(userId);
            final userTotal = userTotals[userId] ?? 0.0;
            final isCurrentUser = userId == currentUserId;
            final isUserCreator = userId == betData!['creatorUid'];

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isCurrentUser 
                    ? const Color(0xFF065F46)
                    : const Color(0xFF374151),
                borderRadius: BorderRadius.circular(12),
                border: isCurrentUser 
                    ? Border.all(color: const Color(0xFF10B981), width: 2)
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: isUserCreator 
                            ? const Color(0xFF10B981) 
                            : const Color(0xFF6B7280),
                        child: Text(
                          userName[0].toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    userName,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: isCurrentUser 
                                          ? const Color(0xFF10B981)
                                          : Colors.white,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isUserCreator) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      'CRÉATEUR',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                                if (isCurrentUser) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF3B82F6),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      'VOUS',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              'Total: $currencySymbol${userTotal.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 14,
                                color: isCurrentUser 
                                    ? const Color(0xFF34D399)
                                    : const Color(0xFF9CA3AF),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (userMises.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Divider(color: Color(0xFF4B5563)),
                    const SizedBox(height: 8),
                    ...userMises.entries.map((miseEntry) {
                      final mise = miseEntry.key;
                      final amount = miseEntry.value;
                      final isWinningMise = selectedWinningMises.contains(mise) || 
                          (betData!['winningMises'] as List?)?.contains(mise) == true;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                        decoration: BoxDecoration(
                          color: isWinningMise 
                              ? const Color(0xFF064E3B)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                          border: isWinningMise 
                              ? Border.all(color: const Color(0xFF00FFAA), width: 1)
                              : null,
                        ),
                        child: Row(
                          children: [
                            if (isWinningMise)
                              const Icon(
                                Icons.emoji_events,
                                color: Color(0xFF00FFAA),
                                size: 16,
                              ),
                            if (isWinningMise) const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                mise,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isWinningMise 
                                      ? const Color(0xFF00FFAA)
                                      : (isCurrentUser 
                                          ? const Color(0xFF10B981)
                                          : const Color(0xFFCBD5E1)),
                                  fontWeight: isWinningMise ? FontWeight.bold : FontWeight.normal,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '$currencySymbol${amount.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isWinningMise 
                                    ? const Color(0xFF00FFAA)
                                    : (isCurrentUser 
                                        ? const Color(0xFF10B981)
                                        : Colors.white),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ],
                ],
              ),
            );
          }).toList(),
        ],
      ),
    );
  }

  Widget _buildWinnerSelectionSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.emoji_events, color: Colors.orange, size: 24),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Sélection des mises gagnantes',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              if (selectedWinningMises.isNotEmpty)
                TextButton(
                  onPressed: () {
                    setState(() {
                      selectedWinningMises.clear();
                    });
                  },
                  child: const Text(
                    'Effacer',
                    style: TextStyle(color: Color(0xFF9CA3AF)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Sélectionnez une ou plusieurs mises gagnantes pour clôturer le pari :',
            style: TextStyle(
              fontSize: 14,
              color: Color(0xFFCBD5E1),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: availableMises.map((mise) {
              final miseText = mise['text']?.toString() ?? '';
              final isSelected = selectedWinningMises.contains(miseText);

              return GestureDetector(
                onTap: () {
                  setState(() {
                    if (isSelected) {
                      selectedWinningMises.remove(miseText);
                    } else {
                      selectedWinningMises.add(miseText);
                    }
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected 
                        ? const Color(0xFF00FFAA)
                        : const Color(0xFF374151),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected 
                          ? const Color(0xFF00FFAA)
                          : const Color(0xFF6B7280),
                      width: 2,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isSelected)
                        const Icon(
                          Icons.check_circle,
                          color: Colors.white,
                          size: 16,
                        ),
                      if (isSelected) const SizedBox(width: 8),
                      Text(
                        miseText,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : const Color(0xFFCBD5E1),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          if (selectedWinningMises.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF064E3B),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF00FFAA)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: Color(0xFF00FFAA),
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${selectedWinningMises.length} mise(s) sélectionnée(s): ${selectedWinningMises.join(", ")}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF00FFAA),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBalanceCalculations() {
    final rawBalances = _calculateBalances();
    final finalBalances = _simplifyBalances(rawBalances);
    
    // Si le pari est terminé, utiliser les balances sauvegardées
    final Map<String, Map<String, double>> displayBalances = _isBetCompleted() 
        ? (betData!['finalBalances'] != null 
            ? Map<String, Map<String, double>>.from(
                (betData!['finalBalances'] as Map).map((key, value) => 
                  MapEntry(key, Map<String, double>.from(value))))
            : {})
        : finalBalances;

    if (displayBalances.isEmpty) return Container();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF00FFAA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calculate, color: Color(0xFF00FFAA), size: 24),
              const SizedBox(width: 12),
              Text(
                _isBetCompleted() ? 'Résultats finaux' : 'Calcul des balances',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Qui doit combien à qui :',
            style: TextStyle(
              fontSize: 14,
              color: Color(0xFFCBD5E1),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          ...displayBalances.entries.map((entry) {
            final debtorId = entry.key;
            final debts = entry.value;
            final debtorName = _getUserDisplayName(debtorId);

            if (debts.isEmpty) return Container();

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF374151),
                borderRadius: BorderRadius.circular(12),
                border: debtorId == currentUserId 
                    ? Border.all(color: const Color(0xFF3B82F6), width: 2)
                    : Border.all(color: const Color(0xFF6B7280)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: debtorId == currentUserId 
                            ? const Color(0xFF3B82F6)
                            : const Color(0xFF6B7280),
                        child: Text(
                          debtorName[0].toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                debtorName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: debtorId == currentUserId 
                                      ? const Color(0xFF3B82F6)
                                      : Colors.white,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (debtorId == currentUserId) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF3B82F6),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  'VOUS',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...debts.entries.map((debtEntry) {
                    final creditorId = debtEntry.key;
                    final amount = debtEntry.value;
                    final creditorName = _getUserDisplayName(creditorId);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1F2937),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.arrow_forward,
                            color: Color(0xFFEF4444),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'doit',
                            style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '$currencySymbol${amount.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'à',
                            style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              creditorName,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: creditorId == currentUserId 
                                    ? const Color(0xFF3B82F6)
                                    : const Color(0xFF00FFAA),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ],
              ),
            );
          }).toList(),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF064E3B),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  color: Color(0xFF00FFAA),
                  size: 20,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Les balances ont été simplifiées pour minimiser le nombre de transactions nécessaires.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF00FFAA),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCloseButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: isLoading ? null : _closeBet,
        icon: isLoading 
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : const Icon(Icons.flag, color: Colors.white),
        label: Text(
          isLoading ? 'Clôture en cours...' : 'Clôturer le pari',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF00FFAA),
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
            ),
            SizedBox(height: 16),
            Text(
              'Chargement du suivi...',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                color: Color(0xFFEF4444),
                size: 64,
              ),
              const SizedBox(height: 16),
              Text(
                errorMessage ?? 'Une erreur est survenue',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6B7280),
                    ),
                    child: const Text(
                      'Retour',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 16),
                  ElevatedButton(
                    onPressed: _loadBetData,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                    ),
                    child: const Text(
                      'Réessayer',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}