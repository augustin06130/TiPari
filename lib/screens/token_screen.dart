import 'package:flutter/material.dart';
import '/services/ads_service.dart';
import '/services/token_service.dart';
import 'package:ti_pari/widget/token_widget.dart';

class TokenScreen extends StatefulWidget {
  const TokenScreen({Key? key}) : super(key: key);

  @override
  State<TokenScreen> createState() => _TokenScreenState();
}

class _TokenScreenState extends State<TokenScreen> {
  final TokenService _tokenService = TokenService();
  final AdService _adService = AdService();
  int currentTokens = 0;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    print('🚀 Initialisation du TokenScreen...');
    _initializeScreen();
  }

  Future<void> _initializeScreen() async {
    // Initialiser le service publicitaire
    await _adService.initialize();
    
    // Charger les tokens
    await _loadTokens();
    
    // Essayer de réclamer le bonus quotidien
    await _claimDailyBonus();
  }

  Future<void> _loadTokens() async {
    print('💰 Chargement des tokens...');
    setState(() => isLoading = true);
    
    try {
      final tokens = await _tokenService.getUserTokenBalance();
      print('✅ Tokens chargés: $tokens');
      
      if (mounted) {
        setState(() {
          currentTokens = tokens;
          isLoading = false;
        });
      }
    } catch (e) {
      print('❌ Erreur lors du chargement des tokens: $e');
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  Future<void> _claimDailyBonus() async {
    print('🎁 Tentative de réclamation du bonus quotidien...');
    
    try {
      final claimed = await _tokenService.claimDailyLoginBonus();
      if (claimed) {
        print('✅ Bonus quotidien disponible, ajout des tokens...');
        
        final success = await _tokenService.addTokens(
          TokenService.DAILY_LOGIN_TOKENS,
          'Bonus de connexion quotidienne'
        );
        
        if (success && mounted) {
          print('🎉 Bonus quotidien ajouté avec succès!');
          
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '+${TokenService.DAILY_LOGIN_TOKENS} jetons de bonus quotidien !',
              ),
              backgroundColor: const Color(0xFF10B981),
              duration: const Duration(seconds: 3),
            ),
          );
          
          // Recharger les tokens après le bonus
          await _loadTokens();
        }
      } else {
        print('ℹ️ Bonus quotidien déjà réclamé aujourd\'hui');
      }
    } catch (e) {
      print('❌ Erreur lors du bonus quotidien: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      appBar: AppBar(
        title: const Text('Mes Jetons'),
        backgroundColor: const Color(0xFF1F2937),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: () async {
              print('🔄 Rechargement manuel des données...');
              await _loadTokens();
            },
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Widget principal des jetons
              TokenWidget(
                showActions: true,
                onTokensUpdated: _loadTokens,
              ),
              
              const SizedBox(height: 24),
              
              // Guide d'utilisation
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F2937),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF374151)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.help_outline,
                          color: Color(0xFF10B981),
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Comment gagner des jetons ?',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildGuideItem(
                      Icons.play_arrow,
                      'Regarder des publicités',
                      '+${TokenService.AD_REWARD_TOKENS} jetons par pub (max ${TokenService.MAX_ADS_PER_DAY}/jour)',
                    ),
                    _buildGuideItem(
                      Icons.calendar_today,
                      'Connexion quotidienne',
                      '+${TokenService.DAILY_LOGIN_TOKENS} jetons par jour',
                    ),
                    _buildGuideItem(
                      Icons.sports_esports,
                      'Parier avec des amis',
                      'Utilisez vos jetons pour créer ou rejoindre des paris',
                    ),
                    _buildGuideItem(
                      Icons.emoji_events,
                      'Gagner des paris',
                      'Récupérez tous les jetons du pot en cas de victoire',
                    ),
                  ],
                ),
              ),
              
              const SizedBox(height: 24),
              
              // Boutons d'action
              Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: currentTokens > 0 ? () {
                        Navigator.pushNamed(context, '/build_pari');
                      } : null,
                      icon: const Icon(Icons.add),
                      label: const Text('Créer un pari avec des jetons'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  
                  const SizedBox(height: 12),
                  
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pushNamed(context, '/join_bet');
                      },
                      icon: const Icon(Icons.search),
                      label: const Text('Rejoindre un pari'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF3B82F6),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  
                  // Message si pas assez de jetons
                  if (currentTokens == 0) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.withOpacity(0.5)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline,
                            color: Colors.orange,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Regardez des publicités pour gagner des jetons et pouvoir créer des paris !',
                              style: TextStyle(
                                color: Colors.orange,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGuideItem(IconData icon, String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withOpacity(0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: const Color(0xFF10B981), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  description,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}