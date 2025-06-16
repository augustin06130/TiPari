import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pie_chart/pie_chart.dart';
import '../services/auth_service.dart';
import '../services/bet_service.dart';
import '../background/background_widget.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final AuthService _authService = AuthService();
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
    _loadUserStats();
  }

  Future<void> _loadUserStats() async {
    try {
      final currentUser = _authService.currentUser;
      if (currentUser != null) {
        final stats = await _authService.getUserStats(currentUser.uid);
        
        if (stats != null) {
          setState(() {
            totalBets = stats['totalBets'] ?? 0;
            wonBets = stats['wonBets'] ?? 0;
            lostBets = stats['lostBets'] ?? 0;
            isLoadingStats = false;
          });
        } else {
          setState(() {
            isLoadingStats = false;
            statsErrorMessage = 'Aucune donnée disponible';
          });
        }
      } else {
        setState(() {
          isLoadingStats = false;
          statsErrorMessage = 'Utilisateur non connecté';
        });
      }
    } catch (e) {
      setState(() {
        isLoadingStats = false;
        statsErrorMessage = 'Erreur lors du chargement: $e';
      });
      print('Erreur lors du chargement des stats: $e');
    }
  }

  Map<String, double> get dataMap {
    if (totalBets == 0) {
      return {
        'Aucun pari': 1.0,
      };
    }
    
    return {
      'Gagnés': wonBets.toDouble(),
      'Perdus': lostBets.toDouble(),
    };
  }

  List<Color> get colorList {
    if (totalBets == 0) {
      return [Colors.grey];
    }
    
    return [
      const Color(0xFF00FFAA), // Vert TiPari pour les paris gagnés
      Colors.red, // Rouge pour les paris perdus
    ];
  }

  String get ratioText {
    if (totalBets == 0) {
      return 'Aucun pari';
    }
    return '$wonBets/$lostBets';
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final String name = user?.displayName ?? "Utilisateur";

    return Scaffold(
      body: BackgroundWidget(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header avec profil
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 24,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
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
                    _buildCategoryTile('Sport', Icons.play_circle, const Color(0xFF00FFAA)),
                    _buildCategoryTile('Cinéma', Icons.movie, const Color(0xFF1E2A3C)),
                    _buildCategoryTile('Événements', Icons.cake, const Color(0xFF00FFAA)),
                    _buildCategoryTile('Culture', Icons.menu_book, const Color(0xFF1E2A3C)),
                  ],
                ),
                const SizedBox(height: 24),

                // Créer / Rejoindre un pari
                _buildSectionTitle('Actions'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pushNamed(context, '/build_pari');
                        },
                        style: _actionButtonStyle(),
                        child: const Text('Créer un pari'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                         onPressed: () {
                          Navigator.pushNamed(context, '/join_bet');
                        },
                        style: _actionButtonStyle(),
                        child: const Text('Rejoindre un pari'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Statistiques avec données Firebase
                _buildStatisticsSection(),

                // Historique des paris avec données Firebase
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
    );
  }

  Widget _buildStatisticsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('Statistiques'),
            if (!isLoadingStats && statsErrorMessage == null)
              IconButton(
                icon: const Icon(Icons.refresh, color: Colors.white70),
                onPressed: () {
                  setState(() {
                    isLoadingStats = true;
                    statsErrorMessage = null;
                  });
                  _loadUserStats();
                },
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
                              onPressed: () {
                                setState(() {
                                  isLoadingStats = true;
                                  statsErrorMessage = null;
                                });
                                _loadUserStats();
                              },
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
                                Icon(
                                  Icons.bar_chart,
                                  color: Colors.white70,
                                  size: 48,
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'Pas encore assez de données disponibles',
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
                                  'Nombre de paris',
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
                                  'Ratio (G/P)',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  ratioText,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        
                        // Détails supplémentaires si il y a des paris
                        if (totalBets > 0) ...[
                          const SizedBox(height: 12),
                          const Divider(color: Colors.white24),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildStatItem('Gagnés', wonBets, const Color(0xFF00FFAA)),
                              _buildStatItem('Perdus', lostBets, Colors.red),
                              _buildStatItem(
                                'Taux de réussite', 
                                ((wonBets / totalBets) * 100).round(), 
                                Colors.blue,
                                suffix: '%'
                              ),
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
        _buildSectionTitle('Historique des paris'),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1E2A3C),
            borderRadius: BorderRadius.circular(16),
          ),
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _authService.getUserBetHistory(_authService.currentUser?.uid ?? ''),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: Color(0xFF00FFAA),
                    ),
                  ),
                );
              }

              if (snapshot.hasError) {
                return Padding(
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
                          'Erreur lors du chargement de l\'historique: ${snapshot.error}',
                          style: const TextStyle(color: Colors.white70),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              // Force rebuild to retry
                            });
                          },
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

              final historyBets = snapshot.data ?? [];

              if (historyBets.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.history_outlined,
                          color: Colors.white70,
                          size: 48,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Pas encore assez de données disponibles',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Votre historique de paris apparaîtra ici une fois que vous aurez créé et participé à des paris.',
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

              // Trier par date de participation (plus récent en premier)
              historyBets.sort((a, b) {
                final dateA = DateTime.tryParse(a['participatedAt'] ?? '') ?? DateTime.now();
                final dateB = DateTime.tryParse(b['participatedAt'] ?? '') ?? DateTime.now();
                return dateB.compareTo(dateA);
              });

              // Limiter à 5 paris récents pour l'affichage dans le home
              final displayBets = historyBets.take(5).toList();

              return Column(
                children: [
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: displayBets.length,
                    itemBuilder: (context, index) {
                      final betHistory = displayBets[index];
                      
                      final String betName = betHistory['nom'] ?? 'Pari sans nom';
                      final String theme = betHistory['theme'] ?? 'Sans thème';
                      final String status = betHistory['status'] ?? 'active';
                      final String role = betHistory['role'] ?? 'participant';
                      final List<dynamic> userMises = betHistory['userMises'] ?? [];
                      final String participatedAt = betHistory['participatedAt'] ?? '';
                      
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
                      switch (status) {
                        case 'completed':
                          statusText = 'Terminé';
                          statusColor = const Color(0xFF00FFAA);
                          break;
                        case 'cancelled':
                          statusText = 'Annulé';
                          statusColor = Colors.red;
                          break;
                        default:
                          statusText = 'En cours';
                          statusColor = Colors.orange;
                      }

                      // Déterminer l'icône du rôle
                      Widget roleIndicator = Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: role == 'creator' ? const Color(0xFF00FFAA).withOpacity(0.2) : Colors.blue.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          role == 'creator' ? 'Créateur' : 'Participant',
                          style: TextStyle(
                            color: role == 'creator' ? const Color(0xFF00FFAA) : Colors.blue,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );

                      return ListTile(
                        leading: Icon(themeIcon, color: const Color(0xFF00FFAA)),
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
                            roleIndicator,
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Thème: $theme - $statusText',
                              style: TextStyle(color: statusColor),
                            ),
                            if (userMises.isNotEmpty)
                              Text(
                                'Mes mises: ${userMises.length} mise${userMises.length > 1 ? 's' : ''}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                        trailing: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              dateText,
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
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
                          // Navigation vers les détails du pari ou affichage des détails
                          _showBetDetails(betHistory);
                        },
                      );
                    },
                  ),
                  // Bouton "Voir tout l'historique" si il y a plus de 5 paris
                  if (historyBets.length > 5)
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: TextButton(
                        onPressed: () {
                          _showFullHistory(historyBets);
                        },
                        child: Text(
                          'Voir tout l\'historique (${historyBets.length} paris)',
                          style: const TextStyle(
                            color: Color(0xFF00FFAA),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  // Méthode pour afficher les détails d'un pari
  void _showBetDetails(Map<String, dynamic> betHistory) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        final userMises = List<String>.from(betHistory['userMises'] ?? []);
        final deviseInfo = betHistory['deviseInfo'] as Map<String, dynamic>?;
        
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
                  betHistory['role'] == 'creator' ? 'Créateur du pari' : 'Participant',
                  style: const TextStyle(color: Colors.white70),
                ),
                if (deviseInfo != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Devise:',
                    style: const TextStyle(color: Color(0xFF00FFAA), fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${deviseInfo['name']} (${deviseInfo['symbol']})',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
                if (userMises.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Vos mises:',
                    style: const TextStyle(color: Color(0xFF00FFAA), fontWeight: FontWeight.w600),
                  ),
                  ...userMises.map((mise) => Padding(
                    padding: const EdgeInsets.only(left: 8.0, top: 4.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('• ', style: TextStyle(color: Colors.white70)),
                        Expanded(
                          child: Text(
                            mise,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                  )).toList(),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer', style: TextStyle(color: Color(0xFF00FFAA))),
            ),
          ],
        );
      },
    );
  }

  // Méthode pour afficher l'historique complet
  void _showFullHistory(List<Map<String, dynamic>> historyBets) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('Historique complet'),
            backgroundColor: const Color(0xFF1E2A3C),
            foregroundColor: Colors.white,
          ),
          backgroundColor: const Color(0xFF0F1419),
          body: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: historyBets.length,
            itemBuilder: (context, index) {
              final betHistory = historyBets[index];
              // Réutiliser la même logique d'affichage que dans le widget principal
              // ... (même code que dans le ListView.builder principal)
              return Card(
                color: const Color(0xFF1E2A3C),
                child: ListTile(
                  title: Text(
                    betHistory['nom'] ?? 'Pari sans nom',
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    'Thème: ${betHistory['theme'] ?? 'Sans thème'}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  onTap: () => _showBetDetails(betHistory),
                ),
              );
            },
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
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$value$suffix',
          style: TextStyle(
            color: color,
            fontSize: 16,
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