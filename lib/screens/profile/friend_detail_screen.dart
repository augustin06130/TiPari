import 'package:flutter/material.dart';
import 'package:pie_chart/pie_chart.dart';
import 'package:ti_pari/services/bet_service.dart';

class FriendDetailScreen extends StatefulWidget {
  final String friendId;
  final Map<String, dynamic> friendData;

  const FriendDetailScreen({Key? key, required this.friendId, required this.friendData}) : super(key: key);

  @override
  State<FriendDetailScreen> createState() => _FriendDetailScreenState();
}

class _FriendDetailScreenState extends State<FriendDetailScreen> {
  final BetService _betService = BetService();
  
  // Variables pour les statistiques
  int totalBets = 0;
  int wonBets = 0;
  int lostBets = 0;
  bool isLoadingStats = true;
  String? statsErrorMessage;

  @override
  void initState() {
    super.initState();
    _loadFriendStats();
  }

  // Charger les statistiques de l'ami
  Future<void> _loadFriendStats() async {
    try {
      print('📊 Chargement des stats pour l\'ami: ${widget.friendId}');
      
      final stats = await _betService.getUserBettingStats(widget.friendId);
      
      if (mounted) {
        setState(() {
          totalBets = stats['totalBets'] ?? 0;
          wonBets = stats['wonBets'] ?? 0;
          lostBets = stats['lostBets'] ?? 0;
          isLoadingStats = false;
          statsErrorMessage = null;
        });
      }
      
      print('✅ Stats de l\'ami chargées: Total=$totalBets, Gagnés=$wonBets, Perdus=$lostBets');
    } catch (e) {
      print('❌ Erreur lors du chargement des stats de l\'ami: $e');
      if (mounted) {
        setState(() {
          isLoadingStats = false;
          statsErrorMessage = 'Erreur lors du chargement des statistiques';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.friendData['name'] ?? 'Ami';
    final email = widget.friendData['email'] ?? '';
    final bio = widget.friendData['bio'] ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        backgroundColor: const Color(0xFF1E2A3C),
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
        elevation: 0,
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: _loadFriendStats,
            icon: const Icon(Icons.refresh, color: Colors.white70),
            tooltip: 'Actualiser les stats',
          ),
        ],
      ),
      backgroundColor: const Color(0xFF0F1419),
      body: RefreshIndicator(
        onRefresh: _loadFriendStats,
        color: const Color(0xFF00FFAA),
        backgroundColor: const Color(0xFF1E2A3C),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Section Profil
              _buildProfileSection(name, email, bio),
              
              const SizedBox(height: 32),
              
              // Section Statistiques
              _buildStatsSection(),
              
              const SizedBox(height: 32),
              
              // Section Actions (optionnelle)
              _buildActionsSection(),
            ],
          ),
        ),
      ),
    );
  }

  // Section du profil
  Widget _buildProfileSection(String name, String email, String bio) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A3C),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF374151)),
      ),
      child: Column(
        children: [
          // Avatar avec indicateur en ligne (optionnel)
          Stack(
            children: [
              CircleAvatar(
                radius: 50,
                backgroundColor: const Color(0xFF00FFAA),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'A',
                  style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.black),
                ),
              ),
              // Indicateur de statut (optionnel)
              Positioned(
                bottom: 4,
                right: 4,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF1E2A3C), width: 2),
                  ),
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 20),
          
          // Nom
          Text(
            name,
            style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          
          // Bio
          if (bio.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF374151),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                bio,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          
          // Email
          if (email.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.email_outlined, color: Colors.white54, size: 18),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    email, 
                    style: const TextStyle(color: Colors.white54, fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // Section des statistiques
  Widget _buildStatsSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A3C),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF374151)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart, color: Color(0xFF00FFAA), size: 24),
              const SizedBox(width: 12),
              const Text(
                'Statistiques de paris',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              if (isLoadingStats)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF00FFAA),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          _buildStatsContent(),
        ],
      ),
    );
  }

  // Contenu des statistiques
  Widget _buildStatsContent() {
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
      return _buildErrorWidget();
    }
    
    if (totalBets == 0) {
      return _buildEmptyStatsWidget();
    }
    
    return _buildStatsChart();
  }

  // Graphique des statistiques
  Widget _buildStatsChart() {
    final winRate = totalBets > 0 ? ((wonBets / totalBets) * 100) : 0;
    
    final Map<String, double> winLoseDataMap = {
      if (wonBets > 0) "Victoires": wonBets.toDouble(),
      if (lostBets > 0) "Défaites": lostBets.toDouble(),
      if (totalBets == 0) "Aucun pari": 1.0,
    };
    
    final List<Color> winLoseColorList = [
      const Color(0xFF00FFAA), // Vert pour les victoires
      const Color(0xFFEF4444), // Rouge pour les défaites
      const Color(0xFF6B7280), // Gris pour "aucun pari"
    ];

    return Column(
      children: [
        // Graphique en secteurs
        PieChart(
          dataMap: winLoseDataMap,
          animationDuration: const Duration(milliseconds: 800),
          chartType: ChartType.disc,
          colorList: winLoseColorList,
          chartRadius: MediaQuery.of(context).size.width / 4,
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
        ),
        
        const SizedBox(height: 24),
        
        // Stats principales en cartes
        Row(
          children: [
            // Total de paris
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF374151),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF6B7280)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.sports_esports, color: Colors.white, size: 24),
                    const SizedBox(height: 8),
                    Text(
                      '$totalBets',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      'Total paris',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            
            const SizedBox(width: 12),
            
            // Taux de victoire
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: winRate >= 50 ? const Color(0xFF064E3B) : const Color(0xFF7C2D12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: winRate >= 50 ? const Color(0xFF00FFAA) : const Color(0xFFEF4444),
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      winRate >= 50 ? Icons.trending_up : Icons.trending_down,
                      color: winRate >= 50 ? const Color(0xFF00FFAA) : const Color(0xFFEF4444),
                      size: 24,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${winRate.toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: winRate >= 50 ? const Color(0xFF00FFAA) : const Color(0xFFEF4444),
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      'Taux victoire',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        
        const SizedBox(height: 16),
        
        // Détails victoires/défaites
        Row(
          children: [
            // Victoires
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF064E3B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF00FFAA)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.emoji_events, color: Color(0xFF00FFAA), size: 24),
                    const SizedBox(height: 8),
                    Text(
                      '$wonBets',
                      style: const TextStyle(
                        color: Color(0xFF00FFAA),
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      'Victoires',
                      style: TextStyle(
                        color: Color(0xFF00FFAA),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            
            const SizedBox(width: 12),
            
            // Défaites
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF7F1D1D),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFEF4444)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.sentiment_dissatisfied, color: Color(0xFFEF4444), size: 24),
                    const SizedBox(height: 8),
                    Text(
                      '$lostBets',
                      style: const TextStyle(
                        color: Color(0xFFEF4444),
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      'Défaites',
                      style: TextStyle(
                        color: Color(0xFFEF4444),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        
        // Ratio W/L
        if (totalBets > 0) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF374151),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.balance, color: Colors.orange, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Ratio W/L: ',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                  ),
                ),
                Text(
                  (wonBets / (lostBets > 0 ? lostBets : 1)).toStringAsFixed(2),
                  style: const TextStyle(
                    color: Colors.orange,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // Widget d'erreur
  Widget _buildErrorWidget() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 8),
            Text(
              statsErrorMessage ?? 'Erreur inconnue',
              style: const TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadFriendStats,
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

  // Widget stats vides
  Widget _buildEmptyStatsWidget() {
    final name = widget.friendData['name'] ?? 'Cet ami';
    
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          children: [
            const Icon(Icons.bar_chart_outlined, color: Colors.white70, size: 48),
            const SizedBox(height: 16),
            Text(
              '$name n\'a pas encore de stats',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Les statistiques apparaîtront une fois que votre ami aura participé à des paris !',
              style: TextStyle(color: Colors.white70, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // Section des actions
  Widget _buildActionsSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A3C),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF374151)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.handshake, color: Color(0xFF00FFAA), size: 24),
              SizedBox(width: 12),
              Text(
                'Actions',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          
          // Bouton défier en pari
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                // TODO: Implémenter la logique pour défier l'ami
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Fonctionnalité "Défier en pari" à venir !'),
                    backgroundColor: Color(0xFF00FFAA),
                  ),
                );
              },
              icon: const Icon(Icons.sports_mma),
              label: const Text('Défier en pari'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00FFAA),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          
          const SizedBox(height: 12),
          
          // Bouton voir l'historique commun
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                // TODO: Implémenter la logique pour voir l'historique commun
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Fonctionnalité "Historique commun" à venir !'),
                    backgroundColor: Colors.blue,
                  ),
                );
              },
              icon: const Icon(Icons.history),
              label: const Text('Historique commun'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFF374151)),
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
}