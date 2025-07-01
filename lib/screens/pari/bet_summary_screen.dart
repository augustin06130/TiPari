import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/bet_service.dart';
import '../../services/auth_service.dart';
import 'dart:async'; // Ajout pour Timer

class BetSummaryScreen extends StatefulWidget {
  const BetSummaryScreen({Key? key}) : super(key: key);

  @override
  State<BetSummaryScreen> createState() => _BetSummaryScreenState();
}

class _BetSummaryScreenState extends State<BetSummaryScreen> {
  final BetService _betService = BetService();
  final AuthService _authService = AuthService();
  
  late String betId;
  bool isLoading = true;
  String? errorMessage;
  Map<String, dynamic>? betData;
  Map<String, String> userNames = {}; // Cache des noms d'utilisateurs
  String currencySymbol = '€';
  bool isCreator = false;
  String? currentUserId;
  
  // Données calculées
  Map<String, Map<String, double>> allUserAmounts = {};
  Map<String, double> userTotals = {};
  Map<String, List<String>> allUserChoices = {};
  double totalPot = 0.0;
  
  // États UI
  bool _initialized = false;
  bool showQRCode = false;
  bool showAddMise = false;
  bool showEditAmounts = false;
  final TextEditingController _newMiseController = TextEditingController();
  final TextEditingController _newAmountController = TextEditingController();
  Map<String, TextEditingController> _amountControllers = {};

