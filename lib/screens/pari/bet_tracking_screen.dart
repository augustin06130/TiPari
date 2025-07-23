import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/bet_service.dart';
import '../../services/auth_service.dart';
import '../../services/token_service.dart';

class BetTrackingScreen extends StatefulWidget {
  const BetTrackingScreen({super.key});

  @override
  State<BetTrackingScreen> createState() => _BetTrackingScreenState();
}

class _BetTrackingScreenState extends State<BetTrackingScreen> with SingleTickerProviderStateMixin {
  final BetService _betService = BetService();
  final AuthService _authService = AuthService();
  final TokenService _tokenService = TokenService();
  
  late String betId;
  bool isLoading = true;
  String? errorMessage;
  Map<String, dynamic>? betData;
  Map<String, String> userNames = {};
  bool isCreator = false;
  String? currentUserId;
  
  // Animation controller
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  
  // ✅ CORRECTION: Variables pour les jetons au lieu des montants
  Map<String, int> userTokens = {}; // Jetons par utilisateur
  int totalTokensPot = 0; // Pot total en jetons
  List<String> availableMises = []; // Mises disponibles (format simplifié)
  Map<String, String> userSelectedMises = {}; // Sélections des utilisateurs
  
  // Sélection des mises gagnantes
  Set<String> selectedWinningMises = {};
  bool isSelectingWinners = false;
  
  // ✅ NOUVEAU: Variables pour les gagnants/perdants
  List<String> winners = [];
  List<String> losers = [];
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

      await _betService.forceUpdateParticipantNames(betId);

      await Future.wait([
        _loadTokenAmounts(),
        _loadAvailableMises(),
        _loadUserNames(),
        _loadUserSelections(),
      ]);

      // ✅ Si le pari est terminé, charger les gagnants
      if (_isBetCompleted()) {
        _loadWinnersAndLosers();
      }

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

  Future<void> _loadUserSelections() async {
    userSelectedMises.clear();
    
    if (betData!['userMiseChoices'] != null && betData!['userMiseChoices'] is Map) {
      final choices = Map<String, dynamic>.from(betData!['userMiseChoices']);
      choices.forEach((userId, userChoice) {
        String selectedMise = '';
        
        if (userChoice is List && userChoice.isNotEmpty) {
          selectedMise = userChoice.first.toString();
        } else if (userChoice is String && userChoice.isNotEmpty) {
          selectedMise = userChoice;
        }
        
        if (selectedMise.isNotEmpty) {
          userSelectedMises[userId] = selectedMise;
        }
      });
    }
    
    print('✅ Sélections utilisateur: $userSelectedMises');
  }

  void _loadWinnersAndLosers() {
    winners.clear();
    losers.clear();
    
    if (betData!['winners'] != null) {
      winners = List<String>.from(betData!['winners']);
    }
    
    // Calculer les perdants (tous les autres participants)
    final allParticipants = <String>{};
    if (betData!['creatorUid'] != null) {
      allParticipants.add(betData!['creatorUid']);
    }
    if (betData!['participants'] != null) {
      allParticipants.addAll(List<String>.from(betData!['participants']));
    }
    
    for (String participant in allParticipants) {
      if (!winners.contains(participant)) {
        losers.add(participant);
      }
    }
    
    // Charger les mises gagnantes si disponibles
    if (betData!['winningMises'] != null) {
      selectedWinningMises = Set<String>.from(betData!['winningMises']);
    }
    
    print('✅ Gagnants: $winners, Perdants: $losers');
  }

  Future<void> _loadTokenAmounts() async {
    userTokens.clear();
    totalTokensPot = 0;

    if (betData == null) return;

    // Charger depuis userTokenAmounts
    if (betData!['userTokenAmounts'] != null && betData!['userTokenAmounts'] is Map) {
      final userTokenAmounts = Map<String, dynamic>.from(betData!['userTokenAmounts']);
      userTokenAmounts.forEach((userId, amount) {
        if (amount is num) {
          userTokens[userId] = amount.toInt();
          totalTokensPot += amount.toInt();
        }
      });
      print('✅ Jetons chargés depuis userTokenAmounts: $userTokens');
    } else {
      // Fallback : calculer avec le montant suggéré
      final suggestedAmount = (betData!['tokenAmount'] as num?)?.toInt() ?? 
                            (betData!['entryTokens'] as num?)?.toInt() ?? 10;
      
      final creatorUid = betData!['creatorUid'];
      if (creatorUid != null) {
        userTokens[creatorUid] = suggestedAmount;
        totalTokensPot += suggestedAmount;
      }

      final participants = List<String>.from(betData!['participants'] ?? []);
      for (String participantId in participants) {
        userTokens[participantId] = suggestedAmount;
        totalTokensPot += suggestedAmount;
      }
      print('⚠️ Fallback: jetons calculés avec montant suggéré ($suggestedAmount)');
    }
  }

