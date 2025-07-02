import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '/services/profile_service.dart';
import 'settings_screen.dart';
import '/background/background_widget.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ProfileService _profileService = ProfileService();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  
  Map<String, dynamic>? userProfile;
  Map<String, dynamic>? userStats;
  List<Map<String, dynamic>> betsHistory = [];
  List<Map<String, dynamic>> friendsList = [];
  bool isLoading = true;
  String _searchFriend = '';

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    try {
      setState(() => isLoading = true);
      
      final results = await Future.wait([
        _profileService.getUserProfile(),
        _profileService.getUserStats(),
        _profileService.getUserBetsHistory(),
        _profileService.getFriendsList(),
      ]);

      setState(() {
        userProfile = results[0] as Map<String, dynamic>;
        userStats = results[1] as Map<String, dynamic>;
        betsHistory = results[2] as List<Map<String, dynamic>>;
        friendsList = results[3] as List<Map<String, dynamic>>;
        isLoading = false;
      });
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
                        
                        // Section Statistiques
                        _buildStatisticsSection(),
                        const SizedBox(height: 24),
                        
                        // Section Liste d'amis
                        _buildFriendsSection(),
                        const SizedBox(height: 24),
                        
                        // Section Historique des paris
                        _buildBetsHistorySection(),
                        const SizedBox(height: 32),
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
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () {
            Navigator.pop(context);
          },
          tooltip: 'Retour',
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
              Text(
                user?.email ?? 'Email non disponible',
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.white70,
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

  Widget _buildStatisticsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Statistiques'),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E2A3C),
            borderRadius: BorderRadius.circular(16),
          ),
          child: _buildStatisticsContent(),
        ),
      ],
    );
  }

  Widget _buildStatisticsContent() {
    if (userStats == null || userStats!['totalBets'] == 0) {
      return _buildEmptyStatsWidget();
    }
    
    return Column(
      children: [
        // Grille de statistiques principales
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 2.2,
          children: [
            _buildStatCard(
              'Paris joués', 
              '${userStats!['totalBets']}',
              Colors.blue,
              Icons.sports_esports,
            ),
            _buildStatCard(
              'Taux de réussite', 
              '${userStats!['winRate'].toStringAsFixed(1)}%',
              userStats!['winRate'] >= 50 ? Colors.green : Colors.orange,
              Icons.analytics,
            ),
          ],
        ),
        
        const SizedBox(height: 16),
        
        // Ligne de séparation
        const Divider(color: Colors.white24),
        const SizedBox(height: 16),
        
        // Statistiques détaillées
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildDetailedStatItem('Gagnés', userStats!['wonBets'], const Color(0xFF10B981)),
            _buildDetailedStatItem('Perdus', userStats!['lostBets'], Colors.red),
            _buildDetailedStatItem('En attente', userStats!['pendingBets'], Colors.orange),
          ],
        ),
        
        const SizedBox(height: 16),
        
        // Profit
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: userStats!['profit'] >= 0 
                ? const Color(0xFF10B981).withOpacity(0.1)
                : Colors.red.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: userStats!['profit'] >= 0 
                  ? const Color(0xFF10B981)
                  : Colors.red,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                userStats!['profit'] >= 0 ? Icons.trending_up : Icons.trending_down,
                color: userStats!['profit'] >= 0 
                    ? const Color(0xFF10B981)
                    : Colors.red,
              ),
              const SizedBox(width: 8),
              Text(
                'Profit: ${userStats!['profit'] >= 0 ? '+' : ''}${userStats!['profit'].toStringAsFixed(2)}€',
                style: TextStyle(
                  color: userStats!['profit'] >= 0 
                      ? const Color(0xFF10B981)
                      : Colors.red,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailedStatItem(String label, int value, Color color) {
    return Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            color: color,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildFriendsSection() {
    // Filtrage des amis selon la recherche
    final filteredFriends = friendsList.where((friend) {
      final name = (friend['name'] ?? '').toString().toLowerCase();
      return name.contains(_searchFriend.toLowerCase());
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('Liste d\'amis'),
            IconButton(
              onPressed: _showAddFriendDialog,
              icon: const Icon(Icons.person_add, color: Color(0xFF00FFAA)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Champ de recherche
        TextField(
          decoration: InputDecoration(
            hintText: 'Rechercher un ami par nom',
            hintStyle: const TextStyle(color: Colors.white54),
            prefixIcon: const Icon(Icons.search, color: Colors.white54),
            filled: true,
            fillColor: const Color(0xFF111827),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
          style: const TextStyle(color: Colors.white),
          onChanged: (value) {
            setState(() {
              _searchFriend = value;
            });
          },
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E2A3C),
            borderRadius: BorderRadius.circular(16),
          ),
          child: _buildFriendsContent(filteredFriends),
        ),
      ],
    );
  }

  Widget _buildFriendsContent([List<Map<String, dynamic>>? customList]) {
    final list = customList ?? friendsList;
    if (list.isEmpty) {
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
      children: list.map((friend) => Container(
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
      )).toList(),
    );
  }

  Widget _buildBetsHistorySection() {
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
          child: _buildHistoryContent(),
        ),
      ],
    );
  }

  Widget _buildHistoryContent() {
    if (betsHistory.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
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
              ),
              const SizedBox(height: 8),
              const Text(
                'Votre historique de paris apparaîtra ici',
                style: TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          ...betsHistory.take(3).map((bet) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF111827),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _getStatusColor(bet['status']?.toString() ?? 'pending').withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    _getStatusIcon(bet['status']?.toString() ?? 'pending'),
                    color: _getStatusColor(bet['status']?.toString() ?? 'pending'),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bet['matchName']?.toString() ?? 'Match inconnu',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            'Mise: ${(bet['amount'] as num?)?.toStringAsFixed(2) ?? '0.00'}€',
                            style: const TextStyle(
                              color: Colors.white70, 
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: _getStatusColor(bet['status']?.toString() ?? 'pending'),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _getStatusText(bet['status']?.toString() ?? 'pending'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )),
          
          if (betsHistory.length > 3)
            TextButton(
              onPressed: () {
                // Navigation vers l'historique complet
              },
              child: Text(
                'Voir tout l\'historique (${betsHistory.length})',
                style: const TextStyle(color: Color(0xFF00FFAA)),
              ),
            ),
        ],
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
              'Pas encore de statistiques',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Créez votre premier pari pour voir vos statistiques !',
              style: TextStyle(color: Colors.white70, fontSize: 14),
              textAlign: TextAlign.center,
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

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'won':
        return const Color(0xFF10B981);
      case 'lost':
        return Colors.red;
      case 'pending':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'won':
        return Icons.check_circle_outline;
      case 'lost':
        return Icons.cancel_outlined;
      case 'pending':
        return Icons.timer;
      default:
        return Icons.help_outline;
    }
  }

  String _getStatusText(String status) {
    switch (status.toLowerCase()) {
      case 'won':
        return 'GAGNÉ';
      case 'lost':
        return 'PERDU';
      case 'pending':
        return 'EN COURS';
      default:
        return 'INCONNU';
    }
  }

  void _showAddFriendDialog() {
    final TextEditingController emailController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E2A3C),
          title: const Text(
            'Ajouter un ami',
            style: TextStyle(color: Colors.white),
          ),
          content: TextField(
            controller: emailController,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Email de votre ami',
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
              enabledBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF00FFAA)),
              ),
              focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF00FFAA)),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () async {
                if (emailController.text.isNotEmpty) {
                  try {
                    await _profileService.addFriend(emailController.text.trim());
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
                        content: Text('Erreur: $e'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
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