  // AJOUT : Variables pour l'auto-refresh
  Timer? _refreshTimer;
  StreamSubscription<DocumentSnapshot>? _betSubscription;
  bool _isRefreshing = false;
  DateTime _lastRefresh = DateTime.now();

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
        _setupAutoRefresh(); // AJOUT : Configuration de l'auto-refresh
      }
    }
  }

  // NOUVEAU : Configuration de l'auto-refresh
  void _setupAutoRefresh() {
    // 1. Écoute en temps réel des changements du pari via Firestore
    _betSubscription = FirebaseFirestore.instance
        .collection('paris')
        .doc(betId)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists && mounted) {
        _handleBetDataUpdate(snapshot);
      }
    }, onError: (error) {
      print('Erreur lors de l\'écoute des changements: $error');
    });

    // 2. Timer de sauvegarde pour refresh périodique (toutes les 30 secondes)
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (mounted && !_isRefreshing) {
        _performPeriodicRefresh();
      }
    });
  }

  // NOUVEAU : Gestion des mises à jour en temps réel
  void _handleBetDataUpdate(DocumentSnapshot snapshot) async {
    if (_isRefreshing) return; // Éviter les conflits

    try {
      final newBetData = snapshot.data() as Map<String, dynamic>?;
      if (newBetData == null) return;

      // Vérifier s'il y a eu des changements significatifs
      bool shouldFullRefresh = false;

      // Comparer les participants
      final currentParticipants = List<String>.from(betData?['participants'] ?? []);
      final newParticipants = List<String>.from(newBetData['participants'] ?? []);
      if (currentParticipants.length != newParticipants.length) {
        shouldFullRefresh = true;
      }

      // Comparer les mises
      final currentMises = betData?['mise'] as List?;
      final newMises = newBetData['mise'] as List?;
      if ((currentMises?.length ?? 0) != (newMises?.length ?? 0)) {
        shouldFullRefresh = true;
      }

      // Comparer le statut
      if (betData?['status'] != newBetData['status']) {
        shouldFullRefresh = true;
      }

      // Mettre à jour betData
      setState(() {
        betData = newBetData;
      });

      if (shouldFullRefresh) {
        print('Changement détecté, rechargement complet...');
        _performFullRefresh();
      }

    } catch (e) {
      print('Erreur lors de la mise à jour en temps réel: $e');
    }
  }

  // NOUVEAU : Refresh périodique léger
  void _performPeriodicRefresh() async {
    if (!mounted || _isRefreshing) return;

    // Éviter les refresh trop fréquents
    if (DateTime.now().difference(_lastRefresh).inSeconds < 15) {
      return;
    }

    print('Refresh périodique des montants...');
    _lastRefresh = DateTime.now();

    try {
      // Recharger uniquement les montants et choix (plus léger)
      final newAllUserAmounts = await _betService.getAllUserMiseAmounts(betId);
      final newAllUserChoices = await _betService.getAllUserMiseChoices(betId);

      if (mounted) {
        setState(() {
          allUserAmounts = newAllUserAmounts;
          allUserChoices = newAllUserChoices;
        });
        _calculateTotals();
      }
    } catch (e) {
      print('Erreur lors du refresh périodique: $e');
    }
  }

  // NOUVEAU : Refresh complet
  void _performFullRefresh() async {
    if (!mounted || _isRefreshing) return;

    _isRefreshing = true;
    print('Refresh complet en cours...');

    try {
      // Recharger toutes les données
      await _loadUserNames();
      allUserAmounts = await _betService.getAllUserMiseAmounts(betId);
      allUserChoices = await _betService.getAllUserMiseChoices(betId);
      _calculateTotals();
      _initializeAmountControllers();

      if (mounted) {
        setState(() {
          // Force rebuild
        });
      }
    } catch (e) {
      print('Erreur lors du refresh complet: $e');
    } finally {
      _isRefreshing = false;
    }
  }

  // NOUVEAU : Méthode pour refresh manuel
  Future<void> _manualRefresh() async {
    if (_isRefreshing) return;

    setState(() {
      _isRefreshing = true;
    });

    try {
      await _loadBetData();
      _showSnackBar('Données mises à jour !');
    } catch (e) {
      _showSnackBar('Erreur lors de la mise à jour: $e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
        });
      }
    }
  }

  Future<void> _loadBetData() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      // Charger les données du pari via BetService
      final bet = await _betService.getBetById(betId);
      betData = bet.data() as Map<String, dynamic>;

      // Vérifier si l'utilisateur est le créateur
      isCreator = betData!['creatorUid'] == currentUserId;

      // Récupérer la devise - CORRECTION: Gérer le cas où deviseInfo n'existe pas
      if (betData!['deviseInfo'] != null && betData!['deviseInfo'] is Map) {
        currencySymbol = betData!['deviseInfo']['symbol'] ?? '€';
      } else {
        currencySymbol = '€'; // Valeur par défaut
      }

      // CHANGEMENT 1: Charger les noms AVANT les montants et choix
      await _loadUserNames();

      // Charger tous les montants et choix via BetService
      allUserAmounts = await _betService.getAllUserMiseAmounts(betId);
      allUserChoices = await _betService.getAllUserMiseChoices(betId);

      // Calculer les totaux
      _calculateTotals();

      // Initialiser les contrôleurs de montants pour l'utilisateur actuel
      _initializeAmountControllers();

      // Ajouter le pari à l'historique après avoir chargé toutes les données
      await _addBetToHistory();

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

  void _initializeAmountControllers() {
    // Nettoyer les anciens contrôleurs
    _amountControllers.forEach((_, controller) => controller.dispose());
    _amountControllers.clear();
    
    final userAmounts = allUserAmounts[currentUserId] ?? {};
    
    userAmounts.forEach((mise, amount) {
      _amountControllers[mise] = TextEditingController(
        text: amount.toStringAsFixed(2)
      );
    });
  }

  void _calculateTotals() {
    userTotals.clear();
    totalPot = 0.0;

    allUserAmounts.forEach((userId, amounts) {
      double userTotal = amounts.values.fold(0.0, (sum, amount) => sum + amount);
      userTotals[userId] = userTotal;
      totalPot += userTotal;
    });
  }

  Future<void> _loadUserNames() async {
    try {
      // CORRECTION: S'assurer que betData est disponible
      if (betData == null) {
        print('betData est null, impossible de charger les noms');
        return;
      }

      // Collecter tous les UIDs nécessaires
      Set<String> userIds = {};
      
      // Ajouter le créateur
      if (betData!['creatorUid'] != null && betData!['creatorUid'].toString().isNotEmpty) {
        userIds.add(betData!['creatorUid']);
        print('Ajout du créateur: ${betData!['creatorUid']}'); // Debug
      }
      
      // Ajouter les participants
      if (betData!['participants'] != null) {
        final participants = List<String>.from(betData!['participants'] ?? []);
        userIds.addAll(participants);
        print('Ajout des participants: $participants'); // Debug
      }

      print('Total des UIDs à charger: ${userIds.length}'); // Debug

      if (userIds.isNotEmpty) {
        // CHANGEMENT 3: Utiliser la version optimisée de getUserNamesByUids
        final loadedUserNames = await _betService.getUserNamesByUidsOptimized(userIds.toList());
        
        setState(() {
          userNames = loadedUserNames;
        });
        
        print('Noms chargés: $userNames'); // Debug
      } else {
        print('Aucun UID à charger'); // Debug
      }

    } catch (e) {
      print('Erreur lors du chargement des noms: $e');
      // En cas d'erreur, garder les noms existants
    }
  }

  Future<void> _refreshUserNames() async {
    await _loadUserNames();
  }

  // Ajouter le pari à l'historique de l'utilisateur
  Future<void> _addBetToHistory() async {
    try {
      if (currentUserId == null) return;

      // Attendre que betData soit chargé
      if (betData == null) {
        // Attendre un peu et réessayer
        await Future.delayed(const Duration(milliseconds: 500));
        if (betData == null) return;
      }

      // Préparer les informations du pari pour l'historique
      Map<String, dynamic> betInfo = {
        'nom': betData!['nom'] ?? 'Pari',
        'description': betData!['description'] ?? '',
        'theme': betData!['theme'],
        'status': betData!['status'] ?? 'active',
        'joinCode': betData!['joinCode'] ?? '',
        'creatorUid': betData!['creatorUid'],
        'isCreator': isCreator,
        'role': isCreator ? 'creator' : 'participant',
      };

      // Ajouter à l'historique via AuthService
      await _authService.addBetToHistory(currentUserId!, betId, betInfo);
      print('Pari ajouté à l\'historique utilisateur');
    } catch (e) {
      print('Erreur lors de l\'ajout à l\'historique: $e');
      // Ne pas afficher d'erreur à l'utilisateur car ce n'est pas critique
    }
  }

  String _getBetJoinCode() {
    // Utiliser le joinCode stocké dans Firebase via BetService
    return betData?['joinCode']?.toString() ?? '';
  }

  Future<void> _addNewMise() async {
    final miseText = _newMiseController.text.trim();
    final amountText = _newAmountController.text.trim();
    
    if (miseText.isEmpty) {
      _showSnackBar('Veuillez saisir une mise', isError: true);
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      // Ajouter la mise via BetService
      await _betService.addMiseToBet(betId, miseText);
      
      // Si un montant est spécifié, l'ajouter
      if (amountText.isNotEmpty) {
        final amount = double.tryParse(amountText);
        if (amount != null && amount > 0) {
          // Récupérer les montants actuels de l'utilisateur via BetService
          final currentAmounts = await _betService.getUserMiseAmounts(betId);
          currentAmounts[miseText] = amount;
          
          // Mettre à jour les montants via BetService
          await _betService.updateUserMiseAmounts(betId, currentAmounts);
        }
      }
      
      _newMiseController.clear();
      _newAmountController.clear();
      _showSnackBar('Mise ajoutée avec succès !');
      
      // MODIFICATION : Pas besoin de recharger manuellement, l'auto-refresh va s'en charger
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

  Future<void> _deleteMise(String mise) async {
    // Confirmer la suppression
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        title: const Text('Supprimer la mise', style: TextStyle(color: Colors.white)),
        content: Text(
          'Êtes-vous sûr de vouloir supprimer la mise "$mise" ?\n\nCela supprimera aussi tous les montants associés de tous les utilisateurs.',
          style: const TextStyle(color: Color(0xFFCBD5E1)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler', style: TextStyle(color: Color(0xFF9CA3AF))),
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
      // Récupérer toutes les mises actuelles via BetService
      final allMises = await _betService.getBetMises(betId);
      
      // Supprimer la mise spécifiée
      final updatedMises = allMises.where((m) => m['text'] != mise).toList();
      
      // Mettre à jour Firebase avec les mises via BetService
      await _betService.updateBetMises(betId, updatedMises);
      
      // Supprimer les montants associés à cette mise pour tous les utilisateurs
      await _removeAmountsForMise(mise);
      
      _showSnackBar('Mise supprimée avec succès !');
      // MODIFICATION : Pas besoin de recharger manuellement
      
    } catch (e) {
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _removeAmountsForMise(String mise) async {
    try {
      // Récupérer tous les montants actuels via BetService
      final allAmounts = await _betService.getAllUserMiseAmounts(betId);
      
      // Supprimer la mise de tous les utilisateurs
      bool hasChanges = false;
      allAmounts.forEach((userId, userAmounts) {
        if (userAmounts.containsKey(mise)) {
          userAmounts.remove(mise);
          hasChanges = true;
        }
      });
      
      if (hasChanges) {
        // Mettre à jour les montants pour l'utilisateur actuel seulement
        // (limitation actuelle du BetService)
        if (allAmounts.containsKey(currentUserId)) {
          await _betService.updateUserMiseAmounts(betId, allAmounts[currentUserId]!);
        }
      }
    } catch (e) {
      print('Erreur lors de la suppression des montants: $e');
    }
  }

  Future<void> _launchBet() async {
    // Vérifier que toutes les conditions sont remplies
    final validationResult = _validateBetReadyToLaunch();
    if (!validationResult['isValid']) {
      _showSnackBar(validationResult['message'], isError: true);
      return;
    }

    // Confirmer le lancement
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        title: const Text('Lancer le pari', style: TextStyle(color: Colors.white)),
        content: const Text(
          'Êtes-vous sûr de vouloir lancer ce pari ?\n\nUne fois lancé :\n• Le pari passera en cours\n• Plus de modifications des mises possibles\n• Les participants pourront suivre le déroulement',
          style: TextStyle(color: Color(0xFFCBD5E1)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler', style: TextStyle(color: Color(0xFF9CA3AF))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFF00FFAA)),
            child: const Text('Lancer le pari'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      isLoading = true;
    });

    try {
      // Utiliser BetService pour mettre à jour le pari
      await _betService.updateBet(betId, {
        'status': 'ongoing',
        'launchedAt': FieldValue.serverTimestamp(),
        'launchedBy': currentUserId,
      });
      
      // Mettre à jour le statut dans l'historique de tous les participants
      await _updateBetStatusInAllHistories('ongoing');
      
      _showSnackBar('Pari lancé avec succès !');
      
      // Naviguer vers l'écran de suivi du pari
      Navigator.pushNamed(
        context, 
        '/bet_tracking',
        arguments: {'betId': betId},
      );
      
    } catch (e) {
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
      setState(() {
        isLoading = false;
      });
    }
  }

  // Valider que le pari est prêt à être lancé
  Map<String, dynamic> _validateBetReadyToLaunch() {
    // Vérifier qu'il y a au moins une mise
    if (betData?['mise'] == null || (betData!['mise'] as List).isEmpty) {
      return {
        'isValid': false,
        'message': 'Il faut au moins une mise pour lancer le pari'
      };
    }

    // Vérifier qu'il y a au moins 2 participants (créateur + 1)
    final participants = List<String>.from(betData!['participants'] ?? []);
    if (participants.length < 1) {
      return {
        'isValid': false,
        'message': 'Il faut au moins 2 participants pour lancer le pari'
      };
    }

    // Vérifier que le créateur a fait au moins une mise avec montant
    final creatorAmounts = allUserAmounts[betData!['creatorUid']] ?? {};
    if (creatorAmounts.isEmpty) {
      return {
        'isValid': false,
        'message': 'Le créateur doit faire au moins une mise avec un montant'
      };
    }

    // Vérifier qu'au moins un participant a fait une mise avec montant
    bool hasParticipantWithAmount = false;
    for (String participantId in participants) {
      final participantAmounts = allUserAmounts[participantId] ?? {};
      if (participantAmounts.isNotEmpty) {
        hasParticipantWithAmount = true;
        break;
      }
    }

    if (!hasParticipantWithAmount) {
      return {
        'isValid': false,
        'message': 'Au moins un participant doit faire une mise avec un montant'
      };
    }

    return {
      'isValid': true,
      'message': 'Le pari est prêt à être lancé'
    };
  }

  Future<void> _updateUserAmounts() async {
    try {
      Map<String, double> updatedAmounts = {};
      
      // Récupérer les montants depuis les contrôleurs
      _amountControllers.forEach((mise, controller) {
        final amount = double.tryParse(controller.text);
        if (amount != null && amount >= 0) {
          updatedAmounts[mise] = amount;
        }
      });

      // Mettre à jour via BetService
      await _betService.updateUserMiseAmounts(betId, updatedAmounts);
      
      _showSnackBar('Montants mis à jour avec succès !');
      // MODIFICATION : Pas besoin de recharger manuellement
      
      setState(() {
        showEditAmounts = false;
      });
    } catch (e) {
      _showSnackBar('Erreur: ${e.toString()}', isError: true);
    }
  }

  // Mettre à jour le statut du pari dans l'historique de tous les participants
  Future<void> _updateBetStatusInAllHistories(String newStatus) async {
    try {
      // Collecter tous les UIDs (créateur + participants)
      Set<String> allUserIds = {};
      
      if (betData!['creatorUid'] != null) {
        allUserIds.add(betData!['creatorUid']);
      }
      
      final participants = List<String>.from(betData!['participants'] ?? []);
      allUserIds.addAll(participants);

      // Mettre à jour l'historique pour chaque utilisateur
      for (String userId in allUserIds) {
        try {
          await _authService.updateBetStatusInHistory(userId, betId, newStatus);
        } catch (e) {
          print('Erreur mise à jour historique pour $userId: $e');
          // Continuer même en cas d'erreur pour un utilisateur
        }
      }
    } catch (e) {
      print('Erreur lors de la mise à jour des historiques: $e');
    }
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    _showSnackBar('Copié !');
  }

  void _navigateToHome() {
    Navigator.pushNamedAndRemoveUntil(
      context,
      '/home', // Assure-toi que cette route existe dans ton app
      (route) => false,
    );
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

  bool _isBetClosed() {
    final status = betData?['status'];
    return status == 'ongoing' || status == 'closed' || status == 'completed';
  }

  bool _isBetActive() {
    return betData?['status'] == 'active';
  }

  bool _isBetOngoing() {
    return betData?['status'] == 'ongoing';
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
      backgroundColor: const Color(0xFF111827), // gray-900
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            // Header MODIFIÉ avec indicateur de refresh
            _buildHeader(),
            
            // Contenu principal avec RefreshIndicator
            Expanded(
              child: RefreshIndicator(
                onRefresh: _manualRefresh,
                color: const Color(0xFF10B981),
                backgroundColor: const Color(0xFF1F2937),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(), // Permet le pull-to-refresh même si le contenu ne scroll pas
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Statut du pari et informations générales
                      _buildBetInfoCard(),
                      
                      const SizedBox(height: 16),
                      
                      // Code généré et statistiques
                      _buildStatsCard(),
                      
                      const SizedBox(height: 16),
                      
                      // Liste des participants et leurs mises
                      _buildParticipantsSection(),
                      
                      const SizedBox(height: 16),
                      
                      // Gestion des mises (si actif)
                      if (_isBetActive()) ...[
                        _buildMiseManagementSection(),
                        const SizedBox(height: 16),
                      ],
                      
                      // Actions du créateur
                      if (isCreator) ...[
                        _buildCreatorActions(),
                        const SizedBox(height: 16),
                      ],
                      
                      // QR Code et partage (si actif)
                      if (_isBetActive()) _buildShareSection(),
                      
                      // Bouton vers écran de suivi (si en cours)
                      if (_isBetOngoing()) _buildTrackingButton(),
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
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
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
                            color: Color(0xFF10B981), // green-500
                          ),
                        ),
                      ],
                    ),
                  ),
                  // AJOUT : Indicateur de refresh
                  if (_isRefreshing) ...[
                    const SizedBox(width: 8),
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // Bouton refresh manuel
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _isRefreshing ? null : _manualRefresh,
            tooltip: 'Actualiser',
          ),
          // Bouton pour retourner au home
          IconButton(
            // Suite du code après _buildHeader()...

            icon: const Icon(Icons.home, color: Colors.white),
            onPressed: _navigateToHome,
            tooltip: 'Retour à l\'accueil',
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
        color: const Color(0xFF1F2937), // gray-800
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isBetOngoing() 
              ? Colors.orange // orange si en cours
              : (_isBetClosed() 
                  ? (betData?['status'] == 'completed' 
                      ? const Color(0xFF00FFAA) // vert si terminé
                      : const Color(0xFFEF4444)) // rouge si clôturé
                  : const Color(0xFF10B981)), // vert si actif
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
                  color: _isBetOngoing() 
                      ? Colors.orange // orange si en cours
                      : (_isBetClosed() 
                          ? (betData?['status'] == 'completed' 
                              ? const Color(0xFF00FFAA) // vert si terminé
                              : const Color(0xFFEF4444)) // rouge si clôturé
                          : const Color(0xFF10B981)), // vert si actif
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _isBetOngoing() 
                      ? 'EN COURS'
                      : (_isBetClosed() 
                          ? (betData?['status'] == 'completed' ? 'TERMINÉ' : 'CLÔTURÉ')
                          : 'ACTIF'),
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
          
          if (betData!['theme'] != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.category,
                  color: Color(0xFF9CA3AF),
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  'Thème: ${betData!['theme']}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
              ],
            ),
          ],
          
          // AJOUT : Indicateur de dernière mise à jour
          if (!_isRefreshing && DateTime.now().difference(_lastRefresh).inSeconds > 5) ...[
            const SizedBox(height: 8),
            Text(
              'Dernière mise à jour : il y a ${DateTime.now().difference(_lastRefresh).inSeconds}s',
              style: const TextStyle(
                fontSize: 10,
                color: Color(0xFF6B7280),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatsCard() {
    final participantCount = (betData!['participants'] as List?)?.length ?? 0;
    final totalParticipants = participantCount + 1; // +1 pour le créateur
    final betJoinCode = _getBetJoinCode();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937), // gray-800
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF374151)),
      ),
      child: Column(
        children: [
          // Code de jointure
          Row(
            children: [
              const Icon(
                Icons.code,
                color: Color(0xFF10B981),
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'Code du pari: ',
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF9CA3AF),
                ),
              ),
              Text(
                betJoinCode.isNotEmpty ? betJoinCode : 'N/A',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF10B981),
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(width: 8),
              if (betJoinCode.isNotEmpty)
                GestureDetector(
                  onTap: () => _copyToClipboard(betJoinCode),
                  child: const Icon(
                    Icons.copy,
                    color: Color(0xFF10B981),
                    size: 16,
                  ),
                ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          // Statistiques
          Row(
            children: [
              Expanded(
                child: _buildStatItem('Participants', '$totalParticipants', Icons.people),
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

  Widget _buildParticipantsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Participants et leurs mises',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        
        const SizedBox(height: 12),
        
        // Créateur
        _buildParticipantCard(
          betData!['creatorUid'],
          userNames[betData!['creatorUid']] ?? 'Créateur',
          isCreator: true,
        ),
        
        // Participants
        ...((betData!['participants'] as List?) ?? []).map((participantId) {
          return _buildParticipantCard(
            participantId,
            userNames[participantId] ?? 'Participant',
          );
        }).toList(),
      ],
    );
  }

  // La méthode _buildParticipantCard reste identique à celle du code de base
  
  Widget _buildParticipantCard(String userId, String userName, {bool isCreator = false}) {
    final userAmounts = allUserAmounts[userId] ?? {};
    final userChoices = allUserChoices[userId] ?? [];
    final userTotal = userTotals[userId] ?? 0.0;
    final isCurrentUser = userId == currentUserId;

    // AMÉLIORATION 1: Gestion robuste du nom d'utilisateur
    String displayName = userName;
    if (displayName.isEmpty || displayName == 'Utilisateur') {
      // Essayer de récupérer le nom depuis les données du pari
      if (betData != null && betData!['participantNames'] != null) {
        final participantNames = Map<String, dynamic>.from(betData!['participantNames']);
        displayName = participantNames[userId]?.toString() ?? 'Utilisateur';
      }
      
      // Si c'est l'utilisateur actuel, utiliser son displayName
      if (isCurrentUser && _authService.currentUser?.displayName != null) {
        displayName = _authService.currentUser!.displayName!;
      }
      
      // Fallback: utiliser l'email si disponible
      if (displayName == 'Utilisateur' && isCreator && betData != null) {
        final creatorEmail = betData!['creatorEmail']?.toString();
        if (creatorEmail != null && creatorEmail.isNotEmpty) {
          displayName = creatorEmail.split('@')[0]; // Prendre la partie avant le @
        }
      }
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isCurrentUser 
            ? const Color(0xFF065F46) // green-800 pour l'utilisateur actuel
            : const Color(0xFF374151), // gray-700
        borderRadius: BorderRadius.circular(12),
        border: isCurrentUser 
            ? Border.all(color: const Color(0xFF10B981), width: 2)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête utilisateur
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: isCreator 
                    ? const Color(0xFF10B981) 
                    : const Color(0xFF6B7280),
                child: Text(
                  displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U',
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
                        Expanded(
                          child: Text(
                            displayName,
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
                        if (isCreator) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'CRÉATEUR',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                        if (isCurrentUser) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF3B82F6),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'VOUS',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Total: $currencySymbol${userTotal.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 14,
                              color: isCurrentUser 
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFF9CA3AF),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        // AMÉLIORATION 2: Afficher l'UID pour debug si le nom n'est pas disponible
                        if (displayName == 'Utilisateur') ...[
                          Text(
                            'ID: ${userId.substring(0, 8)}...',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFF6B7280),
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              // AMÉLIORATION 3: Bouton pour recharger le nom si nécessaire
              if (displayName == 'Utilisateur' && !isLoading) ...[
                IconButton(
                  onPressed: () async {
                    await _refreshUserNames();
                  },
                  icon: const Icon(
                    Icons.refresh,
                    color: Color(0xFF6B7280),
                    size: 16,
                  ),
                  tooltip: 'Recharger le nom',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                ),
              ],
            ],
          ),
          
          // Mises de l'utilisateur
          if (userAmounts.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(color: Color(0xFF4B5563)),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Mises avec montants:',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF9CA3AF),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (isCurrentUser && !_isBetClosed())
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        showEditAmounts = !showEditAmounts;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        showEditAmounts ? 'Terminer' : 'Modifier',
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ...userAmounts.entries.map((entry) {
              final mise = entry.key;
              final amount = entry.value;
              
              return Container(
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        mise,
                        style: TextStyle(
                          fontSize: 14,
                          color: isCurrentUser 
                              ? const Color(0xFF10B981)
                              : const Color(0xFFCBD5E1),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (isCurrentUser && showEditAmounts && !_isBetClosed()) ...[
                      SizedBox(
                        width: 80,
                        child: TextField(
                          controller: _amountControllers[mise] ?? TextEditingController(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            prefixText: currencySymbol,
                            prefixStyle: const TextStyle(
                              color: Color(0xFF10B981),
                              fontSize: 12,
                            ),
                            border: const OutlineInputBorder(),
                            enabledBorder: const OutlineInputBorder(
                              borderSide: BorderSide(color: Color(0xFF374151)),
                            ),
                            focusedBorder: const OutlineInputBorder(
                              borderSide: BorderSide(color: Color(0xFF10B981)),
                            ),
                          ),
                          onSubmitted: (_) => _updateUserAmounts(),
                        ),
                      ),
                    ] else ...[
                      Container(
                        constraints: const BoxConstraints(minWidth: 80),
                        child: Text(
                          '$currencySymbol${amount.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isCurrentUser 
                                ? const Color(0xFF10B981)
                                : Colors.white,
                          ),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
            if (isCurrentUser && showEditAmounts && !_isBetClosed()) ...[
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _updateUserAmounts,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  minimumSize: const Size(double.infinity, 32),
                ),
                child: const Text(
                  'Sauvegarder les montants',
                  style: TextStyle(fontSize: 12, color: Colors.white),
                ),
              ),
            ],
          ] else if (userChoices.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(color: Color(0xFF4B5563)),
            const SizedBox(height: 8),
            Text(
              'Mises sélectionnées sans montant: ${userChoices.join(", ")}',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF9CA3AF),
                fontStyle: FontStyle.italic,
              ),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              'Aucune mise enregistrée',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF9CA3AF),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMiseManagementSection() {
  // Récupérer les mises déjà sélectionnées par l'utilisateur
  final userSelectedMises = allUserAmounts[currentUserId]?.keys.toSet() ?? {};
  final userChoices = allUserChoices[currentUserId] ?? [];
  final allSelectedMises = {...userSelectedMises, ...userChoices};

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Text(
            'Gestion des mises',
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
              tooltip: 'Ajouter une nouvelle mise',
            ),
        ],
      ),
      
      const SizedBox(height: 12),
      
      // Formulaire d'ajout de mise
      if (showAddMise) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1F2937),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF10B981)),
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
                decoration: const InputDecoration(
                  hintText: 'Nom de la mise...',
                  hintStyle: TextStyle(color: Color(0xFF9CA3AF)),
                  border: OutlineInputBorder(),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF374151)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF10B981)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _newAmountController,
                style: const TextStyle(color: Colors.white),
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  hintText: 'Montant (optionnel)',
                  hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                  prefixText: '$currencySymbol',
                  prefixStyle: const TextStyle(color: Color(0xFF10B981)),
                  border: const OutlineInputBorder(),
                  enabledBorder: const OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF374151)),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF10B981)),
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
                          _newAmountController.clear();
                        });
                      },
                      child: const Text('Annuler'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _addNewMise,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                      ),
                      child: const Text('Ajouter', style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
      
      // Liste des mises existantes avec option de sélection et suppression
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _betService.getBetMises(betId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
              ),
            );
          }
          
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF374151),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Center(
                child: Text(
                  'Aucune mise disponible',
                  style: TextStyle(
                    color: Color(0xFF9CA3AF),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            );
          }
          
          final mises = snapshot.data!;
          
          return Column(
            children: [
              // Message d'instruction
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF374151).withOpacity(0.5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFF10B981).withOpacity(0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      color: Color(0xFF10B981),
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Cliquez sur une mise pour la sélectionner ou la désélectionner',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              
              // Liste des mises
              ...mises.map((mise) {
                final miseText = mise['text']?.toString() ?? '';
                final createdBy = mise['createdByName']?.toString() ?? 'Utilisateur';
                final isSelected = allSelectedMises.contains(miseText);
                final hasAmount = userSelectedMises.contains(miseText);
                
                return GestureDetector(
                  onTap: () async {
                    // Toggle la sélection de la mise
                    if (isSelected) {
                      // Désélectionner la mise
                      await _deselectMise(miseText);
                    } else {
                      // Sélectionner la mise
                      await _selectMise(miseText);
                    }
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSelected 
                          ? const Color(0xFF065F46) // Vert foncé si sélectionné
                          : const Color(0xFF374151), // Gris sinon
                      borderRadius: BorderRadius.circular(8),
                      border: isSelected 
                          ? Border.all(color: const Color(0xFF10B981), width: 2)
                          : null,
                    ),
                    child: Row(
                      children: [
                        // Icône de sélection
                        Container(
                          width: 24,
                          height: 24,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected 
                                ? const Color(0xFF10B981)
                                : const Color(0xFF1F2937),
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
                        
                        // Informations de la mise
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      miseText,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: isSelected 
                                            ? const Color(0xFF10B981)
                                            : Colors.white,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (isSelected && hasAmount) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        '$currencySymbol${allUserAmounts[currentUserId]![miseText]!.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Créée par: $createdBy',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isSelected 
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFF9CA3AF),
                                ),
                              ),
                            ],
                          ),
                        ),
                        
                        // Actions
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Bouton pour définir/modifier le montant (si sélectionné)
                            if (isSelected) ...[
                              IconButton(
                                onPressed: () async {
                                  await _showAmountDialog(miseText, hasAmount);
                                },
                                icon: Icon(
                                  hasAmount ? Icons.edit : Icons.attach_money,
                                  color: const Color(0xFF10B981),
                                  size: 20,
                                ),
                                tooltip: hasAmount 
                                    ? 'Modifier le montant'
                                    : 'Définir un montant',
                              ),
                            ],
                            
                            // Bouton supprimer (seulement pour le créateur)
                            if (isCreator)
                              IconButton(
                                onPressed: () => _deleteMise(miseText),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Color(0xFFEF4444),
                                  size: 20,
                                ),
                                tooltip: 'Supprimer la mise',
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ],
          );
        },
      ),
    ],
  );
}

