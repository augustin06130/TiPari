import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/bet_service.dart';
import '../../services/auth_service.dart';

class BetTrackingScreen extends StatefulWidget {
  const BetTrackingScreen({super.key});

  @override
  State<BetTrackingScreen> createState() => _BetTrackingScreenState();
}

class _BetTrackingScreenState extends State<BetTrackingScreen> with SingleTickerProviderStateMixin {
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
  
  // Animation controller
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  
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
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );
  }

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
      final bet = await _betService.getBetById(betId);
      betData = bet.data() as Map<String, dynamic>;

      isCreator = betData!['creatorUid'] == currentUserId;

      if (betData!['deviseInfo'] != null && betData!['deviseInfo'] is Map) {
        currencySymbol = betData!['deviseInfo']['symbol'] ?? '€';
      }

      await _betService.forceUpdateParticipantNames(betId);

      await Future.wait([
        _loadUserAmounts(),
        _loadAvailableMises(),
        _loadUserNames(),
      ]);

      setState(() {
        isLoading = false;
      });
      
      _animationController.forward();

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
      
      if (betData!['creatorUid'] != null) {
        userIds.add(betData!['creatorUid']);
      }
      
      final participants = List<String>.from(betData!['participants'] ?? []);
      userIds.addAll(participants);
      userIds.addAll(allUserAmounts.keys);
      
      Map<String, String> loadedUserNames = {};
      
      if (userIds.isNotEmpty) {
        if (betData!['participantNames'] != null) {
          final participantNames = Map<String, dynamic>.from(betData!['participantNames']);
          participantNames.forEach((uid, name) {
            if (name != null && name.toString().isNotEmpty && userIds.contains(uid)) {
              loadedUserNames[uid] = name.toString();
            }
          });
        }
        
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
                
                if (userData?['displayName'] != null && userData!['displayName'].toString().isNotEmpty) {
                  displayName = userData['displayName'].toString();
                }
                else if (userData?['name'] != null && userData!['name'].toString().isNotEmpty) {
                  displayName = userData['name'].toString();
                }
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
        
        if (currentUserId != null && userIds.contains(currentUserId)) {
          final currentUser = FirebaseAuth.instance.currentUser;
          if (currentUser?.displayName != null && currentUser!.displayName!.isNotEmpty) {
            loadedUserNames[currentUserId!] = currentUser.displayName!;
          } else if (currentUser?.email != null && currentUser!.email!.isNotEmpty) {
            loadedUserNames[currentUserId!] = currentUser.email!.split('@')[0];
          }
        }
        
        for (String uid in userIds) {
          if (!loadedUserNames.containsKey(uid) || 
              loadedUserNames[uid] == null || 
              loadedUserNames[uid]!.isEmpty || 
              loadedUserNames[uid] == 'Utilisateur') {
            loadedUserNames[uid] = 'User_${uid.substring(0, 8)}';
          }
        }
        
        setState(() {
          userNames = loadedUserNames;
        });
      }
    } catch (e) {
      print('Erreur lors du chargement des noms: $e');
    }
  }

  // NOUVELLE MÉTHODE: Annuler le pari en cours
  Future<void> _cancelOngoingBet() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning, color: Colors.orange, size: 28),
            const SizedBox(width: 12),
            const Text('Annuler le pari en cours', style: TextStyle(color: Colors.white)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Êtes-vous sûr de vouloir annuler ce pari en cours ?',
              style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 16),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.orange, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Aucun gagnant ne sera désigné.',
                          style: const TextStyle(color: Colors.orange, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.account_balance_wallet, color: Colors.orange, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Les montants misés seront remboursés.',
                          style: const TextStyle(color: Colors.orange, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Non, continuer', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.orange),
            child: const Text('Oui, annuler'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      isLoading = true;
    });

    try {
      // Mettre à jour le statut du pari
      await _betService.updateBet(betId, {
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancelledBy': currentUserId,
        'cancelReason': 'Annulé pendant le pari en cours',
      });

      // Mettre à jour dans l'historique de tous les participants
      await _updateBetStatusInAllHistories('cancelled');
      
      _showSnackBar('Pari annulé avec succès.');
      
      // Retourner à l'écran d'accueil après un délai
      Future.delayed(const Duration(seconds: 2), () {
        Navigator.pushNamedAndRemoveUntil(
          context, 
          '/home', 
          (route) => false
        );
      });
      
    } catch (e) {
      _showSnackBar('Erreur lors de l\'annulation: $e', isError: true);
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _refreshUserNames() async {
    try {
      await _betService.forceUpdateParticipantNames(betId);
      final bet = await _betService.getBetById(betId);
      betData = bet.data() as Map<String, dynamic>;
      await _loadUserNames();
    } catch (e) {
      print('Erreur lors du rafraîchissement des noms: $e');
    }
  }

  String _getUserDisplayName(String userId) {
    if (userNames.containsKey(userId) && 
        userNames[userId] != null && 
        userNames[userId]!.isNotEmpty &&
        userNames[userId] != 'Utilisateur') {
      return userNames[userId]!;
    }
    
    if (userId == currentUserId) {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser?.displayName != null && currentUser!.displayName!.isNotEmpty) {
        return currentUser.displayName!;
      } else if (currentUser?.email != null && currentUser!.email!.isNotEmpty) {
        return currentUser.email!.split('@')[0];
      }
    }
    
    if (betData != null && betData!['participantNames'] != null) {
      final participantNames = Map<String, dynamic>.from(betData!['participantNames']);
      final name = participantNames[userId]?.toString();
      if (name != null && name.isNotEmpty && name != 'Utilisateur') {
        return name;
      }
    }
    
    return 'User_${userId.substring(0, 8)}';
  }

  void _calculateUserTotals() {
    userTotals.clear();
    
    allUserAmounts.forEach((userId, amounts) {
      double total = amounts.values.fold(0.0, (sum, amount) => sum + amount);
      userTotals[userId] = total;
    });
  }

  Map<String, Map<String, double>> _calculateBalances() {
    if (selectedWinningMises.isEmpty) return {};

    Map<String, Map<String, double>> balances = {};
    
    for (String userId in allUserAmounts.keys) {
      balances[userId] = {};
      for (String otherUserId in allUserAmounts.keys) {
        if (userId != otherUserId) {
          balances[userId]![otherUserId] = 0.0;
        }
      }
    }

    for (String winningMise in selectedWinningMises) {
      Map<String, double> winnersAmounts = {};
      Map<String, double> losersAmounts = {};
      
      allUserAmounts.forEach((userId, userMises) {
        if (userMises.containsKey(winningMise)) {
          winnersAmounts[userId] = userMises[winningMise]!;
        } else {
          double totalOtherBets = userMises.values.fold(0.0, (sum, amount) => sum + amount);
          if (totalOtherBets > 0) {
            losersAmounts[userId] = totalOtherBets;
          }
        }
      });

      double totalWinningsPool = losersAmounts.values.fold(0.0, (sum, amount) => sum + amount);
      double totalWinnersStake = winnersAmounts.values.fold(0.0, (sum, amount) => sum + amount);

      if (totalWinnersStake > 0 && totalWinningsPool > 0) {
        winnersAmounts.forEach((winnerId, winnerStake) {
          double proportionalShare = (winnerStake / totalWinnersStake) * totalWinningsPool;
          
          losersAmounts.forEach((loserId, loserAmount) {
            double amountToTransfer = (proportionalShare / totalWinningsPool) * loserAmount;
            balances[loserId]![winnerId] = (balances[loserId]![winnerId] ?? 0.0) + amountToTransfer;
          });
        });
      }
    }

    return balances;
  }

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
            double reverseDebt = rawBalances[creditorId]?[userId] ?? 0.0;
            
            if (reverseDebt > 0) {
              double netAmount = amount - reverseDebt;
              if (netAmount > 0) {
                simplified[userId]![creditorId] = netAmount;
              } else if (netAmount < 0) {
                simplified[creditorId]![userId] = -netAmount;
              }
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

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.flag, color: const Color(0xFF00FFAA), size: 28),
            const SizedBox(width: 12),
            const Text('Clôturer le pari', style: TextStyle(color: Colors.white)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Êtes-vous sûr de vouloir clôturer ce pari ?',
              style: const TextStyle(color: Color(0xFFCBD5E1)),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF00FFAA).withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.emoji_events, color: const Color(0xFF00FFAA), size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        'Mises gagnantes:',
                        style: TextStyle(
                          color: Color(0xFF00FFAA),
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ...selectedWinningMises.map((mise) => Padding(
                    padding: const EdgeInsets.only(left: 28, top: 2),
                    child: Text(
                      '• $mise',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  )),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Cette action est irréversible.',
              style: TextStyle(color: Colors.orange, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler', style: TextStyle(color: Color(0xFF9CA3AF))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00FFAA),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Clôturer', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      isLoading = true;
    });

    try {
      await _closeBetWithWinners();
    } catch (e) {
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _closeBetWithWinners() async {
    try {
      if (selectedWinningMises.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Veuillez sélectionner au moins une mise gagnante'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      final winners = <String>[];
      final losers = <String>[];

      for (final participantId in allUserAmounts.keys) {
        final userMises = allUserAmounts[participantId] ?? {};
        
        bool hasWinningMise = false;
        
        for (final selectedMise in selectedWinningMises) {
          if (userMises.containsKey(selectedMise) && (userMises[selectedMise] ?? 0) > 0) {
            hasWinningMise = true;
            break;
          }
        }
        
        if (hasWinningMise) {
          winners.add(participantId);
        } else {
          losers.add(participantId);
        }
      }

      final rawBalances = _calculateBalances();
      final finalBalances = _simplifyBalances(rawBalances);

      await FirebaseFirestore.instance
          .collection('bets')
          .doc(betId)
          .update({
        'status': 'completed',
        'winners': winners,
        'winningMises': selectedWinningMises.toList(),
        'closedAt': FieldValue.serverTimestamp(),
        'closedBy': FirebaseAuth.instance.currentUser?.uid,
        'finalBalances': finalBalances,
        'balanceCalculations': rawBalances,
      });

      final batch = FirebaseFirestore.instance.batch();
      
      for (final participantId in allUserAmounts.keys) {
        final userRef = FirebaseFirestore.instance
            .collection('users')
            .doc(participantId);
        
        if (winners.contains(participantId)) {
          batch.update(userRef, {
            'wonBets': FieldValue.increment(1),
            'totalBets': FieldValue.increment(1),
          });
        } else {
          batch.update(userRef, {
            'lostBets': FieldValue.increment(1),
            'totalBets': FieldValue.increment(1),
          });
        }
      }

      await batch.commit();
      await _updateBetStatusInAllHistories('completed');

      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pari clôturé avec succès! ${winners.length} gagnant(s), ${losers.length} perdant(s)',
          ),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pushReplacementNamed(
        context,
        '/bet_balance',
        arguments: {'betId': betId},
      );

    } catch (e) {
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      }
      
      print('Erreur lors de la clôture du pari: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erreur lors de la clôture du pari'),
          backgroundColor: Colors.red,
        ),
      );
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
          content: Row(
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.check_circle,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(message)),
            ],
          ),
          backgroundColor: isError ? Colors.red : const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Column(
            children: [
              _buildHeader(),
              if (isCreator && !_isBetCompleted()) _buildQuickActions(),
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
                        _buildParticipantsOverview(),
                        const SizedBox(height: 16),
                        _buildMisesSection(),
                        const SizedBox(height: 16),
                        if (!_isBetCompleted() && isCreator) ...[
                          _buildWinnerSelectionSection(),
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

  // NOUVEAU: Actions rapides pour le créateur
  Widget _buildQuickActions() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF374151)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildQuickActionButton(
            icon: Icons.flag,
            label: 'Clôturer',
            color: const Color(0xFF00FFAA),
            onTap: selectedWinningMises.isNotEmpty ? _closeBet : null,
          ),
          Container(width: 1, height: 24, color: const Color(0xFF374151)),
          _buildQuickActionButton(
            icon: Icons.cancel,
            label: 'Annuler',
            color: Colors.orange,
            onTap: _cancelOngoingBet,
          ),
          Container(width: 1, height: 24, color: const Color(0xFF374151)),
          _buildQuickActionButton(
            icon: Icons.home,
            label: 'Accueil',
            color: const Color(0xFF3B82F6),
            onTap: () => Navigator.pushNamedAndRemoveUntil(
              context, 
              '/home', 
              (route) => false
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onTap,
  }) {
    final isEnabled = onTap != null;
    
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Icon(
                icon,
                color: isEnabled ? color : Colors.grey,
                size: 24,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: isEnabled ? color : Colors.grey,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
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
        gradient: LinearGradient(
          colors: [
            const Color(0xFF10B981).withOpacity(0.1),
            const Color(0xFF00FFAA).withOpacity(0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF10B981)),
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
                child: _buildStatItem(
                  'Participants', 
                  '$participantCount', 
                  Icons.people,
                  const Color(0xFF3B82F6),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildStatItem(
                  'Pot total', 
                  '$currencySymbol${totalPot.toStringAsFixed(2)}', 
                  Icons.account_balance_wallet,
                  Colors.amber,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, IconData icon, Color iconColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF374151),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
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
          Row(
            children: [
              const Text(
                'Détail des mises',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${allUserAmounts.length} joueurs',
                  style: const TextStyle(
                    color: Color(0xFF10B981),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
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
                    }),
                  ],
                ],
              ),
            );
          }),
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
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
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
                      '${selectedWinningMises.length} mise(s) sélectionnée(s)',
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
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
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
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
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

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }
}