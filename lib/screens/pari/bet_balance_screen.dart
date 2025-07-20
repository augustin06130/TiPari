import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/bet_service.dart';

class BetBalanceScreen extends StatefulWidget {
  const BetBalanceScreen({super.key});

  @override
  State<BetBalanceScreen> createState() => _BetBalanceScreenState();
}

class _BetBalanceScreenState extends State<BetBalanceScreen> with TickerProviderStateMixin {
  final BetService _betService = BetService();
  
  late String betId;
  bool isLoading = true;
  String? errorMessage;
  Map<String, dynamic>? betData;
  Map<String, String> userNames = {};
  String currencySymbol = '€';
  bool isCreator = false;
  String? currentUserId;
  
  // Données des balances
  Map<String, Map<String, double>> finalBalances = {};
  Map<String, double> userTotals = {};
  List<String> winningMises = [];
  
  // États UI
  bool _initialized = false;
  bool showCelebration = false;
  late AnimationController _celebrationController;
  late Animation<double> _bounceAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _celebrationController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
    
    _bounceAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _celebrationController,
      curve: Curves.elasticOut,
    ));
    
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _celebrationController,
      curve: Curves.easeIn,
    ));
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
      // Charger les données du pari
      final bet = await _betService.getBetById(betId);
      betData = bet.data() as Map<String, dynamic>;

      // Vérifier si l'utilisateur est le créateur
      isCreator = betData!['creatorUid'] == currentUserId;

      // Récupérer la devise
      if (betData!['deviseInfo'] != null && betData!['deviseInfo'] is Map) {
        currencySymbol = betData!['deviseInfo']['symbol'] ?? '€';
      }

      // Charger les balances finales
      if (betData!['finalBalances'] != null) {
        finalBalances = Map<String, Map<String, double>>.from(
          (betData!['finalBalances'] as Map).map((key, value) => 
            MapEntry(key, Map<String, double>.from(value)))
        );
      }

      // Charger les mises gagnantes
      if (betData!['winningMises'] != null) {
        winningMises = List<String>.from(betData!['winningMises']);
      }

      // Charger les montants totaux des utilisateurs
      await _loadUserTotals();

      // IMPORTANT: Forcer la mise à jour des noms AVANT de les charger
      await _betService.forceUpdateParticipantNames(betId);

      // Charger les noms d'utilisateurs
      await _loadUserNames();

      // Déclencher l'animation de célébration si c'est la première fois
      if (!showCelebration && _shouldShowCelebration()) {
        setState(() {
          showCelebration = true;
        });
        _celebrationController.forward();
      }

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

  bool _shouldShowCelebration() {
    // Montrer la célébration pour tous les participants la première fois
    return betData?['status'] == 'completed';
  }

  Future<void> _loadUserTotals() async {
    try {
      final allUserAmounts = await _betService.getAllUserMiseAmounts(betId);
      userTotals.clear();
      
      allUserAmounts.forEach((userId, amounts) {
        double total = amounts.values.fold(0.0, (sum, amount) => sum + amount);
        userTotals[userId] = total;
      });
    } catch (e) {
      print('Erreur lors du chargement des totaux: $e');
    }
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
      
      // Ajouter les utilisateurs présents dans finalBalances
      if (finalBalances.isNotEmpty) {
        finalBalances.forEach((debtorId, debts) {
          userIds.add(debtorId);
          for (var creditorId in debts.keys) {
            userIds.add(creditorId);
          }
        });
      }
      
      // Ajouter les utilisateurs présents dans userTotals
      userIds.addAll(userTotals.keys);
      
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
      userIds.addAll(userTotals.keys);
      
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

  // Calculer qui doit de l'argent et qui en reçoit
  Map<String, dynamic> _calculateBalanceSummary() {
    Map<String, double> netBalances = {};
    List<String> debtors = [];
    List<String> creditors = [];
    
    // Calculer la balance nette pour chaque utilisateur
    finalBalances.forEach((debtorId, debts) {
      debts.forEach((creditorId, amount) {
        netBalances[debtorId] = (netBalances[debtorId] ?? 0.0) - amount;
        netBalances[creditorId] = (netBalances[creditorId] ?? 0.0) + amount;
      });
    });

    // Séparer les débiteurs et créditeurs
    netBalances.forEach((userId, balance) {
      if (balance < 0) {
        debtors.add(userId);
      } else if (balance > 0) {
        creditors.add(userId);
      }
    });

    return {
      'netBalances': netBalances,
      'debtors': debtors,
      'creditors': creditors,
    };
  }

  // Obtenir le statut de l'utilisateur actuel
  String _getCurrentUserStatus() {
    if (currentUserId == null) return 'Neutre';
    
    final summary = _calculateBalanceSummary();
    final netBalances = summary['netBalances'] as Map<String, double>;
    final balance = netBalances[currentUserId] ?? 0.0;
    
    if (balance > 0) {
      return 'Gagnant';
    } else if (balance < 0) {
      return 'Perdant';
    } else {
      return 'Équilibre';
    }
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _showSnackBar('Copié dans le presse-papiers !');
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

  void _navigateToHome() {
    Navigator.pushNamedAndRemoveUntil(
      context,
      '/home',
      (route) => false,
    );
  }

  String _formatDate(dynamic timestamp) {
    if (timestamp == null) return '';
    
    try {
      if (timestamp is Timestamp) {
        final date = timestamp.toDate();
        return '${date.day}/${date.month}/${date.year} à ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
      }
      return '';
    } catch (e) {
      return '';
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
            _buildEnhancedHeader(),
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
                      if (showCelebration) ...[
                        _buildEnhancedCelebrationCard(),
                        const SizedBox(height: 20),
                      ],
                      _buildEnhancedCurrentUserStatusCard(),
                      const SizedBox(height: 20),
                      _buildEnhancedBalanceDetailCard(),
                      const SizedBox(height: 20),
                      _buildEnhancedTransactionSummaryCard(),
                      const SizedBox(height: 20),
                      _buildEnhancedActionButtons(),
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

  Widget _buildEnhancedHeader() {
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1F2937), Color(0xFF111827)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border(
          bottom: BorderSide(color: Color(0xFF374151), width: 1),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.arrow_back, color: Colors.white),
            ),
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
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      TextSpan(
                        text: 'Pari',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [const Color(0xFF00FFAA), const Color(0xFF10B981)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Résultats finaux',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.refresh, color: Color(0xFF10B981)),
                ),
                onPressed: _refreshUserNames,
                tooltip: 'Rafraîchir les noms',
              ),
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.home, color: Colors.white),
                ),
                onPressed: _navigateToHome,
                tooltip: 'Retour à l\'accueil',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEnhancedCelebrationCard() {
    return AnimatedBuilder(
      animation: _celebrationController,
      builder: (context, child) {
        return Transform.scale(
          scale: _bounceAnimation.value,
          child: Opacity(
            opacity: _fadeAnimation.value,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF00FFAA),
                    const Color(0xFF10B981),
                    const Color(0xFF059669),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF00FFAA).withOpacity(0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(Icons.celebration, color: Colors.white, size: 32),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Text(
                          'Pari terminé !',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          setState(() {
                            showCelebration = false;
                          });
                          _celebrationController.reverse();
                        },
                        icon: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.close, color: Colors.white, size: 20),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Le pari "${betData!['nom']}" a été clôturé avec succès. Voici les résultats finaux et les balances à régler.',
                      style: const TextStyle(
                        fontSize: 16,
                        color: Colors.white,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEnhancedCurrentUserStatusCard() {
    if (currentUserId == null) return Container();

    final summary = _calculateBalanceSummary();
    final netBalances = summary['netBalances'] as Map<String, double>;
    final currentUserBalance = netBalances[currentUserId] ?? 0.0;
    final status = _getCurrentUserStatus();
    
    Color statusColor;
    IconData statusIcon;
    String statusMessage;
    List<Color> gradientColors;

    if (currentUserBalance > 0) {
      statusColor = const Color(0xFF00FFAA);
      statusIcon = Icons.trending_up;
      statusMessage = 'Vous devez recevoir $currencySymbol${currentUserBalance.abs().toStringAsFixed(2)}';
      gradientColors = [const Color(0xFF064E3B), const Color(0xFF065F46)];
    } else if (currentUserBalance < 0) {
      statusColor = const Color(0xFFEF4444);
      statusIcon = Icons.trending_down;
      statusMessage = 'Vous devez payer $currencySymbol${currentUserBalance.abs().toStringAsFixed(2)}';
      gradientColors = [const Color(0xFF7F1D1D), const Color(0xFF991B1B)];
    } else {
      statusColor = const Color(0xFF6B7280);
      statusIcon = Icons.balance;
      statusMessage = 'Vous êtes à l\'équilibre';
      gradientColors = [const Color(0xFF374151), const Color(0xFF4B5563)];
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: statusColor, width: 2),
        boxShadow: [
          BoxShadow(
            color: statusColor.withOpacity(0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(statusIcon, color: statusColor, size: 36),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Votre statut : $status',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      statusMessage,
                      style: const TextStyle(
                        fontSize: 16,
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEnhancedBalanceDetailCard() {
    if (finalBalances.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF1F2937),
              const Color(0xFF374151),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF6B7280)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF6B7280).withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.balance, color: Color(0xFF6B7280), size: 48),
            ),
            const SizedBox(height: 20),
            const Text(
              'Équilibre parfait !',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Aucune transaction nécessaire',
              style: TextStyle(
                fontSize: 16,
                color: Color(0xFF9CA3AF),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF374151)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [const Color(0xFF00FFAA), const Color(0xFF10B981)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.account_balance, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 16),
              const Text(
                'Détail des balances',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          ...finalBalances.entries.map((entry) {
            final debtorId = entry.key;
            final debts = entry.value;
            final debtorName = _getUserDisplayName(debtorId);

            if (debts.isEmpty) return Container();

            return Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: debtorId == currentUserId 
                      ? [const Color(0xFF1E3A8A), const Color(0xFF3B82F6)]
                      : [const Color(0xFF374151), const Color(0xFF4B5563)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: debtorId == currentUserId 
                    ? Border.all(color: const Color(0xFF3B82F6), width: 2)
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: (debtorId == currentUserId 
                        ? const Color(0xFF3B82F6) 
                        : Colors.black).withOpacity(0.1),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: debtorId == currentUserId 
                                ? [const Color(0xFF3B82F6), const Color(0xFF1E40AF)]
                                : [const Color(0xFF6B7280), const Color(0xFF4B5563)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            debtorName[0].toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                debtorName,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: debtorId == currentUserId 
                                      ? const Color(0xFF60A5FA)
                                      : Colors.white,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (debtorId == currentUserId) ...[
                              const SizedBox(width: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF3B82F6),
                                  borderRadius: BorderRadius.circular(12),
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
                  const SizedBox(height: 16),
                  ...debts.entries.map((debtEntry) {
                    final creditorId = debtEntry.key;
                    final amount = debtEntry.value;
                    final creditorName = _getUserDisplayName(creditorId);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1F2937),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF374151)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444).withOpacity(0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.arrow_forward,
                              color: Color(0xFFEF4444),
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            'doit',
                            style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFF9CA3AF),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [const Color(0xFFEF4444), const Color(0xFFDC2626)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(20),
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
                          const SizedBox(width: 12),
                          const Text(
                            'à',
                            style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFF9CA3AF),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 12),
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
                          IconButton(
                            onPressed: () => _copyToClipboard(
                              '$debtorName doit $currencySymbol${amount.toStringAsFixed(2)} à $creditorName'
                            ),
                            icon: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF9CA3AF).withOpacity(0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.copy,
                                color: Color(0xFF9CA3AF),
                                size: 16,
                              ),
                            ),
                            tooltip: 'Copier cette transaction',
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildEnhancedTransactionSummaryCard() {
    final summary = _calculateBalanceSummary();
    final netBalances = summary['netBalances'] as Map<String, double>;
    final debtors = summary['debtors'] as List<String>;
    final creditors = summary['creditors'] as List<String>;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF374151)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [const Color(0xFF10B981), const Color(0xFF059669)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.summarize, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 16),
              const Text(
                'Résumé des transactions',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          
          if (debtors.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFEF4444).withOpacity(0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.trending_down, color: const Color(0xFFEF4444), size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        'Doivent de l\'argent :',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...debtors.map((userId) {
                    final userName = _getUserDisplayName(userId);
                    final amount = netBalances[userId]!.abs();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.remove_circle_outline,
                            color: Color(0xFFEF4444),
                            size: 16,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              userName,
                              style: TextStyle(
                                fontSize: 14,
                                color: userId == currentUserId 
                                    ? const Color(0xFF3B82F6)
                                    : Colors.white,
                                fontWeight: userId == currentUserId ? FontWeight.bold : FontWeight.normal,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$currencySymbol${amount.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          
          if (creditors.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF00FFAA).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF00FFAA).withOpacity(0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.trending_up, color: const Color(0xFF00FFAA), size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        'Vont recevoir de l\'argent :',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF00FFAA),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...creditors.map((userId) {
                    final userName = _getUserDisplayName(userId);
                    final amount = netBalances[userId]!;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.add_circle_outline,
                            color: Color(0xFF00FFAA),
                            size: 16,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              userName,
                              style: TextStyle(
                                fontSize: 14,
                                color: userId == currentUserId 
                                    ? const Color(0xFF3B82F6)
                                    : Colors.white,
                                fontWeight: userId == currentUserId ? FontWeight.bold : FontWeight.normal,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00FFAA),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$currencySymbol${amount.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
          
          if (debtors.isEmpty && creditors.isEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF374151),
                    const Color(0xFF4B5563),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6B7280).withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.balance, color: Color(0xFF6B7280), size: 32),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Aucune transaction nécessaire',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tous les participants sont à l\'équilibre',
                    style: TextStyle(
                      fontSize: 14,
                      color: Color(0xFF9CA3AF),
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

  Widget _buildEnhancedActionButtons() {
    return Column(
      children: [
        // Bouton partager les résultats amélioré
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [const Color(0xFF10B981), const Color(0xFF059669)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withOpacity(0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ElevatedButton.icon(
            onPressed: _shareResults,
            icon: const Icon(Icons.share, color: Colors.white, size: 24),
            label: const Text(
              'Partager les résultats',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(vertical: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),
        
        // Bouton retour à l'accueil amélioré
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFF374151),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF6B7280)),
          ),
          child: TextButton.icon(
            onPressed: _navigateToHome,
            icon: const Icon(Icons.home, color: Color(0xFF9CA3AF), size: 24),
            label: const Text(
              'Retour à l\'accueil',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Color(0xFF9CA3AF),
              ),
            ),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _shareResults() {
    try {
      final totalPot = userTotals.values.fold(0.0, (sum, amount) => sum + amount);
      
      String shareText = '🎯 Résultats du pari "${betData!['nom']}"\n\n';
      shareText += '🏆 Mises gagnantes: ${winningMises.join(", ")}\n';
      shareText += '💰 Pot total: $currencySymbol${totalPot.toStringAsFixed(2)}\n';
      shareText += '📅 Terminé le ${_formatDate(betData!['completedAt'])}\n\n';
      
      shareText += '💸 Transactions à effectuer:\n';
      
      bool hasTransactions = false;
      finalBalances.forEach((debtorId, debts) {
        debts.forEach((creditorId, amount) {
          final debtorName = _getUserDisplayName(debtorId);
          final creditorName = _getUserDisplayName(creditorId);
          shareText += '• $debtorName → $creditorName: $currencySymbol${amount.toStringAsFixed(2)}\n';
          hasTransactions = true;
        });
      });
      
      if (!hasTransactions) {
        shareText += '• Aucune transaction nécessaire - Équilibre parfait! 🎯\n';
      }
      
      shareText += '\n📱 Créé avec TiPari';
      
      _copyToClipboard(shareText);
      _showSnackBar('Résultats copiés dans le presse-papiers !');
    } catch (e) {
      _showSnackBar('Erreur lors du partage: $e', isError: true);
    }
  }

  Widget _buildLoadingScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF1F2937),
                    const Color(0xFF374151),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                strokeWidth: 4,
              ),
            ),
            const SizedBox(height: 32),
            const Text(
              'Chargement des résultats...',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Calcul des balances en cours',
              style: TextStyle(
                color: Color(0xFF9CA3AF),
                fontSize: 14,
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
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.red),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withOpacity(0.2),
                      blurRadius: 15,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.error_outline,
                  color: Colors.red,
                  size: 64,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                errorMessage ?? 'Une erreur est survenue',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF6B7280),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6B7280).withOpacity(0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      onPressed: _navigateToHome,
                      icon: const Icon(Icons.home, color: Colors.white),
                      label: const Text(
                        'Retour à l\'accueil',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [const Color(0xFF10B981), const Color(0xFF059669)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withOpacity(0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      onPressed: _loadBetData,
                      icon: const Icon(Icons.refresh, color: Colors.white),
                      label: const Text(
                        'Réessayer',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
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
    _celebrationController.dispose();
    super.dispose();
  }
}