// Nouvelle méthode pour sélectionner une mise
Future<void> _selectMise(String mise) async {
  try {
    // Ajouter la mise aux choix de l'utilisateur (sans montant pour commencer)
    final currentChoices = List<String>.from(allUserChoices[currentUserId] ?? []);
    if (!currentChoices.contains(mise)) {
      currentChoices.add(mise);
    }
    
    // Mettre à jour dans Firebase via BetService
    await _betService.updateUserMiseChoices(betId, currentChoices);
    
    // Mettre à jour l'état local immédiatement pour la réactivité
    setState(() {
      allUserChoices[currentUserId!] = currentChoices;
    });
    
    _showSnackBar('Mise "$mise" sélectionnée');
  } catch (e) {
    _showSnackBar('Erreur lors de la sélection: $e', isError: true);
  }
}

// Nouvelle méthode pour désélectionner une mise
Future<void> _deselectMise(String mise) async {
  try {
    // Retirer de la liste des choix
    final currentChoices = List<String>.from(allUserChoices[currentUserId] ?? []);
    currentChoices.remove(mise);
    await _betService.updateUserMiseChoices(betId, currentChoices);
    
    // Retirer aussi des montants si présent
    final currentAmounts = Map<String, double>.from(allUserAmounts[currentUserId] ?? {});
    if (currentAmounts.containsKey(mise)) {
      currentAmounts.remove(mise);
      await _betService.updateUserMiseAmounts(betId, currentAmounts);
    }
    
    // Mettre à jour l'état local
    setState(() {
      allUserChoices[currentUserId!] = currentChoices;
      allUserAmounts[currentUserId!] = currentAmounts;
      _calculateTotals();
    });
    
    _showSnackBar('Mise "$mise" désélectionnée');
  } catch (e) {
    _showSnackBar('Erreur lors de la désélection: $e', isError: true);
  }
}