  Future<void> _loadAvailableMises() async {
    availableMises.clear();
    
    if (betData!['mise'] != null && betData!['mise'] is List) {
      final mises = List.from(betData!['mise']);
      
      for (var mise in mises) {
        String miseText = '';
        
        if (mise is Map && mise['text'] != null) {
          miseText = mise['text'].toString().trim();
        } else if (mise is String) {
          miseText = mise.trim();
        }
        
        if (miseText.isNotEmpty && !availableMises.contains(miseText)) {
          availableMises.add(miseText);
        }
      }
    }
    
    print('✅ Mises disponibles: $availableMises');
  }

Future<void> _loadUserNames() async {
  try {
    Set<String> userIds = {};
    
    if (betData!['creatorUid'] != null) {
      userIds.add(betData!['creatorUid']);
    }
    
    final participants = List<String>.from(betData!['participants'] ?? []);
    userIds.addAll(participants);
    userIds.addAll(userTokens.keys);
    
    print('🔍 Loading names for users: $userIds');
    
    Map<String, String> loadedUserNames = {};
    
    if (userIds.isNotEmpty) {
      // ✅ ÉTAPE 1: Utilisateur actuel avec FirebaseAuth (PRIORITÉ MAXIMALE)
      if (currentUserId != null && userIds.contains(currentUserId)) {
        final currentUser = FirebaseAuth.instance.currentUser;
        if (currentUser?.displayName != null && currentUser!.displayName!.isNotEmpty) {
          loadedUserNames[currentUserId!] = currentUser.displayName!;
          print('✅ Nom utilisateur actuel (Auth): ${currentUser.displayName}');
        } else if (currentUser?.email != null && currentUser!.email!.isNotEmpty) {
          loadedUserNames[currentUserId!] = currentUser.email!.split('@')[0];
          print('✅ Email utilisateur actuel: ${currentUser.email!.split('@')[0]}');
        }
      }
      
      // ✅ ÉTAPE 2: Charger depuis participantNames du betData (priorité)
      if (betData!['participantNames'] != null) {
        final participantNames = Map<String, dynamic>.from(betData!['participantNames']);
        participantNames.forEach((uid, name) {
          if (name != null && 
              name.toString().isNotEmpty && 
              name.toString() != 'Utilisateur' &&
              userIds.contains(uid) &&
              !loadedUserNames.containsKey(uid)) { // ✅ Ne pas écraser les noms déjà trouvés
            loadedUserNames[uid] = name.toString();
            print('✅ Nom trouvé dans participantNames pour $uid: ${name.toString()}');
          }
        });
      }
      
      // ✅ ÉTAPE 3: Pour les utilisateurs sans nom, chercher dans Firestore users
      for (String uid in userIds) {
        if (!loadedUserNames.containsKey(uid) || 
            loadedUserNames[uid] == null || 
            loadedUserNames[uid]!.isEmpty ||
            loadedUserNames[uid] == 'Utilisateur') {
          try {
            print('🔍 Recherche Firestore pour $uid...');
            final userDoc = await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .get();
            
            if (userDoc.exists) {
              final userData = userDoc.data();
              String displayName = '';
              
              // ✅ CORRECTION: Ordre de priorité avec 'name' en premier
              if (userData?['name'] != null && userData!['name'].toString().isNotEmpty) {
                displayName = userData['name'].toString();
              }
              else if (userData?['displayName'] != null && userData!['displayName'].toString().isNotEmpty) {
                displayName = userData['displayName'].toString();
              }
              else if (userData?['email'] != null && userData!['email'].toString().isNotEmpty) {
                final email = userData['email'].toString();
                displayName = email.split('@')[0];
              }
              
              if (displayName.isNotEmpty) {
                loadedUserNames[uid] = displayName;
                print('✅ Nom trouvé dans Firestore pour $uid: $displayName');
              }
            } else {
              print('❌ Document Firestore introuvable pour $uid');
            }
          } catch (e) {
            print('❌ Erreur Firestore pour $uid: $e');
          }
        }
      }
      
      // ✅ ÉTAPE 4: Fallback pour les utilisateurs sans nom
      for (String uid in userIds) {
        if (!loadedUserNames.containsKey(uid) || 
            loadedUserNames[uid] == null || 
            loadedUserNames[uid]!.isEmpty || 
            loadedUserNames[uid] == 'Utilisateur') {
          loadedUserNames[uid] = 'User_${uid.substring(0, 8)}';
          print('⚠️ Fallback pour $uid: User_${uid.substring(0, 8)}');
        }
      }
      
      print('✅ Noms finaux chargés: $loadedUserNames');
      
      setState(() {
        userNames = loadedUserNames;
      });
    }
  } catch (e) {
    print('❌ Erreur lors du chargement des noms: $e');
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
                        'Les montants misés seront remboursés selon les montants réels.',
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
    // Utiliser la nouvelle méthode de remboursement du BetService
    await _betService.refundAllParticipantsTokens(
      betId, 
      'Remboursement pari annulé en cours: ${betData!['nom']}'
    );

    // Mettre à jour le statut du pari
    await _betService.updateBet(betId, {
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
      'cancelledBy': currentUserId,
      'cancelReason': 'Annulé pendant le pari en cours',
    });

    await _updateBetStatusInAllHistories('cancelled');
    
    _showSnackBar('Pari annulé avec succès. Les jetons ont été remboursés automatiquement.');
    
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
    print('🔄 Rafraîchissement des noms...');
    
    // Utiliser la nouvelle méthode de mise à jour forcée
    await _betService.forceUpdateAllParticipantNames(betId);
    
    // Recharger les données du pari
    final bet = await _betService.getBetById(betId);
    betData = bet.data() as Map<String, dynamic>;
    
    // Recharger les noms
    await _loadUserNames();
    
    print('✅ Rafraîchissement terminé');
  } catch (e) {
    print('❌ Erreur lors du rafraîchissement des noms: $e');
  }
}

String _getUserDisplayName(String userId) {
  // ✅ PRIORITÉ 1: Vérifier dans userNames (chargé par _loadUserNames)
  if (userNames.containsKey(userId) && 
      userNames[userId] != null && 
      userNames[userId]!.isNotEmpty &&
      userNames[userId] != 'Utilisateur') {
    return userNames[userId]!;
  }
  
  // ✅ PRIORITÉ 2: Si c'est l'utilisateur actuel, essayer avec FirebaseAuth
  if (userId == currentUserId) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser?.displayName != null && currentUser!.displayName!.isNotEmpty) {
      return currentUser.displayName!;
    } else if (currentUser?.email != null && currentUser!.email!.isNotEmpty) {
      return currentUser.email!.split('@')[0];
    }
  }
  
  // ✅ PRIORITÉ 3: Vérifier dans participantNames du betData
  if (betData != null && betData!['participantNames'] != null) {
    final participantNames = Map<String, dynamic>.from(betData!['participantNames']);
    final name = participantNames[userId]?.toString();
    if (name != null && name.isNotEmpty && name != 'Utilisateur') {
      return name;
    }
  }
  
  // ✅ DEBUGGING: Logs détaillés
  print('❌ getUserDisplayName FAILED pour $userId:');
  print('   - userNames: ${userNames[userId]}');
  print('   - currentUserId: $currentUserId');
  print('   - participantNames: ${betData?['participantNames']?[userId]}');
  print('   - userNames complet: $userNames');
  
  // Fallback amélioré
  return 'User_${userId.substring(0, 8)}';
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

    final winnersToSet = <String>[];
    final losersToSet = <String>[];

    // ✅ CORRECTION: Utiliser userSelectedMises pour déterminer les gagnants
    for (final participantId in userTokens.keys) {
      final userSelectedMise = userSelectedMises[participantId];
      
      bool hasWinningMise = false;
      
      if (userSelectedMise != null && selectedWinningMises.contains(userSelectedMise)) {
        hasWinningMise = true;
      }
      
      if (hasWinningMise) {
        winnersToSet.add(participantId);
      } else {
        losersToSet.add(participantId);
      }
    }

    // ✅ NOUVEAU: Calculer et distribuer les jetons aux gagnants
    if (winnersToSet.isNotEmpty) {
      final tokensPerWinner = (totalTokensPot / winnersToSet.length).floor();
      
      for (String winnerId in winnersToSet) {
        try {
          // ✅ CORRECTION: Utiliser la méthode correcte addTokens avec 2 paramètres
          await _tokenService.addTokens(tokensPerWinner, winnerId);
        } catch (e) {
          print('Erreur distribution jetons pour $winnerId: $e');
        }
      }
    }

    // ✅ Mettre à jour le pari dans Firebase
    await FirebaseFirestore.instance
        .collection('bets')
        .doc(betId)
        .update({
      'status': 'completed',
      'winners': winnersToSet,
      'losers': losersToSet,
      'winningMises': selectedWinningMises.toList(),
      'closedAt': FieldValue.serverTimestamp(),
      'closedBy': FirebaseAuth.instance.currentUser?.uid,
      'totalPotDistributed': totalTokensPot,
      'tokensPerWinner': winnersToSet.isNotEmpty ? (totalTokensPot / winnersToSet.length).floor() : 0,
    });

    // ✅ Mettre à jour les statistiques des utilisateurs
    final batch = FirebaseFirestore.instance.batch();
    
    for (final participantId in userTokens.keys) {
      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(participantId);
      
      if (winnersToSet.contains(participantId)) {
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
          'Pari clôturé ! ${winnersToSet.length} gagnant(s), ${losersToSet.length} perdant(s). $totalTokensPot jetons distribués.',
        ),
        backgroundColor: Colors.green,
      ),
    );

    // ✅ CORRECTION: Rediriger vers l'accueil au lieu de bet_balance
    Navigator.pushNamedAndRemoveUntil(
      context, 
      '/home', 
      (route) => false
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
    final participantCount = userTokens.length;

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
                  '$totalTokensPot jetons', 
                  Icons.account_balance_wallet,
                  Colors.amber,
                ),
              ),
            ],
          ),
          if (_isBetCompleted() && winners.isNotEmpty) ...[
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
                  const Icon(Icons.emoji_events, color: Color(0xFF00FFAA), size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${winners.length} gagnant(s) • ${(totalTokensPot / winners.length).floor()} jetons chacun',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF00FFAA),
                        fontWeight: FontWeight.bold,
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
          const SizedBox(height: 16),
          ...userTokens.entries.map((entry) {
            final userId = entry.key;
            final userTokenAmount = entry.value;
            final userName = _getUserDisplayName(userId);
            final userSelectedMise = userSelectedMises[userId];
            final isCurrentUser = userId == currentUserId;
            final isUserCreator = userId == betData!['creatorUid'];
            final isWinner = winners.contains(userId);
            final isLoser = losers.contains(userId);

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isCurrentUser 
                    ? const Color(0xFF065F46)
                    : (isWinner 
                        ? const Color(0xFF064E3B) 
                        : (isLoser 
                            ? const Color(0xFF7F1D1D).withOpacity(0.3)
                            : const Color(0xFF374151))),
                borderRadius: BorderRadius.circular(12),
                border: isCurrentUser 
                    ? Border.all(color: const Color(0xFF10B981), width: 2)
                    : (isWinner 
                        ? Border.all(color: const Color(0xFF00FFAA), width: 1)
                        : (isLoser 
                            ? Border.all(color: Colors.red.withOpacity(0.5), width: 1)
                            : null)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ✅ PREMIÈRE LIGNE: Avatar + Nom
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: isUserCreator 
                            ? const Color(0xFF10B981) 
                            : (isWinner 
                                ? const Color(0xFF00FFAA)
                                : (isLoser 
                                    ? Colors.red 
                                    : const Color(0xFF6B7280))),
                        child: Text(
                          userName[0].toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          userName,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: isCurrentUser 
                                ? const Color(0xFF10B981)
                                : (isWinner 
                                    ? const Color(0xFF00FFAA)
                                    : Colors.white),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  
                  // ✅ DEUXIÈME LIGNE: Badges avec espacement généreux
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        if (isUserCreator) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              borderRadius: BorderRadius.circular(8),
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
                          const SizedBox(width: 6),
                        ],
                        if (isCurrentUser) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF3B82F6),
                              borderRadius: BorderRadius.circular(8),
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
                          const SizedBox(width: 6),
                        ],
                        if (isWinner) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00FFAA),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'GAGNANT',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (isLoser) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'PERDANT',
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
                  
                  // ✅ TROISIÈME LIGNE: Jetons misés
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.monetization_on, color: Colors.amber, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        '$userTokenAmount jetons misés',
                        style: TextStyle(
                          fontSize: 13,
                          color: isCurrentUser 
                              ? const Color(0xFF34D399)
                              : const Color(0xFF9CA3AF),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  
                  // ✅ QUATRIÈME LIGNE: Choix de mise (si disponible)
                  if (userSelectedMise != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          selectedWinningMises.contains(userSelectedMise) 
                              ? Icons.emoji_events 
                              : Icons.how_to_vote, 
                          color: selectedWinningMises.contains(userSelectedMise)
                              ? const Color(0xFF00FFAA)
                              : const Color(0xFF3B82F6), 
                          size: 16
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Choix: $userSelectedMise',
                            style: TextStyle(
                              fontSize: 13,
                              color: selectedWinningMises.contains(userSelectedMise)
                                  ? const Color(0xFF00FFAA)
                                  : (isCurrentUser 
                                      ? const Color(0xFF3B82F6)
                                      : const Color(0xFF9CA3AF)),
                              fontWeight: selectedWinningMises.contains(userSelectedMise) 
                                  ? FontWeight.bold 
                                  : FontWeight.w500,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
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
            children: availableMises.map((miseText) { // ✅ CORRECTION: Utiliser directement availableMises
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