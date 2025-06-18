import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:pie_chart/pie_chart.dart';
import 'dart:async';
import '../services/auth_service.dart';
import '../services/bet_service.dart';
import '../background/background_widget.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final AuthService _authService = AuthService();
  final BetService _betService = BetService();
  
  // Variables pour les statistiques (maintenant synchronisées avec Firebase)
  int totalBets = 0;
  int activeBets = 0;
  int ongoingBets = 0;
  int completedBets = 0;
  int cancelledBets = 0;
  bool isLoadingStats = true;
  String? statsErrorMessage;

  // Variables pour l'historique (maintenant complètement synchronisées)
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setupAutoUpdate();
    _loadUserData();
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _cleanupSubscriptions();
    super.dispose();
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

  // NOUVELLE MÉTHODE: Vérifier et synchroniser si nécessaire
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

  // MÉTHODE AMÉLIORÉE: Charger l'historique synchronisé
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

  // MÉTHODE AMÉLIORÉE: Calculer les statistiques en temps réel depuis Firebase
  Future<void> _calculateRealTimeStats(String uid) async {
    try {
      print('📊 Calcul des statistiques en temps réel...');
      
      final stats = await _betService.getUserRealTimeStats(uid);
      
      if (!_isDisposed) {
        setState(() {
          totalBets = stats['total'] ?? 0;
          activeBets = stats['active'] ?? 0;
          ongoingBets = stats['ongoing'] ?? 0;
          completedBets = stats['completed'] ?? 0;
          cancelledBets = stats['cancelled'] ?? 0;
          isLoadingStats = false;
          statsErrorMessage = null;
        });
      }
      
      print('✅ Statistiques calculées: Total=$totalBets, Actifs=$activeBets, En cours=$ongoingBets, Terminés=$completedBets, Annulés=$cancelledBets');
    } catch (e) {
      print('❌ Erreur lors du calcul des statistiques: $e');
      if (!_isDisposed) {
        setState(() {
          isLoadingStats = false;
          statsErrorMessage = 'Erreur lors du calcul des statistiques';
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
    });

    try {
      final currentUser = _authService.currentUser;
      if (currentUser != null) {
        _currentUserId = currentUser.uid;
        
        print('🚀 Chargement initial des données pour: ${currentUser.uid}');
        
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

  // MÉTHODE AMÉLIORÉE: Actualisation manuelle avec synchronisation complète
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

  // MÉTHODE AMÉLIORÉE: DataMap pour le graphique en secteurs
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

  // MÉTHODE AMÉLIORÉE: Couleurs pour le graphique
  List<Color> get colorList {
    if (totalBets == 0) {
      return [Colors.grey];
    }
    
    List<Color> colors = [];
    if (activeBets > 0) colors.add(Colors.blue);
    if (ongoingBets > 0) colors.add(Colors.orange);
    if (completedBets > 0) colors.add(const Color(0xFF00FFAA));
    if (cancelledBets > 0) colors.add(Colors.red);
    
    return colors;
  }

  // MÉTHODE AMÉLIORÉE: Texte de ratio
  String get ratioText {
    if (totalBets == 0) {
      return 'Aucun pari';
    }
    final activeTotal = activeBets + ongoingBets;
    return '$activeTotal en cours / $completedBets terminés';
  }

  // Navigation avec callback de retour et ajout à l'historique
  void _navigateToBetScreen(String betId, String status) {
    if (status == 'completed' || status == 'closed') {
      Navigator.pushNamed(
        context, 
        '/bet_balance',
        arguments: {'betId': betId},
      ).then((_) {
        _onReturnFromScreen();
      });
    } else {
      Navigator.pushNamed(
        context, 
        '/bet_summary',
        arguments: {'betId': betId},
      ).then((_) {
        _onReturnFromScreen();
      });
    }
  }

  // MÉTHODE AMÉLIORÉE: Rejoindre un pari avec synchronisation automatique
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

  // MÉTHODE AMÉLIORÉE: Créer un pari avec ajout automatique à l'historique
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
              'role': 'creator', // Marquer comme créateur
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

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final String name = user?.displayName ?? "Utilisateur";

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
                  Row(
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
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: const Color(0xFF00FFAA),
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
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Profil à implémenter')),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  
                  // Email utilisateur
                  Text(
                    user?.email ?? "Email inconnu",
                    style: const TextStyle(
                      fontSize: 16,
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Catégories
                  _buildSectionTitle('Catégories'),
                  const SizedBox(height: 12),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    children: [
                      _buildCategoryTile('Sport', Icons.sports, const Color(0xFF00FFAA)),
                      _buildCategoryTile('Cinéma', Icons.movie, const Color(0xFF1E2A3C)),
                      _buildCategoryTile('Événements', Icons.cake, const Color(0xFF00FFAA)),
                      _buildCategoryTile('Culture', Icons.menu_book, const Color(0xFF1E2A3C)),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Actions avec callback de retour et synchronisation
                  _buildSectionTitle('Actions'),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _navigateToCreateBet,
                          style: _actionButtonStyle(),
                          child: const Text('Créer un pari'),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _navigateToJoinBet,
                          style: _actionButtonStyle(),
                          child: const Text('Rejoindre un pari'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Statistiques avec données synchronisées Firebase
                  _buildStatisticsSection(),

                  // Historique des paris synchronisé
                  _buildHistorySection(),

                  // Déconnexion
                  Center(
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

  Widget _buildStatisticsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('Statistiques Firebase'),
            if (!isLoadingStats && statsErrorMessage == null)
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00FFAA),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'Live',
                    style: TextStyle(
                      color: Color(0xFF00FFAA),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.refresh, color: Colors.white70),
                    onPressed: _forceRefresh,
                    tooltip: 'Actualiser maintenant',
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E2A3C),
            borderRadius: BorderRadius.circular(16),
          ),
          child: isLoadingStats
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32.0),
                    child: CircularProgressIndicator(
                      color: Color(0xFF00FFAA),
                    ),
                  ),
                )
              : statsErrorMessage != null
                  ? Center(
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
                              statsErrorMessage!,
                              style: const TextStyle(color: Colors.white70),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _forceRefresh,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF00FFAA),
                                foregroundColor: Colors.black,
                              ),
                              child: const Text('Réessayer'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : totalBets == 0
                      ? Center(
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
                        )
                  : Column(
                      children: [
                        // Graphique en secteurs
                        PieChart(
                          dataMap: dataMap,
                          animationDuration: const Duration(milliseconds: 800),
                          chartType: ChartType.disc,
                          colorList: colorList,
                          chartRadius: MediaQuery.of(context).size.width / 3.5,
                          legendOptions: const LegendOptions(
                            legendPosition: LegendPosition.bottom,
                            legendTextStyle: TextStyle(color: Colors.white70),
                          ),
                          chartValuesOptions: const ChartValuesOptions(
                            showChartValuesInPercentage: true,
                            showChartValues: true,
                            chartValueStyle: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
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
                                  'Total de paris',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  '$totalBets',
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
                                  'Actifs + En cours',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  '${activeBets + ongoingBets}',
                                  style: const TextStyle(
                                    color: Colors.orange,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        
                        // Détails supplémentaires
                        if (totalBets > 0) ...[
                          const SizedBox(height: 12),
                          const Divider(color: Colors.white24),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildStatItem('Actifs', activeBets, Colors.blue),
                              _buildStatItem('En cours', ongoingBets, Colors.orange),
                              _buildStatItem('Terminés', completedBets, const Color(0xFF00FFAA)),
                              _buildStatItem('Annulés', cancelledBets, Colors.red),
                            ],
                          ),
                        ],
                      ],
                    ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('Historique synchronisé'),
            if (!isLoadingHistory && historyErrorMessage == null)
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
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
          child: isLoadingHistory
              ? const Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: Color(0xFF00FFAA),
                    ),
                  ),
                )
              : historyErrorMessage != null
                  ? Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Center(
                        child: Column(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: Colors.red,
                              size: 48,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              historyErrorMessage!,
                              style: const TextStyle(color: Colors.white70),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _forceRefresh,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF00FFAA),
                                foregroundColor: Colors.black,
                              ),
                              child: const Text('Réessayer'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : userBetHistory.isEmpty
                      ? Padding(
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
                        )
                      : Column(
                          children: [
                            // Trier par date de participation (plus récent en premier)
                            Builder(
                              builder: (context) {
                                final sortedHistory = List<Map<String, dynamic>>.from(userBetHistory);
                                sortedHistory.sort((a, b) {
                                  final dateA = DateTime.tryParse(a['participatedAt'] ?? '') ?? DateTime.now();
                                  final dateB = DateTime.tryParse(b['participatedAt'] ?? '') ?? DateTime.now();
                                  return dateB.compareTo(dateA);
                                });

                                // Limiter à 5 paris récents pour l'affichage dans le home
                                final displayBets = sortedHistory.take(5).toList();

                                return ListView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: displayBets.length,
                                  itemBuilder: (context, index) {
                                    final betHistory = displayBets[index];
                                    return _buildBetHistoryTile(betHistory);
                                  },
                                );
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
                        ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildBetHistoryTile(Map<String, dynamic> betHistory) {
    final String betId = betHistory['betId'] ?? '';
    final String betName = betHistory['nom'] ?? 'Pari sans nom';
    final String theme = betHistory['theme'] ?? 'Sans thème';
    final String status = betHistory['status'] ?? 'active';
    final String participatedAt = betHistory['participatedAt'] ?? '';
    final bool isCreator = betHistory['isCreator'] ?? false;
    
    // Vérifier si le pari a été récemment mis à jour
    final lastUpdated = betHistory['lastUpdated'];
    final isRecentlyUpdated = lastUpdated != null && 
        DateTime.tryParse(lastUpdated) != null &&
        DateTime.now().difference(DateTime.parse(lastUpdated)).inMinutes < 30;
    
    // Déterminer l'icône selon le thème
    IconData themeIcon;
    switch (theme.toLowerCase()) {
      case 'sport':
        themeIcon = Icons.sports;
        break;
      case 'cinéma':
        themeIcon = Icons.movie;
        break;
      case 'événements':
        themeIcon = Icons.cake;
        break;
      case 'culture':
        themeIcon = Icons.menu_book;
        break;
      default:
        themeIcon = Icons.casino;
    }

    // Formater la date de participation
    String dateText = 'Date inconnue';
    if (participatedAt.isNotEmpty) {
      final date = DateTime.tryParse(participatedAt);
      if (date != null) {
        dateText = '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
      }
    }

    // Déterminer le statut affiché
    String statusText;
    Color statusColor;
    IconData trailingIcon;
    switch (status) {
      case 'completed':
      case 'closed':
        statusText = 'Terminé';
        statusColor = const Color(0xFF00FFAA);
        trailingIcon = Icons.analytics;
        break;
      case 'cancelled':
        statusText = 'Annulé';
        statusColor = Colors.red;
        trailingIcon = Icons.cancel;
        break;
      case 'ongoing':
        statusText = 'En cours';
        statusColor = Colors.orange;
        trailingIcon = Icons.play_circle;
        break;
      default:
        statusText = 'Actif';
        statusColor = Colors.blue;
        trailingIcon = Icons.edit;
    }

    return Container(
      // Bordure pour les éléments récemment mis à jour
      decoration: isRecentlyUpdated ? BoxDecoration(
        border: Border.all(color: const Color(0xFF00FFAA), width: 1),
        borderRadius: BorderRadius.circular(8),
      ) : null,
      child: ListTile(
        leading: Stack(
          children: [
            Icon(themeIcon, color: const Color(0xFF00FFAA)),
            // Indicateur de mise à jour récente
            if (isRecentlyUpdated)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                betName,
                style: const TextStyle(color: Colors.white),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // Badge "MÀJ" pour les mises à jour récentes
            if (isRecentlyUpdated) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'MÀJ',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Première ligne: Thème et Statut
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Thème: $theme',
                    style: const TextStyle(color: Colors.white70),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            // Deuxième ligne: Date et Rôle
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Rejoint le: $dateText',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isCreator ? const Color(0xFF00FFAA).withOpacity(0.2) : Colors.blue.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isCreator ? 'Créateur' : 'Participant',
                    style: TextStyle(
                      color: isCreator ? const Color(0xFF00FFAA) : Colors.blue,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            // Troisième ligne: Indication d'action avec indication de mise à jour
            Row(
              children: [
                Expanded(
                  child: Text(
                    status == 'completed' || status == 'closed'
                        ? '👆 Tap pour voir les résultats'
                        : '👆 Tap pour gérer le pari',
                    style: TextStyle(
                      color: status == 'completed' || status == 'closed'
                          ? const Color(0xFF00FFAA)
                          : Colors.orange,
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
                if (isRecentlyUpdated)
                  const Text(
                    '🔄 Sync',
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
        trailing: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              trailingIcon,
              color: statusColor,
              size: 20,
            ),
            const SizedBox(height: 2),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
        onTap: () {
          if (betId.isNotEmpty) {
            _navigateToBetScreen(betId, status);
          } else {
            _showBetDetails(betHistory);
          }
        },
      ),
    );
  }

  // Méthode pour afficher les détails d'un pari
  void _showBetDetails(Map<String, dynamic> betHistory) {
    final String status = betHistory['status'] ?? 'active';
    final String betId = betHistory['betId'] ?? '';
    final bool isCreator = betHistory['isCreator'] ?? false;
    
    String buttonText;
    if (status == 'completed' || status == 'closed') {
      buttonText = 'Voir les résultats';
    } else {
      buttonText = 'Gérer le pari';
    }

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E2A3C),
          title: Text(
            betHistory['nom'] ?? 'Pari sans nom',
            style: const TextStyle(color: Colors.white),
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Description:',
                  style: const TextStyle(color: Color(0xFF00FFAA), fontWeight: FontWeight.w600),
                ),
                Text(
                  betHistory['description'] ?? 'Aucune description',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 12),
                Text(
                  'Thème:',
                  style: const TextStyle(color: Color(0xFF00FFAA), fontWeight: FontWeight.w600),
                ),
                Text(
                  betHistory['theme'] ?? 'Sans thème',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 12),
                Text(
                  'Votre rôle:',
                  style: const TextStyle(color: Color(0xFF00FFAA), fontWeight: FontWeight.w600),
                ),
                Text(
                  isCreator ? 'Créateur du pari' : 'Participant',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 12),
                Text(
                  'Statut:',
                  style: const TextStyle(color: Color(0xFF00FFAA), fontWeight: FontWeight.w600),
                ),
                Text(
                  _getStatusDisplayText(status),
                  style: TextStyle(
                    color: _getStatusColor(status),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                // Code de jointure si l'utilisateur est créateur
                if (isCreator && betHistory['joinCode'] != null) ...[
                  Text(
                    'Code de jointure:',
                    style: const TextStyle(color: Color(0xFF00FFAA), fontWeight: FontWeight.w600),
                  ),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00FFAA).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      betHistory['joinCode'] ?? 'N/A',
                      style: const TextStyle(
                        color: Color(0xFF00FFAA),
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                // Information sur l'écran de destination
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: (status == 'completed' || status == 'closed') 
                        ? const Color(0xFF00FFAA).withOpacity(0.1)
                        : Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        (status == 'completed' || status == 'closed') 
                            ? Icons.analytics
                            : Icons.edit,
                        color: (status == 'completed' || status == 'closed') 
                            ? const Color(0xFF00FFAA)
                            : Colors.orange,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          (status == 'completed' || status == 'closed') 
                              ? 'Accès aux résultats et balances finales'
                              : 'Accès à la gestion et au suivi du pari',
                          style: TextStyle(
                            color: (status == 'completed' || status == 'closed') 
                                ? const Color(0xFF00FFAA)
                                : Colors.orange,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (betId.isNotEmpty)
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  _navigateToBetScreen(betId, status);
                },
                child: Text(
                  buttonText, 
                  style: const TextStyle(color: Color(0xFF00FFAA))
                ),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer', style: TextStyle(color: Colors.white70)),
            ),
          ],
        );
      },
    );
  }

  // Méthodes utilitaires pour les statuts
  String _getStatusDisplayText(String status) {
    switch (status) {
      case 'completed':
        return 'Terminé';
      case 'closed':
        return 'Clôturé';
      case 'cancelled':
        return 'Annulé';
      case 'ongoing':
        return 'En cours';
      default:
        return 'Actif';
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'completed':
      case 'closed':
        return const Color(0xFF00FFAA);
      case 'cancelled':
        return Colors.red;
      case 'ongoing':
        return Colors.orange;
      default:
        return Colors.blue;
    }
  }

  // Méthode pour afficher l'historique complet avec actualisation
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
                  decoration: BoxDecoration(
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
                return Card(
                  color: const Color(0xFF1E2A3C),
                  child: _buildBetHistoryTile(betHistory),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, int value, Color color, {String suffix = ''}) {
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
          '$value$suffix',
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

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

  Widget _buildCategoryTile(String label, IconData icon, Color color) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: 32),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
        ],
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
                  await AuthService().signOut();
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
}