// Nouvelle méthode pour afficher un dialogue pour définir/modifier le montant
Future<void> _showAmountDialog(String mise, bool hasExistingAmount) async {
  final controller = TextEditingController(
    text: hasExistingAmount 
        ? allUserAmounts[currentUserId]![mise]!.toStringAsFixed(2)
        : '',
  );
  
  final result = await showDialog<double?>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: const Color(0xFF1F2937),
      title: Text(
        hasExistingAmount ? 'Modifier le montant' : 'Définir un montant',
        style: const TextStyle(color: Colors.white),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Mise: "$mise"',
            style: const TextStyle(
              color: Color(0xFF10B981),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: controller,
            style: const TextStyle(color: Colors.white),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'Entrez le montant',
              hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
              prefixText: '$currencySymbol ',
              prefixStyle: const TextStyle(color: Color(0xFF10B981)),
              border: const OutlineInputBorder(),
              enabledBorder: const OutlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF374151)),
              ),
              focusedBorder: const OutlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF10B981)),
              ),
            ),
            onSubmitted: (value) {
              final amount = double.tryParse(value);
              Navigator.pop(context, amount);
            },
          ),
          const SizedBox(height: 8),
          const Text(
            'Laissez vide ou mettez 0 pour une mise sans montant',
            style: TextStyle(
              fontSize: 12,
              color: Color(0xFF9CA3AF),
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler', style: TextStyle(color: Color(0xFF9CA3AF))),
        ),
        TextButton(
          onPressed: () {
            final amount = double.tryParse(controller.text);
            Navigator.pop(context, amount);
          },
          style: TextButton.styleFrom(foregroundColor: const Color(0xFF10B981)),
          child: const Text('Confirmer'),
        ),
      ],
    ),
  );
  
  if (result != null) {
    controller.dispose();
    await _updateMiseAmount(mise, result);
  } else {
    controller.dispose();
  }
}

