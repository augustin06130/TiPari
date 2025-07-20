import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:pie_chart/pie_chart.dart';
import '/services/profile_service.dart';
import '/services/bet_service.dart';
import 'settings_screen.dart';
import '/background/background_widget.dart';
import 'friend_detail_screen.dart';

 List<Map<String, dynamic>> userBetHistory = [];

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({Key? key}) : super(key: key);

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ProfileService _profileService = ProfileService();
  final BetService _betService = BetService();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  
  Map<String, dynamic>? userProfile;
  List<Map<String, dynamic>> betsHistory = [];
  List<Map<String, dynamic>> friendsList = [];
  bool isLoading = true;
  String? userFriendCode;

  // Variables pour les statistiques (comme dans HomeScreen)
  int totalBets = 0;
  int wonBets = 0;
  int lostBets = 0;
  bool isLoadingStats = true;
  String? statsErrorMessage;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
    _loadUserFriendCode();
  }

  Future<void> _loadProfileData() async {
    try {
      setState(() => isLoading = true);
      
      final results = await Future.wait([
        _profileService.getUserProfile(),
        _profileService.getUserBetsHistory(),
        _profileService.getFriendsList(),
      ]);

      setState(() {
        userProfile = results[0] as Map<String, dynamic>;
        betsHistory = results[1] as List<Map<String, dynamic>>;
        friendsList = results[2] as List<Map<String, dynamic>>;
        isLoading = false;
      });

      // Charger les statistiques comme dans HomeScreen
      await _loadBettingStats();
    } catch (e) {
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Méthode pour charger les statistiques de paris (du HomeScreen)
  Future<void> _loadBettingStats() async {
    try {
      setState(() {
        isLoadingStats = true;
        statsErrorMessage = null;
      });

      final currentUser = _auth.currentUser;
      if (currentUser != null) {
        final stats = await _betService.getUserBettingStats(currentUser.uid);
        
        setState(() {
          totalBets = stats['totalBets'] ?? 0;
          wonBets = stats['wonBets'] ?? 0;
          lostBets = stats['lostBets'] ?? 0;
          isLoadingStats = false;
        });
      }
    } catch (e) {
      setState(() {
        isLoadingStats = false;
        statsErrorMessage = 'Erreur lors du chargement des statistiques';
      });
    }
  }

  Future<void> _loadUserFriendCode() async {
    try {
      final code = await _profileService.getUserFriendCode();
      setState(() {
        userFriendCode = code;
      });
    } catch (e) {
      print('Erreur lors du chargement du code ami: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _loadProfileData,
        color: const Color(0xFF00FFAA),
        backgroundColor: const Color(0xFF1E2A3C),
        child: BackgroundWidget(
          child: SafeArea(
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF00FFAA)),
                  )
                : SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header avec bouton paramètres
                        _buildHeader(),
                        const SizedBox(height: 24),
                        
                        // Section Profil Utilisateur
                        _buildUserProfileSection(),
                        const SizedBox(height: 24),
                        
                        // Section Statistiques (du HomeScreen)
                        _buildStatisticsSection(),
                        const SizedBox(height: 24),
                        
                        // Section Liste d'amis
                        _buildFriendsSection(),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final user = _auth.currentUser;
    final name = userProfile?['name'] ?? user?.displayName ?? 'Utilisateur';
    
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.home, color: Colors.white),
          onPressed: () {
            Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
          },
          tooltip: 'Accueil',
        ),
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
            ],
          ),
        ),
        IconButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const SettingsScreen()),
            );
          },
          icon: const Icon(Icons.settings, color: Colors.white, size: 28),
          tooltip: 'Paramètres',
        ),
      ],
    );
  }

  Widget _buildUserProfileSection() {
    final user = _auth.currentUser;
    final name = userProfile?['name'] ?? user?.displayName ?? 'Utilisateur';
    
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A3C),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          // Avatar
          CircleAvatar(
            radius: 40,
            backgroundColor: const Color(0xFF00FFAA),
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : 'U',
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
          ),
          const SizedBox(height: 15),
          
          // Nom
          Text(
            name,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          
          // Bio si disponible
          if (userProfile?['bio'] != null && userProfile!['bio'].toString().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              userProfile!['bio'].toString(),
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }

  // Section Statistiques exactement comme dans HomeScreen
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

  // Contenu des statistiques exactement comme dans HomeScreen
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
      return _buildErrorWidget(statsErrorMessage!, _loadBettingStats);
    }
    
    if (totalBets == 0) {
      return _buildEmptyStatsWidget();
    }
    
    return _buildStatsChart();
  }

  // Widget graphique des statistiques exactement comme dans HomeScreen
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
        ],
      ),
    ),
  );
}


  // Fonction helper pour les statistiques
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

  Widget _buildFriendsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('Liste d\'amis'),
            Row(
              children: [
                IconButton(
                  onPressed: _showQRCodeDialog,
                  icon: const Icon(Icons.qr_code, color: Color(0xFF00FFAA)),
                  tooltip: 'Mon QR Code',
                ),
                IconButton(
                  onPressed: _showAddFriendDialog,
                  icon: const Icon(Icons.person_add, color: Color(0xFF00FFAA)),
                  tooltip: 'Ajouter un ami',
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        
        // Afficher le code ami de l'utilisateur
        if (userFriendCode != null)
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF00FFAA).withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF00FFAA).withOpacity(0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.badge, color: Color(0xFF00FFAA)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Mon code ami',
                        style: TextStyle(
                          color: Color(0xFF00FFAA),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        userFriendCode!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Partagez ce code avec vos amis',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () async {
                    try {
                      final newCode = await _profileService.regenerateFriendCode();
                      setState(() {
                        userFriendCode = newCode;
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Nouveau code généré !'),
                          backgroundColor: Color(0xFF10B981),
                        ),
                      );
                    } catch (e) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Erreur: $e'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.refresh, color: Color(0xFF00FFAA)),
                  tooltip: 'Générer un nouveau code',
                ),
              ],
            ),
          ),
        
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E2A3C),
            borderRadius: BorderRadius.circular(16),
          ),
          child: _buildFriendsContent(),
        ),
      ],
    );
  }

  Widget _buildFriendsContent() {
    if (friendsList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              const Icon(
                Icons.people_outline,
                color: Colors.white70,
                size: 48,
              ),
              const SizedBox(height: 12),
              const Text(
                'Aucun ami ajouté',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Ajoutez des amis pour partager vos paris !',
                style: TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _showAddFriendDialog,
                icon: const Icon(Icons.person_add),
                label: const Text('Ajouter un ami'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00FFAA),
                  foregroundColor: Colors.black,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: friendsList.map((friend) => GestureDetector(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => FriendDetailScreen(friendId: friend['id'], friendData: friend),
            ),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFF00FFAA),
                child: Text(
                  (friend['name']?.toString() ?? 'U')[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.black, 
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  friend['name']?.toString() ?? 'Ami',
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
              const Icon(
                Icons.check_circle,
                color: Color(0xFF10B981),
                size: 20,
              ),
            ],
          ),
        ),
      )).toList(),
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
              onPressed: () {
                Navigator.pushNamed(context, '/build_pari');
              },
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

  void _showQRCodeDialog() async {
    try {
      // S'assurer qu'on a un code avant de continuer
      if (userFriendCode == null) {
        // Générer un code si on n'en a pas
        setState(() => isLoading = true);
        await _loadUserFriendCode();
        setState(() => isLoading = false);
        
        if (userFriendCode == null) {
          throw Exception('Impossible de générer un code ami');
        }
      }

      final qrData = await _profileService.generateQRCodeData();
      
      if (!mounted) return; // Vérifier si le widget est encore monté
      
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1E2A3C),
            title: const Text(
              'Mon QR Code',
              style: TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Zone QR Code (placeholder - vous pouvez intégrer qr_flutter)
                Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF00FFAA)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.qr_code,
                        size: 100,
                        color: Colors.black54,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'QR Code',
                        style: TextStyle(
                          color: Colors.black54,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        userFriendCode ?? '',
                        style: const TextStyle(
                          color: Colors.black,
                          fontFamily: 'monospace',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Demandez à vos amis de scanner ce QR code pour vous ajouter',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00FFAA).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Code: ',
                        style: TextStyle(color: Colors.white70),
                      ),
                      Text(
                        userFriendCode ?? '',
                        style: const TextStyle(
                          color: Color(0xFF00FFAA),
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                          fontSize: 18,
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
                child: const Text('Fermer', style: TextStyle(color: Color(0xFF00FFAA))),
              ),
            ],
          );
        },
      );
    } catch (e) {
      print('Erreur détaillée QR code: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur lors de la génération du QR code: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  void _showAddFriendDialog() {
    final TextEditingController codeController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E2A3C),
          title: const Text(
            'Ajouter un ami',
            style: TextStyle(color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Entrez le code à 6 chiffres de votre ami ou scannez son QR code',
                style: TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              TextField(
                controller: codeController,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                  fontFamily: 'monospace',
                ),
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(
                  hintText: '123456',
                  hintStyle: TextStyle(
                    color: Colors.white.withOpacity(0.3),
                    letterSpacing: 4,
                  ),
                  counterText: '',
                  prefixIcon: const Icon(Icons.tag, color: Color(0xFF00FFAA)),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00FFAA)),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00FFAA), width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              
              // Bouton Scanner QR Code
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _showQRScannerDialog();
                },
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scanner un QR Code'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00FFAA).withOpacity(0.2),
                  foregroundColor: const Color(0xFF00FFAA),
                  side: const BorderSide(color: Color(0xFF00FFAA)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () async {
                final code = codeController.text.trim();
                
                if (code.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Veuillez entrer un code'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }
                
                try {
                  await _profileService.addFriendByCode(code);
                  Navigator.pop(context);
                  _loadProfileData();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Ami ajouté avec succès!'),
                      backgroundColor: Color(0xFF10B981),
                    ),
                  );
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              child: const Text('Ajouter', style: TextStyle(color: Color(0xFF00FFAA))),
            ),
          ],
        );
      },
    );
  }

  void _showQRScannerDialog() {
    final TextEditingController qrDataController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E2A3C),
          title: const Text(
            'Scanner QR Code',
            style: TextStyle(color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Zone de scan (placeholder - vous pouvez intégrer qr_code_scanner)
              Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFF00FFAA)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.qr_code_scanner,
                      size: 80,
                      color: Color(0xFF00FFAA),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Caméra QR Scanner',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Positionnez le QR code dans le cadre',
                style: TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              
              // Pour les tests, un champ de saisie manuel
              const Text(
                'Ou collez les données du QR code:',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: qrDataController,
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: InputDecoration(
                  hintText: 'tipari_friend:123456:NomAmi',
                  hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00FFAA)),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00FFAA)),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () async {
                final qrData = qrDataController.text.trim();
                
                if (qrData.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Aucune donnée QR détectée'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }
                
                try {
                  await _profileService.addFriendFromQRCode(qrData);
                  Navigator.pop(context);
                  _loadProfileData();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Ami ajouté avec succès via QR code!'),
                      backgroundColor: Color(0xFF10B981),
                    ),
                  );
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              child: const Text('Ajouter', style: TextStyle(color: Color(0xFF00FFAA))),
            ),
          ],
        );
      },
    );
  }
}