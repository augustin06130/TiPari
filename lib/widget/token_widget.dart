import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../services/token_service.dart';
import '../services/ads_service.dart';

class TokenWidget extends StatefulWidget {
  final bool showActions;
  final VoidCallback? onTokensUpdated;

  const TokenWidget({
    Key? key,
    this.showActions = true,
    this.onTokensUpdated,
  }) : super(key: key);

  @override
  State<TokenWidget> createState() => _TokenWidgetState();
}

class _TokenWidgetState extends State<TokenWidget> {
  final TokenService _tokenService = TokenService();
  final AdService _adService = AdService();
  
  int currentTokens = 0;
  bool isLoading = false;
  Map<String, dynamic> tokenStats = {};

  @override
  void initState() {
    super.initState();
    print('🚀 Initialisation du TokenWidget...');
    _initializeServices();
  }

  Future<void> _initializeServices() async {
    // Initialiser le service publicitaire
    await _adService.initialize();
    
    // Configurer les callbacks
    _setupAdCallbacks();
    
    // Charger les données initiales
    await _loadTokenData();
  }

  void _setupAdCallbacks() {
    print('⚙️ Configuration des callbacks publicitaires...');
    
    _adService.onRewardEarned = (tokens) {
      print('🎉 Callback onRewardEarned reçu avec $tokens jetons');
      
      // Afficher la récompense
      _showTokenReward(tokens);
      
      // Recharger les données après un court délai pour s'assurer que Firebase est à jour
      Future.delayed(const Duration(milliseconds: 500), () {
        _loadTokenData();
        widget.onTokensUpdated?.call();
      });
    };
    
    _adService.onAdFailedToLoad = () {
      print('❌ Callback onAdFailedToLoad reçu');
      _showSnackBar('Erreur de chargement de la publicité', isError: true);
    };

    _adService.onAdLoaded = () {
      print('✅ Callback onAdLoaded reçu');
      if (mounted) {
        setState(() {}); // Refresh UI pour mettre à jour le bouton
      }
    };
  }

  Future<void> _loadTokenData() async {
    if (!mounted) return;
    
    print('📊 Chargement des données de tokens...');
    setState(() => isLoading = true);
    
    try {
      final tokens = await _tokenService.getUserTokenBalance();
      final stats = await _tokenService.getTokenStats();
      
      print('💰 Tokens chargés: $tokens');
      print('📈 Stats chargées: $stats');
      
      if (mounted) {
        setState(() {
          currentTokens = tokens;
          tokenStats = stats;
          isLoading = false;
        });
      }
    } catch (e) {
      print('❌ Erreur lors du chargement des jetons: $e');
      if (mounted) {
        setState(() => isLoading = false);
        _showSnackBar('Erreur lors du chargement des jetons', isError: true);
      }
    }
  }

  Future<void> _watchAd() async {
    print('🎬 Tentative de regarder une pub...');
    
    if (!_adService.isRewardedAdReady) {
      print('❌ Aucune publicité disponible');
      _showSnackBar('Aucune publicité disponible. Rechargement...', isError: true);
      _adService.reloadRewardedAd();
      return;
    }

    final canWatch = await _tokenService.canWatchAd();
    if (!canWatch) {
      final remainingAds = tokenStats['remainingAds'] ?? 0;
      if (remainingAds <= 0) {
        _showSnackBar('Limite quotidienne atteinte (${TokenService.MAX_ADS_PER_DAY} pubs/jour)');
      } else {
        _showSnackBar('Veuillez attendre avant de regarder une autre publicité');
      }
      return;
    }

    print('✅ Conditions remplies, affichage de la pub...');
    final success = await _adService.showRewardedAd();
    if (!success) {
      print('❌ Échec de l\'affichage de la publicité');
      _showSnackBar('Erreur lors de l\'affichage de la publicité', isError: true);
    }
  }