// Nouvelle méthode pour mettre à jour le montant d'une mise
Future<void> _updateMiseAmount(String mise, double amount) async {
  try {
    final currentAmounts = Map<String, double>.from(allUserAmounts[currentUserId] ?? {});
    
    if (amount > 0) {
      // Ajouter ou mettre à jour le montant
      currentAmounts[mise] = amount;
      
      // S'assurer que la mise est aussi dans les choix
      final currentChoices = List<String>.from(allUserChoices[currentUserId] ?? []);
      if (currentChoices.contains(mise)) {
        currentChoices.remove(mise); // Retirer des choix simples car elle a maintenant un montant
        await _betService.updateUserMiseChoices(betId, currentChoices);
      }
    } else {
      // Si montant = 0, retirer des montants mais garder dans les choix
      if (currentAmounts.containsKey(mise)) {
        currentAmounts.remove(mise);
        
        // Ajouter aux choix simples
        final currentChoices = List<String>.from(allUserChoices[currentUserId] ?? []);
        if (!currentChoices.contains(mise)) {
          currentChoices.add(mise);
          await _betService.updateUserMiseChoices(betId, currentChoices);
        }
      }
    }
    
    // Mettre à jour les montants
    await _betService.updateUserMiseAmounts(betId, currentAmounts);
    
    // Mettre à jour l'état local
    setState(() {
      allUserAmounts[currentUserId!] = currentAmounts;
      _calculateTotals();
    });
    
    _showSnackBar(
      amount > 0 
          ? 'Montant défini: $currencySymbol${amount.toStringAsFixed(2)}'
          : 'Montant retiré'
    );
  } catch (e) {
    _showSnackBar('Erreur lors de la mise à jour: $e', isError: true);
  }
}

  // Toutes les autres méthodes restent identiques...
  // [Inclure toutes les autres méthodes du code de base]

  Widget _buildCreatorActions() {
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
            'Actions du créateur',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          
          const SizedBox(height: 16),
          
          if (_isBetActive()) ...[
            // Bouton pour lancer le pari
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _launchBet,
                icon: const Icon(Icons.play_arrow, color: Colors.white),
                label: const Text(
                  'Lancer le pari',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            
            const SizedBox(height: 12),
            
            // Information sur le lancement
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF374151),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: Color(0xFF3B82F6),
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Prêt à lancer ?',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF9CA3AF),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _validateBetReadyToLaunch()['message'],
                          style: TextStyle(
                            fontSize: 11,
                            color: _validateBetReadyToLaunch()['isValid'] 
                                ? const Color(0xFF00FFAA) 
                                : const Color(0xFFEF4444),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_isBetOngoing()) ...[
            // Bouton pour aller au suivi
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pushNamed(
                    context, 
                    '/bet_tracking',
                    arguments: {'betId': betId},
                  );
                },
                icon: const Icon(Icons.visibility, color: Colors.white),
                label: const Text(
                  'Suivre le pari en cours',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            
            const SizedBox(height: 12),
            
            // Information sur le pari en cours
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF92400E).withOpacity(0.2), // orange foncé
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.timeline,
                    color: Colors.orange,
                    size: 24,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Pari en cours',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.orange,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Lancé le ${_formatDate(betData!['launchedAt'])}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFCBD5E1),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            // Message si déjà terminé ou clôturé
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: betData?['status'] == 'completed' 
                    ? const Color(0xFF064E3B) // vert foncé si terminé
                    : const Color(0xFF7F1D1D), // rouge foncé si clôturé
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: betData?['status'] == 'completed' 
                      ? const Color(0xFF00FFAA) 
                      : const Color(0xFFEF4444)
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    betData?['status'] == 'completed' ? Icons.check_circle : Icons.lock,
                    color: betData?['status'] == 'completed' 
                        ? const Color(0xFF00FFAA) 
                        : const Color(0xFFEF4444),
                    size: 24,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    betData?['status'] == 'completed' ? 'Pari terminé' : 'Pari clôturé',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: betData?['status'] == 'completed' 
                          ? const Color(0xFF00FFAA) 
                          : const Color(0xFFEF4444),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    betData?['status'] == 'completed' 
                        ? 'Terminé le ${_formatDate(betData!['completedAt'])}'
                        : 'Clôturé le ${_formatDate(betData!['closedAt'])}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFCBD5E1),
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

  // Widget pour le bouton de suivi du pari
  Widget _buildTrackingButton() {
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
          const Text(
            'Pari en cours',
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
              onPressed: () {
                Navigator.pushNamed(
                  context, 
                  '/bet_tracking',
                  arguments: {'betId': betId},
                );
              },
              icon: const Icon(Icons.timeline, color: Colors.white),
              label: const Text(
                'Suivre le déroulement',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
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
            child: const Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: Colors.orange,
                  size: 20,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Le pari est maintenant lancé ! Suivez son déroulement en temps réel.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF9CA3AF),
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

  Widget _buildShareSection() {
    final betJoinCode = _getBetJoinCode();
    final betJoinWebLink = 'https://tipari-e0742.web.app';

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
            'Inviter des participants',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          
          const SizedBox(height: 16),
          
          // Code de partage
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
                  'Code du pari',
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        betJoinCode.isNotEmpty ? betJoinCode : 'Code non disponible',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF10B981),
                          fontFamily: 'monospace',
                        ),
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
                  'Les autres peuvent rejoindre avec ce code à 6 chiffres',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 16),
          
          // Boutons d'action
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
                    showQRCode ? 'Masquer QR' : 'Afficher QR',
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
                  onPressed: () => _copyToClipboard(betJoinWebLink.isNotEmpty ? betJoinWebLink : betId),
                  icon: const Icon(
                    Icons.share,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'Copier Code',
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
          
          // QR Code
          if (showQRCode && betJoinWebLink.isNotEmpty) ...[
            const SizedBox(height: 20),
            Center(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: QrImageView(
                  data: betJoinWebLink, // QR Code contient le lien web
                  version: QrVersions.auto,
                  size: 200.0,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text(
                'Scannez ce code pour rejoindre le pari',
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
              'Chargement...',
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

  @override
  void dispose() {
    // AJOUT : Nettoyer les ressources de l'auto-refresh
    _refreshTimer?.cancel();
    _betSubscription?.cancel();
    
    _newMiseController.dispose();
    _newAmountController.dispose();
    // Nettoyer tous les contrôleurs d'amount
    _amountControllers.forEach((_, controller) => controller.dispose());
    super.dispose();
  }
}