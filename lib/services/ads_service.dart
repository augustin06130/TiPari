import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:flutter/foundation.dart';
import 'token_service.dart';

class AdService {
  static final AdService _instance = AdService._internal();
  factory AdService() => _instance;
  AdService._internal();

  final TokenService _tokenService = TokenService();
  
  // IDs des annonces
  static const String _rewardedAdUnitId = kDebugMode
      ? 'ca-app-pub-3940256099942544/5224354917' // Test ID
      : 'ca-app-pub-XXXXXXXXXX/XXXXXXXXXX'; // Votre vrai ID

  static const String _bannerAdUnitId = kDebugMode
      ? 'ca-app-pub-3940256099942544/6300978111' // Test ID
      : 'ca-app-pub-XXXXXXXXXX/XXXXXXXXXX'; // Votre vrai ID

  RewardedAd? _rewardedAd;
  BannerAd? _bannerAd;
  bool _isRewardedAdReady = false;
  bool _isLoadingRewardedAd = false;

  // Callbacks
  Function()? onAdLoaded;
  Function()? onAdFailedToLoad;
  Function(int tokens)? onRewardEarned;
  Function()? onAdClosed;

  // Initialiser le service
  Future<void> initialize() async {
    try {
      await MobileAds.instance.initialize();
      print('✅ AdMob initialisé avec succès');
      
      // Charger une annonce récompensée
      _loadRewardedAd();
    } catch (e) {
      print('❌ Erreur lors de l\'initialisation d\'AdMob: $e');
    }
  }

  // Charger une annonce récompensée
  void _loadRewardedAd() {
    if (_isLoadingRewardedAd) {
      print('⏳ Chargement d\'annonce déjà en cours...');
      return;
    }
    
    print('📱 Début du chargement d\'une annonce récompensée...');
    _isLoadingRewardedAd = true;
    
    RewardedAd.load(
      adUnitId: _rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (RewardedAd ad) {
          print('✅ Annonce récompensée chargée avec succès');
          _rewardedAd = ad;
          _isRewardedAdReady = true;
          _isLoadingRewardedAd = false;
          onAdLoaded?.call();
          
          // Configurer les callbacks
          _setupRewardedAdCallbacks();
        },
        onAdFailedToLoad: (LoadAdError error) {
          print('❌ Erreur de chargement de l\'annonce: $error');
          _rewardedAd = null;
          _isRewardedAdReady = false;
          _isLoadingRewardedAd = false;
          onAdFailedToLoad?.call();
          
          // Retry après 30 secondes
          Future.delayed(const Duration(seconds: 30), () {
            print('🔄 Nouvelle tentative de chargement d\'annonce...');
            _loadRewardedAd();
          });
        },
      ),
    );
  }

  // Configurer les callbacks de l'annonce récompensée
  void _setupRewardedAdCallbacks() {
    if (_rewardedAd == null) return;

    _rewardedAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (RewardedAd ad) {
        print('📺 Annonce affichée en plein écran');
      },
      onAdDismissedFullScreenContent: (RewardedAd ad) {
        print('❌ Annonce fermée par l\'utilisateur');
        ad.dispose();
        _rewardedAd = null;
        _isRewardedAdReady = false;
        onAdClosed?.call();
        
        // Précharger la prochaine annonce
        Future.delayed(const Duration(seconds: 3), () {
          print('🔄 Pré-chargement de la prochaine annonce...');
          _loadRewardedAd();
        });
      },
      onAdFailedToShowFullScreenContent: (RewardedAd ad, AdError error) {
        print('❌ Erreur d\'affichage de l\'annonce: $error');
        ad.dispose();
        _rewardedAd = null;
        _isRewardedAdReady = false;
        _loadRewardedAd();
      },
    );
  }

  // Afficher une annonce récompensée
  Future<bool> showRewardedAd() async {
    try {
      print('🎬 Tentative d\'affichage d\'une annonce récompensée...');

      // Vérifier si l'utilisateur peut regarder une pub
      final canWatch = await _tokenService.canWatchAd();
      if (!canWatch) {
        print('❌ L\'utilisateur ne peut pas regarder de pub maintenant');
        return false;
      }

      if (!_isRewardedAdReady || _rewardedAd == null) {
        print('❌ Annonce non prête');
        onAdFailedToLoad?.call();
        return false;
      }

      print('✅ Affichage de l\'annonce en cours...');

      await _rewardedAd!.show(
        onUserEarnedReward: (AdWithoutView ad, RewardItem reward) async {
          print('🎉 RÉCOMPENSE GAGNÉE! Montant: ${reward.amount}, Type: ${reward.type}');
          
          // Maintenant recordAdWatched fait TOUT en une seule transaction
          print('💾 Enregistrement de la pub et ajout des jetons...');
          final success = await _tokenService.recordAdWatched();
          
          if (success) {
            print('✅ SUCCÈS COMPLET: Pub enregistrée ET jetons ajoutés!');
            // Notifier le widget que la récompense a été gagnée
            onRewardEarned?.call(TokenService.AD_REWARD_TOKENS);
          } else {
            print('❌ ERREUR: Échec de l\'opération complète');
          }
        },
      );

      print('✅ Annonce affichée avec succès');
      return true;
    } catch (e) {
      print('❌ ERREUR lors de l\'affichage de l\'annonce: $e');
      return false;
    }
  }

  // Créer une bannière publicitaire
  BannerAd createBannerAd({
    AdSize size = AdSize.banner,
    Function()? onAdLoaded,
    Function(LoadAdError)? onAdFailedToLoad,
  }) {
    return BannerAd(
      adUnitId: _bannerAdUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (Ad ad) {
          print('✅ Bannière chargée');
          onAdLoaded?.call();
        },
        onAdFailedToLoad: (Ad ad, LoadAdError error) {
          print('❌ Erreur de chargement de la bannière: $error');
          ad.dispose();
          onAdFailedToLoad?.call(error);
        },
      ),
    );
  }

  // Vérifications d'état
  bool get isRewardedAdReady {
    final ready = _isRewardedAdReady && _rewardedAd != null;
    print('🔍 État de l\'annonce: ready=$ready, loading=$_isLoadingRewardedAd');
    return ready;
  }
  
  bool get isLoadingRewardedAd => _isLoadingRewardedAd;

  // Forcer le rechargement d'une annonce
  void reloadRewardedAd() {
    print('🔄 Rechargement forcé d\'une annonce...');
    if (_rewardedAd != null) {
      _rewardedAd!.dispose();
      _rewardedAd = null;
    }
    _isRewardedAdReady = false;
    _isLoadingRewardedAd = false;
    _loadRewardedAd();
  }

  // Nettoyer les ressources
  void dispose() {
    print('🧹 Nettoyage des ressources AdService...');
    _rewardedAd?.dispose();
    _bannerAd?.dispose();
  }
}