  void _showTokenReward(int tokens) {
    print('🎊 Affichage de la dialog de récompense pour $tokens jetons');
    
    if (!mounted) return;
    
    showDialog(
      context: context,
      barrierDismissible: false, // Empêcher la fermeture accidentelle
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1F2937),
        title: Row(
          children: [
            Icon(Icons.celebration, color: Colors.amber, size: 28),
            const SizedBox(width: 12),
            const Text(
              'Récompense !',
              style: TextStyle(color: Colors.white),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF10B981)),
              ),
              child: Column(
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
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              print('✅ Fermeture de la dialog de récompense');
              Navigator.pop(context);
              // Recharger une dernière fois pour s'assurer que l'UI est à jour
              _loadTokenData();
            },
            child: const Text(
              'Super !',
              style: TextStyle(color: Color(0xFF10B981)),
            ),
          ),
        ],
      ),
    );
  }

  void _showTokenHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TokenHistoryScreen(),
      ),
    );
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : const Color(0xFF10B981),
        duration: Duration(seconds: isError ? 4 : 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF10B981).withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header avec solde
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.monetization_on,
                  color: Colors.amber,
                  size: 24,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                            ),
                          )
                        : Text(
                            currentTokens.toString(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ],
                ),
              ),
              if (widget.showActions)
                IconButton(
                  onPressed: _showTokenHistory,
                  icon: const Icon(
                    Icons.history,
                    color: Colors.white70,
                  ),
                  tooltip: 'Historique',
                ),
            ],
          ),
          
          if (widget.showActions) ...[
            const SizedBox(height: 16),
            // Bouton regarder une pub
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _adService.isRewardedAdReady && (tokenStats['canWatchAd'] ?? false)
                    ? _watchAd
                    : null,
                icon: _adService.isLoadingRewardedAd
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Icon(Icons.play_arrow),
                label: Text(
                  _adService.isLoadingRewardedAd
                      ? 'Chargement...'
                      : _adService.isRewardedAdReady
                          ? 'Regarder une pub (+${TokenService.AD_REWARD_TOKENS} jetons)'
                          : 'Pub non disponible',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            
            // Message d'aide
            if (tokenStats['remainingAds'] != null && tokenStats['remainingAds'] <= 0) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      color: Colors.orange,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Limite quotidienne atteinte. Revenez demain !',
                        style: TextStyle(
                          color: Colors.orange,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// Écran d'historique des jetons
class TokenHistoryScreen extends StatefulWidget {
  @override
  State<TokenHistoryScreen> createState() => _TokenHistoryScreenState();
}

class _TokenHistoryScreenState extends State<TokenHistoryScreen> {
  final TokenService _tokenService = TokenService();
  List<Map<String, dynamic>> history = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => isLoading = true);
    
    try {
      final tokenHistory = await _tokenService.getTokenHistory();
      setState(() {
        history = tokenHistory;
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      appBar: AppBar(
        title: const Text('Historique des jetons'),
        backgroundColor: const Color(0xFF1F2937),
        foregroundColor: Colors.white,
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
              ),
            )
          : history.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.history,
                        color: Colors.white54,
                        size: 64,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Aucun historique',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadHistory,
                  color: const Color(0xFF10B981),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: history.length,
                    itemBuilder: (context, index) {
                      final transaction = history[index];
                      final amount = transaction['amount'] ?? 0;
                      final reason = transaction['reason'] ?? 'Transaction';
                      final timestamp = transaction['timestamp'];
                      final balanceAfter = transaction['balanceAfter'] ?? 0;
                      final isCredit = amount > 0;

                      String formattedDate = 'Date inconnue';
                      if (timestamp != null) {
                        final date = timestamp.toDate();
                        formattedDate = '${date.day}/${date.month}/${date.year} à ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
                      }

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F2937),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isCredit 
                                ? const Color(0xFF10B981).withOpacity(0.3)
                                : const Color(0xFFEF4444).withOpacity(0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: (isCredit 
                                    ? const Color(0xFF10B981) 
                                    : const Color(0xFFEF4444)).withOpacity(0.2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                isCredit ? Icons.add : Icons.remove,
                                color: isCredit 
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEF4444),
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    reason,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formattedDate,
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    'Solde après: $balanceAfter jetons',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${isCredit ? '+' : ''}$amount',
                              style: TextStyle(
                                color: isCredit 
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEF4444),
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}