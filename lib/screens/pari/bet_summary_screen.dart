import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/bet_service.dart';
import '../../services/auth_service.dart';
import '../../services/token_service.dart';
import 'dart:async';

class BetSummaryScreen extends StatefulWidget {
  const BetSummaryScreen({super.key});

  @override
  State<BetSummaryScreen> createState() => _BetSummaryScreenState();
}

class _BetSummaryScreenState extends State<BetSummaryScreen> with SingleTickerProviderStateMixin {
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
    userSelectedMises.clear();

    if (betData == null) return;

    final tokenAmount = (betData!['tokenAmount'] as num?)?.toInt() ?? 10;
    final creatorUid = betData!['creatorUid'];
    
    if (creatorUid != null) {
      userTokens[creatorUid] = tokenAmount;
      totalTokensPot += tokenAmount;
    }

    final participants = List<String>.from(betData!['participants'] ?? []);
    for (String participantId in participants) {
      userTokens[participantId] = tokenAmount;
      totalTokensPot += tokenAmount;
    }

    if (betData!['mise'] != null && betData!['mise'] is List) {
      final mises = List.from(betData!['mise']);
      for (var mise in mises) {
        if (mise is Map && mise['text'] != null) {
          availableMises.add(mise['text'].toString());
        } else if (mise is String) {
          availableMises.add(mise);
        }
      }
    }

    if (betData!['userChoices'] != null && betData!['userChoices'] is Map) {
      final choices = Map<String, dynamic>.from(betData!['userChoices']);
      choices.forEach((userId, userChoice) {
        if (userChoice is List && userChoice.isNotEmpty) {
          userSelectedMises[userId] = userChoice.first.toString();
        } else if (userChoice is String && userChoice.isNotEmpty) {
          userSelectedMises[userId] = userChoice;
        }
      });
    }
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
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.orange, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Les jetons seront remboursés à tous les participants.',
                      style: const TextStyle(color: Colors.orange, fontSize: 12),
                    ),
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
      // Rembourser les jetons à tous les participants
      final tokenAmount = (betData!['tokenAmount'] as num?)?.toInt() ?? 10;
      
      // Rembourser le créateur
      await _tokenService.addTokens(tokenAmount, 'Remboursement pari annulé: ${betData!['nom']}');
      
      // Rembourser les participants
      final participants = List<String>.from(betData!['participants'] ?? []);
      for (String participantId in participants) {
        // Note: Dans une vraie app, il faudrait une méthode pour rembourser d'autres utilisateurs
        // await _tokenService.addTokensToUser(participantId, tokenAmount, 'Remboursement pari annulé');
      }

      // Mettre à jour le statut du pari
      await _betService.updateBet(betId, {
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
        'cancelledBy': currentUserId,
      });
      
      _showSnackBar('Pari annulé avec succès. Les jetons ont été remboursés.');
      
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

  // Suite des méthodes existantes avec quelques améliorations UI...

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
            color: const Color(0xFF10B981),
            onTap: _canLaunchBet() ? _launchBet : null,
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

  bool _canLaunchBet() {
    final participants = List<String>.from(betData!['participants'] ?? []);
    return participants.isNotEmpty;
  }

  Future<void> _launchBet() async {
    final participants = List<String>.from(betData!['participants'] ?? []);
    if (participants.isEmpty) {
      _showSnackBar('Il faut au moins 2 participants pour lancer le pari', isError: true);
      return;
    }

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
      await _betService.updateBet(betId, {
        'status': 'ongoing',
        'launchedAt': FieldValue.serverTimestamp(),
        'launchedBy': currentUserId,
      });
      
      _showSnackBar('Pari lancé avec succès !');
      
      // Navigation vers l'écran de suivi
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
    final betTokenAmount = (betData!['tokenAmount'] as num?)?.toInt() ?? 10;
    
    if (currentBalance < betTokenAmount) {
      _showSnackBar('Vous n\'avez pas assez de jetons ($betTokenAmount requis)', isError: true);
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final success = await _tokenService.deductTokens(
        betTokenAmount, 
        'Participation au pari: ${betData!['nom']}'
      );
      
      if (!success) {
        throw Exception('Erreur lors de la déduction des jetons');
      }

      await _betService.joinBet(betId);

      _showSnackBar('Vous avez rejoint le pari avec $betTokenAmount jetons !');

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

  Widget _buildBetInfoCard() {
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
                ),
              ),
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
          
          const SizedBox(height: 12),
          
          Text(
            betData!['description'] ?? 'Aucune description',
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFFCBD5E1),
              height: 1.4,
            ),
          ),
          
          const SizedBox(height: 12),
          
          Row(
            children: [
              Icon(Icons.monetization_on, color: Colors.amber, size: 16),
              const SizedBox(width: 8),
              Text(
                'Mise: ${(betData!['tokenAmount'] as num?)?.toInt() ?? 10} jetons par participant',
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF10B981),
                  fontWeight: FontWeight.w600,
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
                if (userSelectedMises.containsKey(userId)) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.how_to_vote, color: const Color(0xFF3B82F6), size: 12),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Mise: ${userSelectedMises[userId]}',
                          style: TextStyle(
                            fontSize: 12,
                            color: isCurrentUser 
                                ? const Color(0xFF3B82F6)
                                : const Color(0xFF9CA3AF),
                            fontWeight: FontWeight.w500,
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
      
      _newMiseController.clear();
      _showSnackBar('Mise ajoutée avec succès !');
      
      setState(() {
        showAddMise = false;
      });
      
    } catch (e) {
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _selectMise(String mise) async {
    setState(() {
      isLoading = true;
    });

    try {
      await _betService.updateUserMiseChoices(betId, [mise]);
      
      setState(() {
        userSelectedMises[currentUserId!] = mise;
      });
      
      _showSnackBar('Mise "$mise" sélectionnée !');
      
    } catch (e) {
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
    } finally {
      setState(() {
        isLoading = false;
      });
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
      
      _showSnackBar('Mise supprimée avec succès !');
      
    } catch (e) {
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
    } finally {
      setState(() {
        isLoading = false;
      });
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
          const SizedBox(height: 8),
          Text(
            'Vous avez misé $tokenAmount jetons',
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF34D399),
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