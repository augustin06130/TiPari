import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:pie_chart/pie_chart.dart';
import 'dart:async';
import '../services/auth_service.dart';
import '../services/bet_service.dart';
import '../background/background_widget.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/profile_service.dart';
import '../services/token_service.dart';
import '../services/ads_service.dart';
import '../widget/token_widget.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final AuthService _authService = AuthService();
  final BetService _betService = BetService();
  final TokenService _tokenService = TokenService(); // NOUVEAU
  final AdService _adService = AdService();
  
  // Variables pour les statistiques
  int totalBets = 0;
  int wonBets = 0;
  int lostBets = 0;
  int activeBets = 0;
  int ongoingBets = 0;
  int completedBets = 0;
  int cancelledBets = 0;
  bool isLoadingStats = true;
  String? statsErrorMessage;

  // Variables pour l'historique
  List<Map<String, dynamic>> userBetHistory = [];
  bool isLoadingHistory = true;
  String? historyErrorMessage;

  // Variables pour la mise à jour automatique
  Timer? _refreshTimer;
  StreamSubscription? _authStateSubscription;
  String? _currentUserId;
  bool _isDisposed = false;
  DateTime? _lastUpdate;
  DateTime? _lastSyncCheck;

  String? userName;
  bool isLoadingUserName = true;

  int currentTokens = 0;
  bool isLoadingTokens = true;
  StreamSubscription? _tokenSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setupAutoUpdate();
    _loadUserData();
    _initializeTokenSystem();
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _cleanupSubscriptions();
    _tokenSubscription?.cancel();
    _adService.dispose();
    super.dispose();
  }

  // NOUVELLE MÉTHODE: Initialiser le système de jetons
  void _initializeTokenSystem() async {
    try {
      // Initialiser le service de pubs
      await _adService.initialize();
      
      // NOUVEAU: Vérifier l'intégrité des jetons au démarrage
      await _verifyTokenIntegrity();
      
      // Écouter les changements de jetons en temps réel
      _tokenSubscription = _tokenService.watchTokenBalance().listen((tokens) {
        if (!_isDisposed) {
          setState(() {
            currentTokens = tokens;
            isLoadingTokens = false;
          });
        }
      });

      // Réclamer le bonus quotidien si possible
      await _claimDailyBonusIfAvailable();
    } catch (e) {
      print('Erreur lors de l\'initialisation du système de jetons: $e');
    }
  }

  Future<void> _verifyTokenIntegrity() async {
    try {
      print('🔍 Vérification de l\'intégrité des jetons...');
      
      final result = await _tokenService.verifyAndFixTokenBalance();
      
      if (result['success'] == true) {
        if (result['fixed'] == true) {
          final oldBalance = result['oldBalance'] ?? 0;
          final newBalance = result['newBalance'] ?? 0;
          
          print('✅ Solde corrigé: $oldBalance → $newBalance');
          
          if (mounted) {
            setState(() {
              currentTokens = newBalance;
            });
            
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Solde de jetons corrigé: $newBalance jetons',
                ),
                backgroundColor: const Color(0xFF10B981),
                duration: const Duration(seconds: 3),
              ),
            );
          }
        } else {
          print('✅ Solde des jetons cohérent');
        }
      } else {
        print('❌ Erreur vérification: ${result['error']}');
      }
    } catch (e) {
      print('❌ Erreur vérification intégrité: $e');
    }
  }

  // NOUVELLE MÉTHODE: Réclamer le bonus quotidien
  Future<void> _claimDailyBonusIfAvailable() async {
    try {
      final claimed = await _tokenService.claimDailyLoginBonus();
      if (claimed) {
        await _tokenService.addTokens(
          TokenService.DAILY_LOGIN_TOKENS,
          'Bonus de connexion quotidienne'
        );
        
        if (mounted) {
          _showTokenReward(TokenService.DAILY_LOGIN_TOKENS, 'Bonus quotidien !');
        }
      }
    } catch (e) {
      print('Erreur bonus quotidien: $e');
    }
  }

  // NOUVELLE MÉTHODE: Afficher une récompense de jetons
  void _showTokenReward(int tokens, String title) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        title: Row(
          children: [
            Icon(Icons.celebration, color: Colors.amber, size: 28),
            const SizedBox(width: 12),
            Text(title, style: const TextStyle(color: Colors.white)),
          ],
        ),
        content: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF10B981)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.monetization_on, color: Colors.amber, size: 32),
                  const SizedBox(width: 8),
                  Text(
                    '+$tokens',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Jetons ajoutés à votre solde !',
                style: TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Super !', style: TextStyle(color: Color(0xFF10B981))),
          ),
        ],
      ),
    );
  }

  // Configuration de la mise à jour automatique
  void _setupAutoUpdate() {
    _currentUserId = _authService.currentUser?.uid;
    
    // Écouter les changements d'état d'authentification
    _authStateSubscription = _authService.authStateChanges.listen((user) {
      if (!_isDisposed) {
        if (user != null && user.uid != _currentUserId) {
          _currentUserId = user.uid;
          _loadUserData();
        } else if (user == null) {
          _currentUserId = null;
          _clearData();
        }
      }
    });

    // Timer pour actualiser automatiquement toutes les 30 secondes
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (!_isDisposed && _currentUserId != null) {
        _silentRefresh();
      }
    });
  }

  // Nettoyage des subscriptions
  void _cleanupSubscriptions() {
    _refreshTimer?.cancel();
    _authStateSubscription?.cancel();
  }

  // Vider les données lors de la déconnexion
  void _clearData() {
    if (!_isDisposed) {
      setState(() {
        totalBets = 0;
        activeBets = 0;
        ongoingBets = 0;
        completedBets = 0;
        cancelledBets = 0;
        userBetHistory = [];
        isLoadingStats = false;
        isLoadingHistory = false;
        statsErrorMessage = 'Utilisateur non connecté';
        historyErrorMessage = 'Utilisateur non connecté';
      });
    }
  }

  // Détecter quand l'app redevient active
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed && _currentUserId != null) {
      _silentRefresh();
    }
  }

  // Actualisation silencieuse (sans loader)
  Future<void> _silentRefresh() async {
    try {
      final currentUser = _authService.currentUser;
      if (currentUser != null && !_isDisposed) {
        print('🔄 Actualisation silencieuse en cours...');
        
        // Vérifier si une synchronisation est nécessaire
        await _checkAndSyncIfNeeded(currentUser.uid);
        
        // Recharger les données synchronisées
        await Future.wait([
          _loadSynchronizedHistory(currentUser.uid),
          _calculateRealTimeStats(currentUser.uid),
        ]);
        
        if (!_isDisposed) {
          setState(() {
            _lastUpdate = DateTime.now();
          });
        }
        
        print('✅ Actualisation silencieuse terminée');
      }
    } catch (e) {
      print('❌ Erreur lors de l\'actualisation silencieuse: $e');
    }
  }

  // Vérifier et synchroniser si nécessaire
  Future<void> _checkAndSyncIfNeeded(String uid) async {
    try {
      // Vérifier si une synchronisation est nécessaire (toutes les 5 minutes)
      if (_lastSyncCheck == null || 
          DateTime.now().difference(_lastSyncCheck!).inMinutes >= 5) {
        
        print('🔍 Vérification de la nécessité de synchronisation...');
        
        final shouldSync = await _authService.shouldSyncHistory(uid);
        if (shouldSync) {
          print('🔄 Synchronisation nécessaire, démarrage...');
          await _authService.syncHistoryWithFirestore(uid, _betService);
          print('✅ Synchronisation terminée');
        } else {
          print('ℹ️ Synchronisation non nécessaire');
        }
        
        _lastSyncCheck = DateTime.now();
      }
    } catch (e) {
      print('❌ Erreur lors de la vérification de synchronisation: $e');
    }
  }

  // Charger l'historique synchronisé
  Future<void> _loadSynchronizedHistory(String uid) async {
    try {
      print('📚 Chargement de l\'historique synchronisé...');
      
      final history = await _authService.getUserBetHistory(uid);
      
      if (!_isDisposed) {
        setState(() {
          userBetHistory = history;
          isLoadingHistory = false;
          historyErrorMessage = null;
        });
      }
      
      print('✅ Historique chargé: ${history.length} éléments');
    } catch (e) {
      print('❌ Erreur lors du chargement de l\'historique: $e');
      if (!_isDisposed) {
        setState(() {
          isLoadingHistory = false;
          historyErrorMessage = 'Erreur lors du chargement de l\'historique';
        });
      }
    }
  }

  Future<void> _calculateRealTimeStats(String uid) async {
  try {
    print('📊 Calcul des statistiques de paris en temps réel...');
    
    final stats = await _betService.getUserBettingStats(uid);
    
    if (!_isDisposed) {
      setState(() {
        totalBets = stats['totalBets'] ?? 0;
        wonBets = stats['wonBets'] ?? 0;
        lostBets = stats['lostBets'] ?? 0;
        isLoadingStats = false;
        statsErrorMessage = null;
      });
    }    
    print('✅ Statistiques de paris calculées: Total=$totalBets, Gagnés=$wonBets, Perdus=$lostBets');
  } catch (e) {
    print('❌ Erreur lors du calcul des statistiques de paris: $e');
    if (!_isDisposed) {
      setState(() {
        isLoadingStats = false;
        statsErrorMessage = 'Erreur lors du calcul des statistiques de paris';
      });
    }
  }
}

  // Chargement initial complet des données
  Future<void> _loadUserData() async {
    if (_isDisposed) return;
    
    setState(() {
      isLoadingStats = true;
      isLoadingHistory = true;
      statsErrorMessage = null;
      historyErrorMessage = null;
      _lastUpdate = DateTime.now();
      isLoadingUserName = true;
    });

    try {
      final currentUser = _authService.currentUser;
      if (currentUser != null) {
        _currentUserId = currentUser.uid;
        
        print('🚀 Chargement initial des données pour: ${currentUser.uid}');
        
        // Récupérer le nom Firestore
        final profile = await ProfileService().getUserProfile();
        setState(() {
          userName = profile['name'] ?? "Utilisateur";
          isLoadingUserName = false;
        });
        
        // ÉTAPE 1: Synchronisation complète avec Firebase
        print('🔄 Synchronisation complète avec Firebase...');
        await _authService.syncHistoryWithFirestore(currentUser.uid, _betService);
        
        // ÉTAPE 2: Charger les données synchronisées
        await Future.wait([
          _loadSynchronizedHistory(currentUser.uid),
          _calculateRealTimeStats(currentUser.uid),
        ]);
        
        _lastSyncCheck = DateTime.now();
        print('✅ Chargement initial terminé');
      } else {
        _clearData();
      }
    } catch (e) {
      print('❌ Erreur lors du chargement des données: $e');
      if (!_isDisposed) {
        setState(() {
          isLoadingStats = false;
          isLoadingHistory = false;
          statsErrorMessage = 'Erreur lors du chargement: ${e.toString()}';
          historyErrorMessage = 'Erreur lors du chargement: ${e.toString()}';
        });
      }
    }
  }

  // Actualisation manuelle avec synchronisation complète
  Future<void> _forceRefresh() async {
    print('🔄 Actualisation manuelle forcée...');
    
    try {
      final currentUser = _authService.currentUser;
      if (currentUser != null) {
        // Force une synchronisation complète
        await _authService.syncHistoryWithFirestore(currentUser.uid, _betService);
        _lastSyncCheck = DateTime.now();
      }
    } catch (e) {
      print('❌ Erreur lors de la synchronisation forcée: $e');
    }
    
    // Recharger toutes les données
    await _loadUserData();
  }

  // Méthode appelée quand on revient d'un autre écran
  void _onReturnFromScreen() {
    print('🔙 Retour d\'un autre écran, actualisation...');
    _silentRefresh();
  }

  // DataMap pour le graphique en secteurs
  Map<String, double> get dataMap {
    if (totalBets == 0) {
      return {'Aucun pari': 1.0};
    }
    
    Map<String, double> map = {};
    if (activeBets > 0) map['Actifs'] = activeBets.toDouble();
    if (ongoingBets > 0) map['En cours'] = ongoingBets.toDouble();
    if (completedBets > 0) map['Terminés'] = completedBets.toDouble();
    if (cancelledBets > 0) map['Annulés'] = cancelledBets.toDouble();
    
    return map;
  }

  // Couleurs pour le graphique
  List<Color> get colorList {
    if (totalBets == 0) {
      return [Colors.grey];
    }
    
    List<Color> colors = [];
    if (activeBets > 0) colors.add(const Color(0xFF10B981));
    if (ongoingBets > 0) colors.add(Colors.orange);
    if (completedBets > 0) colors.add(const Color(0xFF00FFAA));
    if (cancelledBets > 0) colors.add(Colors.red);
    
    return colors;
  }

  // Rejoindre un pari avec synchronisation automatique
  void _navigateToJoinBet() {
    Navigator.pushNamed(context, '/join_bet').then((result) async {
      // Si un pari a été rejoint avec succès
      if (result != null && result is String) {
        final betId = result;
        
        try {
          // Récupérer les données du pari pour l'historique
          final betDoc = await _betService.getBetById(betId);
          final betData = betDoc.data() as Map<String, dynamic>;
          
          // Ajouter à l'historique de l'utilisateur
          if (_currentUserId != null) {
            await _authService.addBetToHistory(_currentUserId!, betId, {
              'nom': betData['nom'] ?? 'Pari sans nom',
              'description': betData['description'] ?? '',
              'theme': betData['theme'] ?? 'Sans thème',
              'status': betData['status'] ?? 'active',
              'joinCode': betData['joinCode'] ?? '',
              'creatorUid': betData['creatorUid'],
            });
          }
        } catch (e) {
          print('❌ Erreur lors de l\'ajout à l\'historique: $e');
        }
      }
      
      // Actualiser l'écran dans tous les cas
      _onReturnFromScreen();
    });
  }

  // Créer un pari avec ajout automatique à l'historique
  void _navigateToCreateBet() {
    Navigator.pushNamed(context, '/build_pari').then((result) async {
      // Si un pari a été créé avec succès
      if (result != null && result is String) {
        final betId = result;
        
        try {
          // Récupérer les données du pari créé
          final betDoc = await _betService.getBetById(betId);
          final betData = betDoc.data() as Map<String, dynamic>;
          
          // Ajouter à l'historique de l'utilisateur en tant que créateur
          if (_currentUserId != null) {
            await _authService.addBetToHistory(_currentUserId!, betId, {
              'nom': betData['nom'] ?? 'Pari sans nom',
              'description': betData['description'] ?? '',
              'theme': betData['theme'] ?? 'Sans thème',
              'status': betData['status'] ?? 'active',
              'joinCode': betData['joinCode'] ?? '',
              'creatorUid': betData['creatorUid'],
              'isCreator': true,
            });
          }
        } catch (e) {
          print('❌ Erreur lors de l\'ajout du pari créé à l\'historique: $e');
        }
      }
      
      // Actualiser l'écran dans tous les cas
      _onReturnFromScreen();
    });
  }

  // Formater l'heure de dernière mise à jour
  String get _lastUpdateText {
    if (_lastUpdate == null) return '';
    final now = DateTime.now();
    final difference = now.difference(_lastUpdate!);
    
    if (difference.inSeconds < 60) {
      return 'Mis à jour à l\'instant';
    } else if (difference.inMinutes < 60) {
      return 'Mis à jour il y a ${difference.inMinutes}min';
    } else {
      return 'Mis à jour à ${_lastUpdate!.hour.toString().padLeft(2, '0')}:${_lastUpdate!.minute.toString().padLeft(2, '0')}';
    }
  }

    // MODIFICATION de la méthode build pour inclure les jetons
  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final bool isAnonymous = user?.isAnonymous ?? false;
    final String name = isAnonymous
        ? (userName ?? user?.displayName ?? "Invité")
        : (!isLoadingUserName ? (userName ?? "Utilisateur") : "...");

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _forceRefresh,
        color: const Color(0xFF00FFAA),
        backgroundColor: const Color(0xFF1E2A3C),
        child: BackgroundWidget(
          child: SafeArea(
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header avec indicateur de mise à jour
                  _buildHeader(user, name),
                  
                  const SizedBox(height: 24),

                  // NOUVEAU: Section Jetons
                  // _buildTokenSection(),
                  // const SizedBox(height: 24),

                  // Actions (modifié)
                  _buildSectionTitle('Actions'),
                  const SizedBox(height: 12),
                  _buildActionButtons(),
                  const SizedBox(height: 24),

                  // Statistiques (existant)
                  _buildStatisticsSection(),

                  // Historique des paris (existant)
                  _buildHistorySection(),

                  // Déconnexion (existant)
                  if (!isAnonymous)
                    _buildLogoutButton(),
                  if (isAnonymous)
                    Center(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final user = FirebaseAuth.instance.currentUser;
                          if (user != null && user.isAnonymous) {
                            try {
                              final firestore = FirebaseFirestore.instance;
                              await firestore.collection('users').doc(user.uid).delete();
                              await user.delete();
                              if (context.mounted) {
                                Navigator.of(context).pushReplacementNamed('/login');
                              }
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Erreur lors de la suppression : $e'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            }
                          }
                        },
                        icon: const Icon(Icons.delete_forever),
                        label: const Text('Supprimer les données'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // NOUVEAU: Section des jetons
  // Widget _buildTokenSection() {
  //   return Column(
  //     crossAxisAlignment: CrossAxisAlignment.start,
  //     children: [
  //       Row(
  //         mainAxisAlignment: MainAxisAlignment.spaceBetween,
  //         children: [
  //           _buildSectionTitle('Mes Jetons'),
  //           TextButton(
  //             onPressed: () {
  //               Navigator.pushNamed(context, '/tokens');
  //             },
  //             child: const Text(
  //               'Voir plus',
  //               style: TextStyle(color: Color(0xFF00FFAA)),
  //             ),
  //           ),
  //         ],
  //       ),
  //       const SizedBox(height: 12),
  //       TokenWidget(
  //         showActions: false, // Version simplifiée pour le home
  //         onTokensUpdated: () {
  //           // Optionnel: action après mise à jour des jetons
  //         },
  //       ),
  //     ],
  //   );
  // }

  // MODIFICATION: Header avec jetons
  Widget _buildHeader(User? user, String name) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 24,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (_lastUpdate != null)
                Text(
                  _lastUpdateText,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white54,
                  ),
                ),
            ],
          ),
        ),
        Row(
          children: [
            // NOUVEAU: Affichage rapide des jetons
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  Navigator.pushNamed(context, '/tokens');
                },
                borderRadius: BorderRadius.circular(20),
                splashColor: const Color(0xFF10B981).withOpacity(0.3),
                highlightColor: const Color(0xFF10B981).withOpacity(0.1),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF10B981)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.monetization_on, color: Colors.amber, size: 16),
                      const SizedBox(width: 4),
                      isLoadingTokens
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                              ),
                            )
                          : Text(
                              currentTokens.toString(),
                              style: const TextStyle(
                                color: Color(0xFF10B981),
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Color(0xFF00FFAA),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            const Text(
              'Sync',
              style: TextStyle(
                color: Color(0xFF00FFAA),
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white70, size: 24),
              onPressed: _forceRefresh,
              tooltip: 'Synchroniser maintenant',
            ),
            IconButton(
              icon: const Icon(Icons.account_circle, color: Colors.white, size: 32),
              onPressed: () {
                Navigator.pushNamed(context, '/profile');
              },
            ),
          ],
        ),
      ],
    );
  }


  // Widget Boutons d'action
  // MODIFICATION: Boutons d'action avec option jetons
  Widget _buildActionButtons() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () {
              _showTokenBetOptions();
            },
            label: const Text('Ti Pari ou Ti Pari pas ?'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ],
    );
  }

  // NOUVEAU: Options pour les paris en jetons
  void _showTokenBetOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F2937),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true, // ← IMPORTANT: Permet un contrôle total de la hauteur
      builder: (context) {
        return Container(
          // Limiter la hauteur maximale à 85% de l'écran
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle du modal (barre de glissement)
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 12, bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              
              // Contenu scrollable
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // En-tête
                      Row(
                        children: [
                          Icon(Icons.monetization_on, color: Colors.amber, size: 28),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Paris avec des jetons',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      
                      const SizedBox(height: 20),
                      
                      // Affichage du solde
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF10B981)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.account_balance_wallet, color: const Color(0xFF10B981)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Solde actuel: $currentTokens jetons',
                                style: const TextStyle(
                                  color: Color(0xFF10B981),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      
                      const SizedBox(height: 20),
                      
                      // Options du menu
                      _buildMenuOption(
                        icon: Icons.add_circle_outline,
                        iconColor: const Color(0xFF10B981),
                        title: 'Créer un pari',
                        subtitle: 'Créez un nouveau pari en utilisant vos jetons',
                        onTap: () {
                          Navigator.pop(context);
                          _navigateToCreateTokenBet();
                        },
                      ),
                      
                      const SizedBox(height: 12),
                      
                      _buildMenuOption(
                        icon: Icons.search,
                        iconColor: const Color(0xFF3B82F6),
                        title: 'Rejoindre un pari',
                        subtitle: 'Participez à un pari existant avec vos jetons',
                        onTap: () {
                          Navigator.pop(context);
                          _navigateToJoinBet();
                        },
                      ),
                      
                      const SizedBox(height: 12),
                      
                      _buildMenuOption(
                        icon: Icons.visibility,
                        iconColor: Colors.orange,
                        title: 'Gérer mes jetons',
                        subtitle: 'Voir l\'historique et gagner plus de jetons',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.pushNamed(context, '/tokens');
                        },
                      ),
                      
                      // Espacement final pour éviter que le contenu touche le bas
                      SizedBox(height: MediaQuery.of(context).viewInsets.bottom + 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Méthode helper pour créer les options de menu
  Widget _buildMenuOption({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF374151),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFF4B5563),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              color: Colors.white38,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  // NOUVEAU: Navigation vers création de pari en jetons
  void _navigateToCreateTokenBet() {
    // Vérification renforcée avant création
    if (currentTokens < 1) { // Au moins 1 jeton requis
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF1F2937),
          title: Row(
            children: [
              Icon(Icons.warning, color: Colors.orange, size: 24),
              const SizedBox(width: 12),
              const Text('Jetons insuffisants', style: TextStyle(color: Colors.white)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Vous avez besoin d\'au moins 1 jeton pour créer un pari.',
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF10B981)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lightbulb_outline, color: const Color(0xFF10B981), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Regardez des publicités pour gagner des jetons gratuitement !',
                        style: const TextStyle(
                          color: Color(0xFF10B981),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fermer', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/tokens');
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
              ),
              child: const Text('Gagner des jetons', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      return;
    }
    
    Navigator.pushNamed(context, '/build_pari', arguments: {'tokenMode': true});
  }

  // Widget Section Statistiques optimisé
  Widget _buildStatisticsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('Statistiques'),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E2A3C),
            borderRadius: BorderRadius.circular(16),
          ),
          child: _buildStatisticsContent(),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  // Contenu des statistiques
  Widget _buildStatisticsContent() {
    if (isLoadingStats) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(
            color: Color(0xFF00FFAA),
          ),
        ),
      );
    }
    
    if (statsErrorMessage != null) {
      return _buildErrorWidget(statsErrorMessage!, _forceRefresh);
    }
    
    if (totalBets == 0) {
      return _buildEmptyStatsWidget();
    }
    
    return _buildStatsChart();
  }

  // Widget graphique des statistiques
 Widget _buildStatsChart() {
  // Calculer le nombre de paris annulés
  int cancelledBetsCount = 0;
  for (var betHistory in userBetHistory) {
    final betInfo = betHistory['betInfo'] ?? betHistory;
    final status = betInfo['status'] ?? 'active';
    if (status == 'cancelled') {
      cancelledBetsCount++;
    }
  }
  
  // Si tous les paris sont annulés, ne pas afficher les stats
  if (totalBets > 0 && cancelledBetsCount == totalBets) {
    return _buildAllCancelledStatsWidget();
  }
  
  // Calculer le pourcentage de victoires (en excluant les paris annulés)
  final validBets = totalBets - cancelledBetsCount;
  final winRate = validBets > 0 ? ((wonBets / validBets) * 100) : 0;
  
  // Données pour le graphique en secteurs - utilise wonBets et lostBets
  final Map<String, double> winLoseDataMap = {
    if (wonBets > 0) "Victoires": wonBets.toDouble(),
    if (lostBets > 0) "Défaites": lostBets.toDouble(),
    if (validBets == 0) "Aucun pari": 1.0, // Pour afficher quelque chose quand pas de données valides
  };
  
  // Couleurs pour le graphique win/lose
  final List<Color> winLoseColorList = [
    const Color(0xFF00FFAA), // Vert pour les victoires
    const Color(0xFFEF4444), // Rouge pour les défaites
    const Color(0xFF6B7280), // Gris pour "aucun pari"
  ];
  
  return Column(
    children: [
      // Graphique en secteurs
      if (validBets > 0 && (wonBets > 0 || lostBets > 0))
        PieChart(
          dataMap: winLoseDataMap,
          animationDuration: const Duration(milliseconds: 800),
          chartType: ChartType.disc,
          colorList: winLoseColorList,
          chartRadius: MediaQuery.of(context).size.width / 3.5,
          legendOptions: const LegendOptions(
            legendPosition: LegendPosition.bottom,
            legendTextStyle: TextStyle(color: Colors.white70),
          ),
          chartValuesOptions: const ChartValuesOptions(
            showChartValuesInPercentage: true,
            showChartValues: true,
            chartValueStyle: TextStyle(
              color: Color.fromARGB(255, 0, 0, 0),
              fontWeight: FontWeight.bold,
            ),
          ),
        )
      else
        // Placeholder quand pas de données valides
        Container(
          width: MediaQuery.of(context).size.width / 3.5,
          height: MediaQuery.of(context).size.width / 3.5,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF374151),
            border: Border.all(color: const Color(0xFF6B7280)),
          ),
          child: const Center(
            child: Text(
              'Aucun\npari\nterminé',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      
      const SizedBox(height: 16),
      
      // Statistiques principales
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Column(
            children: [
              const Text(
                'Paris valides',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                ),
              ),
              Text(
                '$validBets',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Column(
            children: [
              const Text(
                'Taux de victoire',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                ),
              ),
              Text(
                '${winRate.toStringAsFixed(1)}%',
                style: TextStyle(
                  color: winRate >= 50 ? const Color(0xFF00FFAA) : Colors.orange,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
      
      // Détails supplémentaires
      if (validBets > 0) ...[
        const SizedBox(height: 12),
        const Divider(color: Colors.white24),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildStatItem('Victoires', wonBets, const Color(0xFF00FFAA)),
            _buildStatItem('Défaites', lostBets, const Color(0xFFEF4444)),
            _buildStatItem('Ratio W/L', validBets > 0 ? (wonBets / (lostBets > 0 ? lostBets : 1)).toStringAsFixed(1) : '0.0', Colors.orange),
          ],
        ),
      ],
      
      // Afficher info sur les paris annulés si il y en a
      if (cancelledBetsCount > 0) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.red.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.red.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.cancel_outlined, color: Colors.red, size: 16),
              const SizedBox(width: 8),
              Text(
                '$cancelledBetsCount pari(s) annulé(s)',
                style: const TextStyle(
                  color: Colors.red,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}


Widget _buildAllCancelledStatsWidget() {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(32.0),
      child: Column(
        children: [
          Container(
            width: MediaQuery.of(context).size.width / 3.5,
            height: MediaQuery.of(context).size.width / 3.5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.red.withOpacity(0.1),
              border: Border.all(color: Colors.red),
            ),
            child: const Center(
              child: Icon(
                Icons.cancel_outlined,
                color: Colors.red,
                size: 48,
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Tous vos paris ont été annulés',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            '$totalBets pari(s) annulé(s)',
            style: const TextStyle(
              color: Colors.red,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Aucune statistique disponible.\nCréez un nouveau pari pour commencer !',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () => _showTokenBetOptions(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            child: const Text('Créer un nouveau pari'),
          ),
        ],
      ),
    ),
  );
}

// Fonction helper pour les statistiques (à ajouter si elle n'existe pas)
Widget _buildStatItem(String label, dynamic value, Color color) {
  return Column(
    children: [
      Text(
        label,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 10,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        value.toString(),
        style: TextStyle(
          color: color,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    ],
  );
}

  // Widget Section Historique optimisé
  Widget _buildHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('Historique des paris'),
            if (!isLoadingHistory && historyErrorMessage == null)
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Colors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'Sync',
                    style: TextStyle(
                      color: Colors.green,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1E2A3C),
          borderRadius: BorderRadius.circular(16),
        ),
        child: _buildHistoryContent(),
      ),
      const SizedBox(height: 24),
    ],
    );
  }

  // Contenu de l'historique
  Widget _buildHistoryContent() {
    if (isLoadingHistory) {
      return const Padding(
        padding: EdgeInsets.all(32.0),
        child: Center(
          child: CircularProgressIndicator(
            color: Color(0xFF00FFAA),
          ),
        ),
      );
    }
    
    if (historyErrorMessage != null) {
      return _buildErrorWidget(historyErrorMessage!, _forceRefresh);
    }
    
    if (userBetHistory.isEmpty) {
      return _buildEmptyHistoryWidget();
    }
    
    return _buildHistoryList();
  }

  // Liste de l'historique
  Widget _buildHistoryList() {
    // Trier par date de participation (plus récent en premier)
    final sortedHistory = List<Map<String, dynamic>>.from(userBetHistory);
    sortedHistory.sort((a, b) {
      final dateA = DateTime.tryParse(a['participatedAt'] ?? '') ?? DateTime.now();
      final dateB = DateTime.tryParse(b['participatedAt'] ?? '') ?? DateTime.now();
      return dateB.compareTo(dateA);
    });

    // Limiter à 5 paris récents pour l'affichage dans le home
    final displayBets = sortedHistory.take(5).toList();

    return Column(
      children: [
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: displayBets.length,
          itemBuilder: (context, index) {
            final betHistory = displayBets[index];
            return _buildBetHistoryTileWithDelete(betHistory);
          },
        ),
        
        // Bouton "Voir tout l'historique" si il y a plus de 5 paris
        if (userBetHistory.length > 5)
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextButton(
              onPressed: () {
                _showFullHistory(userBetHistory);
              },
              child: Text(
                'Voir tout l\'historique (${userBetHistory.length} paris)',
                style: const TextStyle(
                  color: Color(0xFF00FFAA),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // Widget Tuile d'historique avec suppression
  Widget _buildBetHistoryTileWithDelete(Map<String, dynamic> betHistory) {
  final betId = betHistory['betId'] ?? '';
  final betInfo = betHistory['betInfo'] ?? betHistory;
  final status = betInfo['status'] ?? 'active';
  final isCreator = betInfo['isCreator'] ?? false;
  
  return Dismissible(
    key: Key(betId),
    direction: DismissDirection.endToStart,
    background: Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 20),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.red,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(
        Icons.delete_outline,
        color: Colors.white,
        size: 24,
      ),
    ),
    onDismissed: (direction) {
      _removeFromHistory(betId, betInfo);
    },
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _getStatusColor(status),
          width: 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            // Navigation selon le statut
            if (status == 'completed' || status == 'closed') {
              Navigator.pushNamed(
                context, 
                '/bet_balance',
                arguments: {'betId': betId},
              ).then((_) => _onReturnFromScreen());
            } else {
              Navigator.pushNamed(
                context,
                '/bet_summary',
                arguments: {'betId': betId},
              ).then((_) => _onReturnFromScreen());
            }
          },
          onLongPress: () {
            _showBetOptionsDialog(betId, betInfo);
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Icône de statut
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: _getStatusColor(status).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    _getStatusIcon(status),
                    color: _getStatusColor(status),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12), // Réduction de l'espace
                
                // Informations du pari - SOLUTION: Utiliser Flexible au lieu d'Expanded
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min, // Important pour éviter l'overflow vertical
                    children: [
                      // Titre du pari avec badge créateur - LIGNE 1
                      Row(
                        children: [
                          Flexible( // ← CORRECTION: Flexible au lieu d'Expanded
                            child: Text(
                              betInfo['nom'] ?? 'Pari sans nom',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isCreator) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'CRÉATEUR',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9, // Réduction de la taille
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      
                      // Statut du pari - LIGNE 2
                      SingleChildScrollView( // ← CORRECTION: Rendre scrollable horizontalement si nécessaire
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: _getStatusColor(status).withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _getStatusColor(status),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _getStatusIcon(status),
                                    color: _getStatusColor(status),
                                    size: 12,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _getStatusText(status),
                                    style: TextStyle(
                                      color: _getStatusColor(status),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            
                            // Code du pari
                            if (betInfo['joinCode'] != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.code,
                                      size: 12,
                                      color: Colors.white54,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      betInfo['joinCode'] ?? 'N/A',
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      
                      // Thème - LIGNE 3
                      Container(
                        constraints: const BoxConstraints(maxWidth: double.infinity), // ← CORRECTION
                        child: Row(
                          children: [
                            Icon(
                              Icons.category_outlined,
                              size: 12,
                              color: Colors.white54,
                            ),
                            const SizedBox(width: 4),
                            Flexible( // ← CORRECTION: Flexible pour le texte du thème
                              child: Text(
                                betInfo['theme'] ?? 'Général',
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 11,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                
                // Bouton menu (trois points) - FIXED WIDTH
                SizedBox(
                  width: 40, // ← CORRECTION: Largeur fixe pour éviter les problèmes
                  child: IconButton(
                    onPressed: () {
                      _showBetOptionsDialog(betId, betInfo);
                    },
                    icon: const Icon(
                      Icons.more_vert,
                      color: Colors.white54,
                      size: 20,
                    ),
                    tooltip: 'Plus d\'options',
                    padding: EdgeInsets.zero, // ← CORRECTION: Supprimer le padding par défaut
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

  // Dialogue d'options pour le pari
  void _showBetOptionsDialog(String betId, Map<String, dynamic> betInfo) {
    final status = betInfo['status'] ?? 'active';
  
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F2937),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true, // ✅ AJOUT: Permet un contrôle total de la hauteur
      builder: (context) {
        return Container(
          // ✅ AJOUT: Limiter la hauteur maximale pour éviter l'overflow
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8, // 80% de l'écran
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Barre de glissement
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 12, bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              
              // ✅ CORRECTION: Contenu scrollable
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Titre du pari avec gestion d'overflow
                      Text(
                        betInfo['nom'] ?? 'Pari',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2, // ✅ AJOUT: Limiter les lignes
                        overflow: TextOverflow.ellipsis, // ✅ AJOUT: Gérer l'overflow
                        textAlign: TextAlign.center,
                      ),
                      
                      // Statut du pari
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _getStatusColor(status).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _getStatusColor(status),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          _getStatusText(status),
                          style: TextStyle(
                            color: _getStatusColor(status),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      
                      const SizedBox(height: 20),
                      
                      // ✅ CORRECTION: Options avec gestion d'overflow pour les textes
                      // Option Voir le pari
                      _buildOptionTile(
                        icon: status == 'completed' || status == 'closed' 
                            ? Icons.analytics 
                            : Icons.visibility,
                        iconColor: const Color(0xFF10B981),
                        title: status == 'completed' || status == 'closed'
                            ? 'Voir les résultats'
                            : 'Voir le pari',
                        onTap: () {
                          Navigator.pop(context);
                          if (status == 'completed' || status == 'closed') {
                            Navigator.pushNamed(
                              context, 
                              '/bet_balance',
                              arguments: {'betId': betId},
                            ).then((_) => _onReturnFromScreen());
                          } else {
                            Navigator.pushNamed( 
                              context,
                              '/bet_summary',
                              arguments: {'betId': betId},
                            ).then((_) => _onReturnFromScreen());
                          }
                        },
                      ),
                      
                      // Option Copier le code
                      if (betInfo['joinCode'] != null && status == 'active')
                        _buildOptionTile(
                          icon: Icons.copy,
                          iconColor: const Color(0xFF3B82F6),
                          title: 'Copier le code',
                          subtitle: 'Code: ${betInfo['joinCode']}',
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: betInfo['joinCode']));
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Code copié !'),
                                backgroundColor: Color(0xFF10B981),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                        ),
                      
                      // Option Partager (si actif)
                      if (status == 'active')
                        _buildOptionTile(
                          icon: Icons.share,
                          iconColor: const Color(0xFF00FFAA),
                          title: 'Partager le pari',
                          onTap: () {
                            Navigator.pop(context);
                            final code = betInfo['joinCode'] ?? '';
                            final message = 'Rejoins mon pari "${betInfo['nom']}" sur TiPari !\n\nCode: $code';
                            Clipboard.setData(ClipboardData(text: message));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Message de partage copié !'),
                                backgroundColor: Color(0xFF10B981),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                        ),
                      
                      // Option Retirer de l'historique
                      _buildOptionTile(
                        icon: Icons.delete_outline,
                        iconColor: Colors.red,
                        title: 'Retirer de l\'historique',
                        subtitle: 'Retire uniquement de votre historique personnel',
                        onTap: () async {
                          Navigator.pop(context);
                          final confirm = await _showUnifiedDeleteConfirmationDialog(
                            betInfo['nom'] ?? 'ce pari', 
                            status
                          );        
                          if (confirm) {
                            _removeFromHistory(betId, betInfo);
                          }
                        },
                      ),
                      
                      // ✅ AJOUT: Espacement final pour éviter que le contenu touche le bas
                      SizedBox(height: MediaQuery.of(context).viewInsets.bottom + 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ✅ NOUVELLE MÉTHODE: Widget helper pour les options avec gestion d'overflow
  Widget _buildOptionTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded( // ✅ CORRECTION: Wrap le contenu texte dans Expanded
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 2, // ✅ AJOUT: Limiter les lignes
                    overflow: TextOverflow.ellipsis, // ✅ AJOUT: Gérer l'overflow
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                      maxLines: 2, // ✅ AJOUT: Limiter les lignes
                      overflow: TextOverflow.ellipsis, // ✅ AJOUT: Gérer l'overflow
                    ),
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios,
              color: Colors.white38,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }
  // Méthode pour retirer le pari de l'historique
Future<void> _removeFromHistory(String betId, Map<String, dynamic> betInfo) async {
  try {
    final status = betInfo['status'] ?? 'unknown';
    
    // ✅ CORRECTION: Une seule fenêtre de dialogue pour tous les cas
    final shouldDelete = await _showUnifiedDeleteConfirmationDialog(betInfo['nom'] ?? 'ce pari', status);
    if (!shouldDelete) return; // L'utilisateur a annulé
    
    // Afficher un indicateur de chargement
    setState(() {
      isLoadingHistory = true;
    });
    
    // ✅ Rembourser les jetons si le pari n'est pas terminé/annulé
    if (status == 'active' || status == 'ongoing') {
      try {
        print('🔄 Remboursement des jetons pour le pari supprimé: $betId');
        
        await _betService.refundAllParticipantsTokens(
          betId, 
          'Remboursement pari supprimé: ${betInfo['nom'] ?? 'Pari supprimé'}'
        );
        
        await _betService.updateBet(betId, {
          'status': 'cancelled',
          'cancelledAt': FieldValue.serverTimestamp(),
          'cancelledBy': _currentUserId,
          'cancelReason': 'Supprimé par un participant avec remboursement automatique',
          'tokensRefunded': true,
        });
        
        print('✅ Jetons remboursés avec succès');
        
      } catch (refundError) {
        print('❌ Erreur lors du remboursement: $refundError');
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erreur de remboursement: $refundError'),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      }
    }
    
    // Supprimer de l'historique Firebase
    await _authService.removeBetFromHistory(_currentUserId!, betId);
    
    // Mettre à jour l'état local
    setState(() {
      userBetHistory.removeWhere((bet) => bet['betId'] == betId);
      isLoadingHistory = false;
    });
    
    // Message de confirmation unifié
    if (mounted) {
      final message = (status == 'active' || status == 'ongoing') 
          ? 'Pari supprimé et jetons remboursés automatiquement'
          : '${betInfo['nom'] ?? 'Le pari'} a été retiré de votre historique';
          
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                (status == 'active' || status == 'ongoing') 
                    ? Icons.monetization_on 
                    : Icons.check_circle,
                color: (status == 'active' || status == 'ongoing') 
                    ? Colors.amber 
                    : Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(message)),
            ],
          ),
          backgroundColor: const Color(0xFF10B981),
          duration: const Duration(seconds: 4),
          action: (status != 'active' && status != 'ongoing') ? SnackBarAction(
            label: 'ANNULER',
            textColor: Colors.white,
            onPressed: () async {
              await _authService.addBetToHistory(_currentUserId!, betId, betInfo);
              _loadSynchronizedHistory(_currentUserId!);
            },
          ) : null,
        ),
      );
    }
    
  } catch (e) {
    setState(() {
      isLoadingHistory = false;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur lors de la suppression: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

Future<bool> _showUnifiedDeleteConfirmationDialog(String betName, String status) async {
  final isActiveOrOngoing = (status == 'active' || status == 'ongoing');
  
  return await showDialog<bool>(
    context: context,
    builder: (BuildContext context) {
      return AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        title: Row(
          children: [
            Icon(
              isActiveOrOngoing ? Icons.warning : Icons.info_outline,
              color: isActiveOrOngoing ? Colors.orange : const Color(0xFF10B981),
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isActiveOrOngoing 
                    ? 'Supprimer le pari ${status == 'active' ? 'actif' : 'en cours'}'
                    : 'Retirer de l\'historique',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Êtes-vous sûr de vouloir ${isActiveOrOngoing ? 'supprimer' : 'retirer'} "$betName" ${isActiveOrOngoing ? '' : 'de votre historique'} ?',
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            
            const SizedBox(height: 16),
            
            // Section conditionnelle selon le statut
            if (isActiveOrOngoing) ...[
              // Avertissement remboursement pour paris actifs/en cours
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
                        Icon(Icons.monetization_on, color: Colors.amber, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Remboursement automatique',
                            style: const TextStyle(
                              color: Colors.orange,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tous les jetons misés seront automatiquement remboursés à chaque participant.',
                      style: const TextStyle(
                        color: Colors.orange,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              
              const SizedBox(height: 12),
              
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.delete_forever, color: Colors.red, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cette action est irréversible. Le pari sera définitivement supprimé.',
                        style: const TextStyle(
                          color: Colors.red,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Information pour paris terminés
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF374151),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: const Color(0xFF10B981), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Ce pari est terminé. Aucun remboursement ne sera effectué.',
                        style: const TextStyle(
                          color: Color(0xFF10B981),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(
              'Annuler',
              style: TextStyle(color: Colors.white54),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: isActiveOrOngoing ? Colors.orange : Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text(
              isActiveOrOngoing 
                  ? 'Supprimer et rembourser'
                  : 'Retirer',
            ),
          ),
        ],
      );
    },
  ) ?? false;
}
  // Afficher l'historique complet
  void _showFullHistory(List<Map<String, dynamic>> historyBets) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const Text('Historique complet'),
                const SizedBox(width: 8),
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  'Sync',
                  style: TextStyle(
                    color: Colors.green,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF1E2A3C),
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () {
                  _forceRefresh();
                  Navigator.of(context).pop();
                  Future.delayed(const Duration(milliseconds: 500), () {
                    _showFullHistory(userBetHistory);
                  });
                },
                tooltip: 'Synchroniser',
              ),
            ],
          ),
          backgroundColor: const Color(0xFF0F1419),
          body: RefreshIndicator(
            onRefresh: () async {
              await _forceRefresh();
              Navigator.of(context).pop();
              Future.delayed(const Duration(milliseconds: 500), () {
                _showFullHistory(userBetHistory);
              });
            },
            color: const Color(0xFF00FFAA),
            backgroundColor: const Color(0xFF1E2A3C),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: historyBets.length,
              itemBuilder: (context, index) {
                final betHistory = historyBets[index];
                return _buildBetHistoryTileWithDelete(betHistory);
              },
            ),
          ),
        ),
      ),
    );
  }

  // Widget Bouton de déconnexion
  Widget _buildLogoutButton() {
    return Center(
      child: ElevatedButton.icon(
        onPressed: () => _showLogoutDialog(context),
        icon: const Icon(Icons.logout),
        label: const Text('Se déconnecter'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.red,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  // Dialogue de déconnexion
  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E2A3C),
          title: const Text('Déconnexion', style: TextStyle(color: Colors.white)),
          content: const Text(
            'Êtes-vous sûr de vouloir vous déconnecter ?',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annuler', style: TextStyle(color: Color(0xFF00FFAA))),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                try {
                  await _authService.signOut();
                  if (context.mounted) {
                    Navigator.of(context).pushReplacementNamed('/login');
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Erreur lors de la déconnexion: $e'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                }
              },
              child: const Text('Déconnecter', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  // ===== WIDGETS UTILITAIRES =====

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    );
  }

  Widget _buildErrorWidget(String message, VoidCallback onRetry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          children: [
            const Icon(
              Icons.error_outline,
              color: Colors.red,
              size: 48,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: const TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00FFAA),
                foregroundColor: Colors.black,
              ),
              child: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyStatsWidget() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          children: [
            const Icon(
              Icons.bar_chart,
              color: Colors.white70,
              size: 48,
            ),
            const SizedBox(height: 16),
            const Text(
              'Pas encore de données disponibles',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Créez votre premier pari pour voir vos statistiques apparaître ici !',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _navigateToCreateBet,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00FFAA),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              child: const Text('Créer mon premier pari'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyHistoryWidget() {
    return Padding(
      padding: const EdgeInsets.all(32.0),
      child: Center(
        child: Column(
          children: [
            const Icon(
              Icons.history_outlined,
              color: Colors.white70,
              size: 48,
            ),
            const SizedBox(height: 16),
            const Text(
              'Pas encore d\'historique',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Votre historique de paris apparaîtra ici automatiquement une fois que vous aurez créé et participé à des paris.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _navigateToCreateBet,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00FFAA),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              child: const Text('Créer mon premier pari'),
            ),
          ],
        ),
      ),
    );
  }

  ButtonStyle _actionButtonStyle() {
    return ElevatedButton.styleFrom(
      backgroundColor: const Color(0xFF00FFAA),
      foregroundColor: Colors.black,
      padding: const EdgeInsets.symmetric(vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  // ===== MÉTHODES UTILITAIRES =====

  String _getStatusText(String status) {
    switch (status) {
      case 'active':
        return 'ACTIF';
      case 'ongoing':
        return 'EN COURS';
      case 'completed':
        return 'TERMINÉ';
      case 'closed':
        return 'CLÔTURÉ';
      case 'cancelled':
        return 'ANNULÉ';
      default:
        return 'INCONNU';
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'active':
        return const Color(0xFF10B981);
      case 'ongoing':
        return Colors.orange;
      case 'completed':
        return const Color(0xFF00FFAA);
      case 'closed':
        return const Color(0xFFEF4444);
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'active':
        return Icons.play_circle_outline;
      case 'ongoing':
        return Icons.timer;
      case 'completed':
        return Icons.check_circle_outline;
      case 'closed':
        return Icons.lock_outline;
      case 'cancelled':
        return Icons.cancel_outlined;
      default:
        return Icons.help_outline;
    }
  }
}