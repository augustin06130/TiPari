import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import './bet_balance_screen.dart';
import '../../services/bet_service.dart';
import '../../services/auth_service.dart';
import '../../services/token_service.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';

class BetSummaryScreen extends StatefulWidget {
  const BetSummaryScreen({super.key});

  @override
  State<BetSummaryScreen> createState() => _BetSummaryScreenState();
}

class _BetSummaryScreenState extends State<BetSummaryScreen> with SingleTickerProviderStateMixin {
  final BetService _betService = BetService();
  final TokenService _tokenService = TokenService();
  
  late String betId;
  bool isLoading = true;
  String? errorMessage;
  Map<String, dynamic>? betData;
  Map<String, String> userNames = {};
  bool isCreator = false;
  String? currentUserId;
  bool _initialized = false;
  
  // Animation controller
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  
  // Variables simplifiées
  int totalTokensPot = 0;
  Map<String, int> userTokens = {};
  bool showQRCode = false;
  bool showAddMise = false;
  List<String> availableMises = [];
  Map<String, String> userSelectedMises = {};
  final TextEditingController _newMiseController = TextEditingController();
  StreamSubscription<DocumentSnapshot>? _betSubscription;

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
        currentUserId = _betService.currentUser?.uid;
        _initialized = true;
        _loadBetData();
        _setupRealTimeUpdates();
      }
    }
  }

  void _setupRealTimeUpdates() {
    _betSubscription = FirebaseFirestore.instance
        .collection('paris')
        .doc(betId)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists && mounted) {
        _updateBetData(snapshot.data() as Map<String, dynamic>);
      }
    });
  }

  void _updateBetData(Map<String, dynamic> data) {
    if (mounted) {
      setState(() {
        betData = data;
        isCreator = betData!['creatorUid'] == currentUserId;
        _calculateTokenTotals();
      });
    }
  }

  Future<void> _loadBetData() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final bet = await _betService.getBetById(betId);
      if (!bet.exists) {
        throw Exception('Ce pari n\'existe pas');
      }

      betData = bet.data() as Map<String, dynamic>;
      isCreator = betData!['creatorUid'] == currentUserId;
      
      await _loadUserNames();
      _calculateTokenTotals();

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

  void _calculateTokenTotals() {
    userTokens.clear();
    totalTokensPot = 0;
    availableMises.clear();
    // ✅ CORRECTION: Ne pas vider userSelectedMises - on va les recharger proprement
    Map<String, String> existingLocalSelections = Map.from(userSelectedMises);

    if (betData == null) return;

    // Charger les jetons (code existant)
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

    // Recharger les mises disponibles
    if (betData!['mise'] != null && betData!['mise'] is List) {
      final mises = List.from(betData!['mise']);
      print('🎯 Mises trouvées dans les données: $mises');
      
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
      
      print('✅ Mises disponibles mises à jour: $availableMises');
    }

    // ✅ CORRECTION PRINCIPALE: Charger TOUTES les sélections depuis Firebase
    userSelectedMises.clear();
    
    // ✅ CORRECTION: Utiliser 'userMiseChoices' au lieu de 'userChoices'
    if (betData!['userMiseChoices'] != null && betData!['userMiseChoices'] is Map) {
      final choices = Map<String, dynamic>.from(betData!['userMiseChoices']);
      choices.forEach((userId, userChoice) {
        String selectedMise = '';
        
        if (userChoice is List && userChoice.isNotEmpty) {
          selectedMise = userChoice.first.toString();
        } else if (userChoice is String && userChoice.isNotEmpty) {
          selectedMise = userChoice;
        }
        
        // ✅ Vérifier que la mise existe encore dans availableMises
        if (selectedMise.isNotEmpty && availableMises.contains(selectedMise)) {
          userSelectedMises[userId] = selectedMise;
          print('✅ Sélection chargée pour $userId: $selectedMise');
        }
      });
    }
    
    // ✅ PUIS préserver SEULEMENT la sélection locale de l'utilisateur actuel
    if (currentUserId != null && 
        existingLocalSelections.containsKey(currentUserId) &&
        availableMises.contains(existingLocalSelections[currentUserId]!)) {
      userSelectedMises[currentUserId!] = existingLocalSelections[currentUserId]!;
      print('🎯 Sélection locale préservée pour utilisateur actuel: ${existingLocalSelections[currentUserId]}');
    }

    print('📊 Calcul terminé: ${userTokens.length} participants, $totalTokensPot jetons total, ${availableMises.length} mises');
    print('🎯 Sélections utilisateur finales (TOUTES): $userSelectedMises');
  }

  Future<void> _loadUserNames() async {
    try {
      if (betData == null) return;

      Set<String> userIds = {};
      
      if (betData!['creatorUid'] != null) {
        userIds.add(betData!['creatorUid']);
      }
      
      if (betData!['participants'] != null) {
        final participants = List<String>.from(betData!['participants'] ?? []);
        userIds.addAll(participants);
      }

      if (userIds.isNotEmpty) {
        Map<String, String> loadedUserNames = {};
        
        for (String uid in userIds) {
          try {
            final userDoc = await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .get();
            
            if (userDoc.exists) {
              final userData = userDoc.data() as Map<String, dynamic>;
              loadedUserNames[uid] = userData['name'] ?? userData['displayName'] ?? 'Utilisateur';
            } else {
              loadedUserNames[uid] = 'Utilisateur';
            }
          } catch (e) {
            loadedUserNames[uid] = 'Utilisateur';
          }
        }
        
        if (mounted) {
          setState(() {
            userNames = loadedUserNames;
          });
        }
      }
    } catch (e) {
      print('Erreur lors du chargement des noms: $e');
    }
  }

  Future<void> _softRefresh() async {
    try {
      final bet = await _betService.getBetById(betId);
      final newBetData = bet.data() as Map<String, dynamic>;
      
      // Sauvegarder la sélection locale actuelle
      String? currentUserLocalSelection;
      if (currentUserId != null && userSelectedMises.containsKey(currentUserId)) {
        currentUserLocalSelection = userSelectedMises[currentUserId!];
      }
      
      // Vérifier si les mises ont changé (ajout/suppression par d'autres)
      final currentMisesCount = availableMises.length;
      final currentSelectionsCount = userSelectedMises.length;
      
      betData = newBetData;
      _calculateTokenTotals();
      
      // Restaurer la sélection locale si elle existe encore
      if (currentUserLocalSelection != null && 
          availableMises.contains(currentUserLocalSelection)) {
        userSelectedMises[currentUserId!] = currentUserLocalSelection;
      }
      
      // Si le nombre de mises OU de sélections a changé, mettre à jour l'UI
      if (availableMises.length != currentMisesCount || 
          userSelectedMises.length != currentSelectionsCount) {
        print('🔄 Changements détectés: Mises $currentMisesCount → ${availableMises.length}, Sélections $currentSelectionsCount → ${userSelectedMises.length}');
        setState(() {}); // Mise à jour de l'UI seulement si nécessaire
      }
      
    } catch (e) {
      print('❌ Erreur lors du soft refresh: $e');
    }
  }

  // NOUVELLE MÉTHODE: Annuler le pari
  Future<void> _cancelBet() async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: const Color(0xFF1F2937),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(Icons.warning, color: Colors.orange, size: 28),
          const SizedBox(width: 12),
          const Text('Annuler le pari', style: TextStyle(color: Colors.white)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Êtes-vous sûr de vouloir annuler ce pari ?',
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.orange, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Les jetons seront automatiquement remboursés à tous les participants.',
                        style: const TextStyle(color: Colors.orange, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Pot total à rembourser: $totalTokensPot jetons',
                  style: const TextStyle(color: Colors.orange, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Non, garder', style: TextStyle(color: Colors.grey)),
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
      'Remboursement pari annulé: ${betData!['nom']}'
    );

    // Mettre à jour le statut du pari
    await _betService.updateBet(betId, {
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
      'cancelledBy': currentUserId,
      'cancelReason': 'Annulé par le créateur',
    });
    
    _showSnackBar('Pari annulé avec succès. $totalTokensPot jetons remboursés.');
    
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
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _loadBetData,
                  color: const Color(0xFF10B981),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        _buildQuickActions(),
                        const SizedBox(height: 16),
                        _buildBetInfoCard(),
                        const SizedBox(height: 16),
                        _buildTokenPotCard(),
                        const SizedBox(height: 16),
                        _buildParticipantsCard(),
                        const SizedBox(height: 16),
                        if (_isBetActive() && (isCreator || _isUserParticipant())) ...[
                          _buildMiseManagementCard(),
                          const SizedBox(height: 16),
                        ],
                        _buildActionButtons(),
                        const SizedBox(height: 16),
                        if (_isBetActive()) _buildShareCard(),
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

  // NOUVEAU: Actions rapides en haut
  Widget _buildQuickActions() {
    if (!_isBetActive() || !isCreator) return Container();

    final canLaunch = _canLaunchBet();

    return Container(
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
            icon: Icons.play_arrow,
            label: 'Lancer',
            color: canLaunch ? const Color(0xFF10B981) : Colors.grey,
            onTap: canLaunch ? _launchBet : () {
              // ✅ AJOUT: Feedback spécifique si impossible de lancer
              if (availableMises.isEmpty) {
                _showSnackBar('Ajoutez au moins une mise avant de lancer', isError: true);
              } else if (!_canLaunchBet()) {
                _showSnackBar('Tous les participants doivent choisir une mise', isError: true);
              }
            },
          ),
          Container(width: 1, height: 24, color: const Color(0xFF374151)),
          _buildQuickActionButton(
            icon: Icons.cancel,
            label: 'Annuler',
            color: Colors.orange,
            onTap: _cancelBet,
          ),
          Container(width: 1, height: 24, color: const Color(0xFF374151)),
          _buildQuickActionButton(
            icon: Icons.share,
            label: 'Partager',
            color: const Color(0xFF3B82F6),
            onTap: () => _copyToClipboard(betData!['joinCode'] ?? ''),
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

  // ✅ FONCTION À MODIFIER   
  bool _canLaunchBet() {
    final participants = List<String>.from(betData!['participants'] ?? []);
    final creatorUid = betData!['creatorUid'];
    
    print('🔍 Vérification des conditions de lancement:');
    print('   - Participants: ${participants.length}');
    print('   - Mises disponibles: ${availableMises.length}');
    print('   - Sélections utilisateur: $userSelectedMises');
    
    // Vérifier qu'il y a au moins 1 participant (+ créateur)
    if (participants.isEmpty) {
      print('❌ Aucun participant');
      return false;
    }
    
    // Vérifier que des mises sont disponibles
    if (availableMises.isEmpty) {
      print('❌ Aucune mise disponible');
      return false;
    }
    
    // Vérifier que TOUS les utilisateurs ont choisi une mise
    final allUsers = <String>[];
    if (creatorUid != null) allUsers.add(creatorUid);
    allUsers.addAll(participants);
    
    print('   - Tous les utilisateurs: $allUsers');
    
    for (String userId in allUsers) {
      // Vérifier d'abord dans les sélections locales (priorité)
      if (userSelectedMises.containsKey(userId) && 
          userSelectedMises[userId] != null && 
          userSelectedMises[userId]!.isNotEmpty) {
        print('✅ $userId a choisi: ${userSelectedMises[userId]}');
        continue;
      }
      
      // ✅ CORRECTION: Vérifier ensuite dans 'userMiseChoices' de Firebase
      if (betData!['userMiseChoices'] != null) {
        final firebaseChoices = Map<String, dynamic>.from(betData!['userMiseChoices']);
        if (firebaseChoices.containsKey(userId)) {
          final userChoice = firebaseChoices[userId];
          if (userChoice is List && userChoice.isNotEmpty) {
            print('✅ $userId a choisi (Firebase): ${userChoice.first}');
            continue;
          } else if (userChoice is String && userChoice.isNotEmpty) {
            print('✅ $userId a choisi (Firebase): $userChoice');
            continue;
          }
        }
      }
      
      // Si on arrive ici, l'utilisateur n'a pas fait de choix
      print('❌ $userId n\'a pas fait de choix');
      return false;
    }
    
    print('✅ Toutes les conditions remplies pour lancer le pari');
    return true;
  }

  Future<void> _launchBet() async {
    final participants = List<String>.from(betData!['participants'] ?? []);
    final creatorUid = betData!['creatorUid'];
    
    // CORRECTION 4: Validations renforcées avec messages spécifiques
    if (participants.isEmpty) {
      _showSnackBar('Il faut au moins 1 autre participant pour lancer le pari', isError: true);
      return;
    }
    
    if (availableMises.isEmpty) {
      _showSnackBar('Il faut au moins une mise disponible pour lancer le pari', isError: true);
      return;
    }
    
    // Vérifier que tous ont choisi une mise
    final allUsers = <String>[];
    if (creatorUid != null) allUsers.add(creatorUid);
    allUsers.addAll(participants);
    
    final usersWithoutChoice = <String>[];
    
    for (String userId in allUsers) {
      bool hasChoice = false;
      
      // Vérifier sélections locales
      if (userSelectedMises.containsKey(userId) && 
          userSelectedMises[userId] != null && 
          userSelectedMises[userId]!.isNotEmpty) {
        hasChoice = true;
      }
      
      // Vérifier Firebase si pas de sélection locale
      if (!hasChoice && betData!['userChoices'] != null) {
        final firebaseChoices = Map<String, dynamic>.from(betData!['userChoices']);
        if (firebaseChoices.containsKey(userId)) {
          final userChoice = firebaseChoices[userId];
          if ((userChoice is List && userChoice.isNotEmpty) || 
              (userChoice is String && userChoice.isNotEmpty)) {
            hasChoice = true;
          }
        }
      }
      
      if (!hasChoice) {
        final userName = _getUserDisplayName(userId);
        usersWithoutChoice.add(userName);
      }
    }
    
    if (usersWithoutChoice.isNotEmpty) {
      _showSnackBar('Ces participants doivent choisir une mise: ${usersWithoutChoice.join(", ")}', isError: true);
      return;
    }

    // Dialogue de confirmation amélioré
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.rocket_launch, color: const Color(0xFF10B981), size: 28),
            const SizedBox(width: 12),
            const Text('Lancer le pari', style: TextStyle(color: Colors.white)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Êtes-vous sûr de vouloir lancer ce pari ?',
              style: const TextStyle(color: Color(0xFFCBD5E1)),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  _buildInfoRow(Icons.account_balance_wallet, 'Pot total', '$totalTokensPot jetons'),
                  const SizedBox(height: 8),
                  _buildInfoRow(Icons.people, 'Participants', '${participants.length + 1}'),
                  const SizedBox(height: 8),
                  _buildInfoRow(Icons.how_to_vote, 'Mises', '${availableMises.length}'),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Lancer', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      isLoading = true;
    });

    try {
      // CORRECTION 5: Synchroniser les choix locaux avec Firebase avant le lancement
      Map<String, dynamic> finalUserChoices = {};
      
      // Récupérer les choix existants de Firebase
      if (betData!['userChoices'] != null) {
        finalUserChoices = Map<String, dynamic>.from(betData!['userChoices']);
      }
      
      // Ajouter/Mettre à jour avec les sélections locales
      userSelectedMises.forEach((userId, selectedMise) {
        finalUserChoices[userId] = [selectedMise]; // Format List comme attendu
      });
      
      await _betService.updateBet(betId, {
        'status': 'ongoing',
        'launchedAt': FieldValue.serverTimestamp(),
        'launchedBy': currentUserId,
        'userChoices': finalUserChoices, // ✅ Synchroniser les choix
        'launchValidation': {
          'participantCount': participants.length + 1,
          'totalPot': totalTokensPot,
          'misesCount': availableMises.length,
          'allUsersChosen': true,
          'finalChoices': finalUserChoices,
        },
      });
      
      _showSnackBar('Pari lancé avec succès !');
      
      Navigator.pushReplacementNamed(
        context,
        '/bet_tracking',
        arguments: {'betId': betId},
      );
      
    } catch (e) {
      _showSnackBar('Erreur: $e', isError: true);
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF10B981), size: 16),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

Future<void> _joinBetWithTokens() async {
  final currentBalance = await _tokenService.getUserTokenBalance();
  final suggestedAmount = (betData!['tokenAmount'] as num?)?.toInt() ?? 
                         (betData!['entryTokens'] as num?)?.toInt() ?? 10;
  
  if (currentBalance < suggestedAmount) {
    _showSnackBar('Vous n\'avez pas assez de jetons ($suggestedAmount requis, $currentBalance disponibles)', isError: true);
    return;
  }

  setState(() {
    isLoading = true;
  });

  try {
    // Utiliser la nouvelle méthode corrigée
    await _betService.joinBetWithTokens(betId, suggestedAmount);

    _showSnackBar('Vous avez rejoint le pari avec $suggestedAmount jetons !');

  } catch (e) {
    _showSnackBar('Erreur: $e', isError: true);
  } finally {
    setState(() {
      isLoading = false;
    });
  }
}

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _showSnackBar('Code copié !');
  }

  bool _isUserParticipant() {
    if (betData == null) return false;
    final participants = List<String>.from(betData!['participants'] ?? []);
    return participants.contains(currentUserId);
  }

  bool _isBetActive() {
    return betData?['status'] == 'active';
  }

  bool _isBetOngoing() {
    return betData?['status'] == 'ongoing';
  }

  String _getBetStatus() {
    switch (betData?['status']) {
      case 'active':
        return 'ACTIF';
      case 'ongoing':
        return 'EN COURS';
      case 'completed':
        return 'TERMINÉ';
      case 'cancelled':
        return 'ANNULÉ';
      default:
        return 'ACTIF';
    }
  }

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


  Color _getStatusColor() {
    switch (betData?['status']) {
      case 'active':
        return const Color(0xFF10B981);
      case 'ongoing':
        return Colors.orange;
      case 'completed':
        return const Color(0xFF00FFAA);
      case 'cancelled':
        return Colors.red;
      default:
        return const Color(0xFF10B981);
    }
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Center(
              child: RichText(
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
            ),
          ),
          IconButton(
            icon: const Icon(Icons.home, color: Colors.white),
            onPressed: () => Navigator.pushNamedAndRemoveUntil(
              context, 
              '/home', 
              (route) => false
            ),
          ),
        ],
      ),
    );
  }

  // ✅ FONCTION À MODIFIER
  Widget _buildBetInfoCard() {
    // Récupérer le montant suggéré 
    final suggestedAmount = (betData!['tokenAmount'] as num?)?.toInt() ?? 
                          (betData!['entryTokens'] as num?)?.toInt() ?? 10;
    
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _getStatusColor()),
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
                  maxLines: 2, // ✅ AJOUT: Limiter les lignes
                  overflow: TextOverflow.ellipsis, // ✅ AJOUT: Gérer l'overflow
                ),
              ),
              const SizedBox(width: 8), // ✅ AJOUT: Espacement entre titre et badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _getStatusColor(),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _getBetStatus(),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTokenPotCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF10B981).withOpacity(0.2),
            const Color(0xFF00FFAA).withOpacity(0.1),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF10B981)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.account_balance_wallet,
                  color: Colors.amber,
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pot total',
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                    Text(
                      '$totalTokensPot jetons',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF10B981),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          
          if (totalTokensPot > 0) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF374151),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.emoji_events, color: Colors.amber, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'Le gagnant remporte tout le pot !',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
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

  Widget _buildParticipantsCard() {
    final participants = List<String>.from(betData!['participants'] ?? []);
    final totalParticipants = participants.length + 1;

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
                'Participants',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$totalParticipants',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          _buildParticipantTile(
            betData!['creatorUid'],
            userNames[betData!['creatorUid']] ?? 'Créateur',
            isCreator: true,
          ),
          
          ...participants.map((participantId) => _buildParticipantTile(
            participantId,
            userNames[participantId] ?? 'Participant',
          )),
        ],
      ),
    );
  }

  Widget _buildParticipantTile(String userId, String userName, {bool isCreator = false}) {
    final isCurrentUser = userId == currentUserId;
    final userTokenAmount = userTokens[userId] ?? 0;
    final userSelectedMise = userSelectedMises[userId]; // ✅ Récupérer la sélection
    
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isCurrentUser 
            ? const Color(0xFF065F46)
            : const Color(0xFF374151),
        borderRadius: BorderRadius.circular(8),
        border: isCurrentUser 
            ? Border.all(color: const Color(0xFF10B981), width: 2)
            : null,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: isCreator 
                ? const Color(0xFF10B981) 
                : const Color(0xFF6B7280),
            child: Text(
              userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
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
                    Expanded(
                      child: Text(
                        userName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isCurrentUser 
                              ? const Color(0xFF10B981)
                              : Colors.white,
                        ),
                      ),
                    ),
                    if (isCreator) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'CRÉATEUR',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                    if (isCurrentUser) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        margin: EdgeInsets.only(left: isCreator ? 4 : 0),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3B82F6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'VOUS',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (userTokenAmount > 0) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.monetization_on, color: Colors.amber, size: 12),
                      const SizedBox(width: 4),
                      Text(
                        '$userTokenAmount jetons misés',
                        style: TextStyle(
                          fontSize: 12,
                          color: isCurrentUser 
                              ? const Color(0xFF34D399)
                              : const Color(0xFF9CA3AF),
                        ),
                      ),
                    ],
                  ),
                ],
                // ✅ CORRECTION: Afficher la sélection de TOUS les utilisateurs
                if (userSelectedMise != null && userSelectedMise.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.how_to_vote, 
                        color: isCurrentUser ? const Color(0xFF3B82F6) : const Color(0xFF10B981), 
                        size: 12
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Mise: $userSelectedMise',
                          style: TextStyle(
                            fontSize: 12,
                            color: isCurrentUser 
                                ? const Color(0xFF3B82F6)
                                : const Color(0xFF10B981), // ✅ Couleur verte pour les autres
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ] else if (_isBetActive()) ...[
                  // ✅ NOUVEAU: Afficher "En attente de choix" si pas de sélection
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.schedule, color: Colors.orange, size: 12),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          isCurrentUser ? 'Choisissez une mise' : 'En attente de choix...',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange,
                            fontStyle: FontStyle.italic,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiseManagementCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF3B82F6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Mises disponibles',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              if (!showAddMise)
                IconButton(
                  onPressed: () {
                    setState(() {
                      showAddMise = true;
                    });
                  },
                  icon: const Icon(
                    Icons.add_circle_outline,
                    color: Color(0xFF10B981),
                  ),
                  tooltip: 'Ajouter une mise',
                ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          if (showAddMise) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF374151),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ajouter une nouvelle mise',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _newMiseController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Ex: France gagne, Plus de 2 buts, etc.',
                      hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                      filled: true,
                      fillColor: const Color(0xFF1F2937),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF6B7280)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF6B7280)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF10B981)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () {
                            setState(() {
                              showAddMise = false;
                              _newMiseController.clear();
                            });
                          },
                          child: const Text('Annuler', style: TextStyle(color: Colors.grey)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isLoading ? null : _addNewMise,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: isLoading 
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Ajouter', style: TextStyle(color: Colors.white)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          
          if (availableMises.isEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF374151),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.info_outline, color: const Color(0xFF9CA3AF), size: 32),
                    const SizedBox(height: 8),
                    const Text(
                      'Aucune mise disponible. Ajoutez-en une !',
                      style: TextStyle(
                        color: Color(0xFF9CA3AF),
                        fontStyle: FontStyle.italic,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF374151).withOpacity(0.5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFF3B82F6).withOpacity(0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: Color(0xFF3B82F6),
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Cliquez sur une mise pour la sélectionner',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            
            ...availableMises.map((mise) {
              final isSelected = userSelectedMises[currentUserId] == mise;
              
              return GestureDetector(
                onTap: !isLoading ? () => _selectMise(mise) : null,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected 
                        ? const Color(0xFF065F46)
                        : const Color(0xFF374151),
                    borderRadius: BorderRadius.circular(8),
                    border: isSelected 
                        ? Border.all(color: const Color(0xFF10B981), width: 2)
                        : Border.all(color: Colors.transparent, width: 2),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        margin: const EdgeInsets.only(right: 12),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected 
                              ? const Color(0xFF10B981)
                              : Colors.transparent,
                          border: Border.all(
                            color: isSelected 
                                ? const Color(0xFF10B981)
                                : const Color(0xFF6B7280),
                            width: 2,
                          ),
                        ),
                        child: isSelected 
                            ? const Icon(
                                Icons.check,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                      
                      Expanded(
                        child: Text(
                          mise,
                          style: TextStyle(
                            fontSize: 14,
                            color: isSelected 
                                ? const Color(0xFF10B981)
                                : Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F2937),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${userSelectedMises.values.where((selectedMise) => selectedMise == mise).length}',
                          style: const TextStyle(
                            color: Color(0xFF9CA3AF),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      
                      const SizedBox(width: 8),
                      
                      if (isCreator)
                        IconButton(
                          onPressed: !isLoading ? () => _deleteMise(mise) : null,
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Color(0xFFEF4444),
                            size: 20,
                          ),
                          tooltip: 'Supprimer',
                        ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Future<void> _addNewMise() async {
    final miseText = _newMiseController.text.trim();
    
    if (miseText.isEmpty) {
      _showSnackBar('Veuillez saisir une mise', isError: true);
      return;
    }

    if (availableMises.contains(miseText)) {
      _showSnackBar('Cette mise existe déjà', isError: true);
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      await _betService.addMiseToBet(betId, miseText);
      
      // ✅ CORRECTION: Ajouter localement ET faire un soft refresh
      setState(() {
        availableMises.add(miseText); // Ajout local immédiat
        showAddMise = false;
        isLoading = false;
      });
      
      _newMiseController.clear();
      _showSnackBar('Mise "$miseText" ajoutée avec succès !');
      
      // Soft refresh en arrière-plan pour synchroniser
      _softRefresh();
      
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
    }
    }

  Future<void> _selectMise(String mise) async {
    setState(() {
      isLoading = true;
    });

    try {
      await _betService.updateUserMiseChoices(betId, [mise]);
      
      // ✅ CORRECTION: Mettre à jour localement ET synchroniser immédiatement
      setState(() {
        userSelectedMises[currentUserId!] = mise;
        isLoading = false;
      });
      
      _showSnackBar('Mise "$mise" sélectionnée !');
      
      // ✅ IMPORTANT: Faire un soft refresh pour récupérer les autres sélections
      // mais sans effacer la sélection qu'on vient de faire
      _softRefresh();
      
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
    }
  }


  Future<void> _deleteMise(String mise) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Supprimer la mise', style: TextStyle(color: Colors.white)),
        content: Text(
          'Êtes-vous sûr de vouloir supprimer la mise "$mise" ?',
          style: const TextStyle(color: Color(0xFFCBD5E1)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      isLoading = true;
    });

    try {
      final allMises = await _betService.getBetMises(betId);
      
      final updatedMises = allMises.where((m) {
        if (m is Map && m['text'] != null) {
          return m['text'] != mise;
        } else if (m is String) {
          return m != mise;
        }
        return true;
      }).toList();
      
      await _betService.updateBetMises(betId, updatedMises);
      
      // ✅ CORRECTION: Recharger les données IMMÉDIATEMENT après suppression
      await _loadBetData();
      
      setState(() {
        isLoading = false;
      });
      
      _showSnackBar('Mise "$mise" supprimée avec succès !');
      
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
    }
  }

  Widget _buildActionButtons() {
    if (_isBetOngoing()) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF92400E).withOpacity(0.2),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.orange),
        ),
        child: Column(
          children: [
            Icon(Icons.timeline, color: Colors.orange, size: 32),
            const SizedBox(height: 12),
            const Text(
              'Pari en cours',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.orange,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Le pari a été lancé et est maintenant en cours',
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFFCBD5E1),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pushReplacementNamed(
                  context,
                  '/bet_tracking',
                  arguments: {'betId': betId},
                );
              },
              icon: const Icon(Icons.visibility),
              label: const Text('Voir le suivi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!_isBetActive()) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF374151),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF6B7280)),
        ),
        child: Column(
          children: [
            Icon(Icons.check_circle, color: const Color(0xFF10B981), size: 32),
            const SizedBox(height: 12),
            const Text(
              'Pari terminé',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF10B981),
              ),
            ),
          ],
        ),
      );
    }

    if (isCreator) {
      return _buildCreatorActions();
    } else if (_isUserParticipant()) {
      return _buildParticipantActions();
    } else {
      return _buildJoinActions();
    }
  }

  Widget _buildCreatorActions() {
    final participants = List<String>.from(betData!['participants'] ?? []);
    final canLaunch = participants.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF10B981)),
      ),
      child: Column(
        children: [
          const Text(
            'Actions du créateur',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          
          const SizedBox(height: 16),
          
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: canLaunch && !isLoading ? _launchBet : null,
              icon: isLoading 
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.play_arrow, color: Colors.white),
              label: Text(
                isLoading ? 'Lancement...' : 'Lancer le pari',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: canLaunch && !isLoading ? Colors.orange : Colors.grey,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          
          const SizedBox(height: 12),
          
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF374151),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  canLaunch ? Icons.check_circle : Icons.warning,
                  color: canLaunch ? const Color(0xFF10B981) : Colors.orange,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    canLaunch 
                        ? 'Prêt à lancer ! (${participants.length + 1} participants)'
                        : 'Il faut au moins 2 participants pour lancer',
                    style: TextStyle(
                      fontSize: 12,
                      color: canLaunch ? const Color(0xFF10B981) : Colors.orange,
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

  Widget _buildParticipantActions() {
    final tokenAmount = (betData!['tokenAmount'] as num?)?.toInt() ?? 10;
    
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF065F46),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF10B981)),
      ),
      child: Column(
        children: [
          Icon(Icons.check_circle, color: const Color(0xFF10B981), size: 32),
          const SizedBox(height: 12),
          const Text(
            'Vous participez à ce pari',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF10B981),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'En attente que le créateur lance le pari...',
            style: TextStyle(
              fontSize: 12,
              color: Color(0xFFCBD5E1),
              fontStyle: FontStyle.italic,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildJoinActions() {
    final tokenAmount = (betData!['tokenAmount'] as num?)?.toInt() ?? 10;
    
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF3B82F6)),
      ),
      child: Column(
        children: [
          Icon(Icons.add_circle_outline, color: const Color(0xFF3B82F6), size: 32),
          const SizedBox(height: 12),
          const Text(
            'Rejoindre ce pari',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Mise requise: $tokenAmount jetons',
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF10B981),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isLoading ? null : _joinBetWithTokens,
              icon: isLoading 
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.monetization_on, color: Colors.white),
              label: Text(
                isLoading ? 'Rejointe en cours...' : 'Rejoindre avec des jetons',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF3B82F6),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShareCard() {
    final betJoinCode = betData?['joinCode']?.toString() ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF10B981)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Inviter des amis',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          
          const SizedBox(height: 16),
          
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF374151),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Text(
                      'Code du pari: ',
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        betJoinCode.isNotEmpty ? betJoinCode : 'Code non disponible',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF10B981),
                          fontFamily: 'monospace',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (betJoinCode.isNotEmpty)
                      IconButton(
                        onPressed: () => _copyToClipboard(betJoinCode),
                        icon: const Icon(
                          Icons.copy,
                          color: Color(0xFF10B981),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Partagez ce code à 6 chiffres avec vos amis',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF9CA3AF),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 16),
          
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    setState(() {
                      showQRCode = !showQRCode;
                    });
                  },
                  icon: Icon(
                    showQRCode ? Icons.qr_code : Icons.qr_code_scanner,
                    color: Colors.white,
                  ),
                  label: Text(
                    showQRCode ? 'Masquer QR' : 'QR Code',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _copyToClipboard(betJoinCode),
                  icon: const Icon(
                    Icons.share,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'Copier',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF3B82F6),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ],
          ),
          
          if (showQRCode && betJoinCode.isNotEmpty) ...[
            const SizedBox(height: 20),
            Center(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: QrImageView(
                  data: betJoinCode,
                  version: QrVersions.auto,
                  size: 200.0,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text(
                'Scannez pour rejoindre le pari',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF9CA3AF),
                ),
              ),
            ),
          ],
        ],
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
              'Chargement du pari...',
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
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Retour',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _betSubscription?.cancel();
    _newMiseController.dispose();
    _animationController.dispose();
    super.dispose();
  }
}