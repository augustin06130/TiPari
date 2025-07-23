import 'package:flutter/material.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/bet_service.dart';
import '../../services/auth_service.dart';
import '../../services/token_service.dart';

class JoinBetScreen extends StatefulWidget {
  const JoinBetScreen({super.key});

  @override
  State<JoinBetScreen> createState() => _JoinBetScreenState();
}

class _JoinBetScreenState extends State<JoinBetScreen> {
  final BetService _betService = BetService();
  final AuthService _authService = AuthService();
  final TokenService _tokenService = TokenService();
  final TextEditingController _codeController = TextEditingController();
  
  bool isLoading = false;
  bool isScanning = false;
  bool showTokenSelection = false;
  QRViewController? qrController;
  final GlobalKey qrKey = GlobalKey(debugLabel: 'QR');

  // Variables pour les jetons
  int _tokenAmount = 10; // Montant par défaut
  int _currentTokenBalance = 0;
  bool _isLoadingTokens = true;
  Map<String, dynamic>? _betToJoin; // Stocke les infos du pari à rejoindre
  String? _betIdToJoin; // Stocke l'ID du pari à rejoindre

  @override
  void initState() {
    super.initState();
    _loadTokenBalance();
  }

  @override
  void dispose() {
    qrController?.dispose();
    _codeController.dispose();
    super.dispose();
  }

  // Charger le solde de jetons
  Future<void> _loadTokenBalance() async {
    try {
      final balance = await _tokenService.getUserTokenBalance();
      setState(() {
        _currentTokenBalance = balance;
        _isLoadingTokens = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingTokens = false;
      });
      print('Erreur lors du chargement du solde: $e');
    }
  }

  Future<void> _requestCameraPermission() async {
    final status = await Permission.camera.request();
    if (status.isDenied) {
      _showSnackBar('Permission caméra refusée', isError: true);
    }
  }

  // Parser le QR code pour extraire l'ID du pari
  String? _parseBetIdFromQrCode(String qrData) {
    try {
      print('QR Code scanné: $qrData'); // Debug
      
      // Format attendu: "TiPari-{betId}-{code}" ou juste "{betId}"
      if (qrData.startsWith('https://tipari-e0742.web.app/#/bet_summary/')) {
        final parts = qrData.split('-');
        if (parts.length >= 2) {
          return parts[1]; // Retourner le betId
        }
      }
      
      // Si ce n'est pas au format TiPari, on assume que c'est directement un betId
      return qrData.trim();
    } catch (e) {
      print('Erreur lors du parsing du QR code: $e');
      return null;
    }
  }

  // Déterminer si on doit chercher par ID ou par code
  Future<String?> _findBetId(String input) async {
    try {
      String searchValue = input.trim();
      
      // Si l'input a exactement 6 chiffres, c'est probablement un code
      if (RegExp(r'^\d{6}$').hasMatch(searchValue)) {
        print('Recherche par code: $searchValue');
        return await _findBetByCode(searchValue);
      } else {
        // Sinon, on assume que c'est un betId
        print('Recherche par ID: $searchValue');
        return searchValue;
      }
    } catch (e) {
      print('Erreur lors de la recherche: $e');
      return null;
    }
  }

  // Chercher un pari par son code
  Future<String?> _findBetByCode(String code) async {
    try {
      return await _betService.findBetIdByJoinCode(code);
    } catch (e) {
      print('Erreur lors de la recherche par code: $e');
      return null;
    }
  }

  // NOUVELLE MÉTHODE: Validation et préparation avant rejoindre
  Future<void> _prepareBetJoin(String input) async {
  if (input.trim().isEmpty) {
    _showSnackBar('Veuillez saisir un code', isError: true);
    return;
  }

  setState(() {
    isLoading = true;
  });

  try {
    // Déterminer le betId à partir de l'input
    String? betId = await _findBetId(input);
    
    if (betId == null) {
      _showSnackBar('Code invalide. Le pari n\'existe pas.', isError: true);
      return;
    }

    print('BetId trouvé: $betId');

    // Vérifier que le pari existe et récupérer ses informations
    final bet = await _betService.getBetById(betId);
    final data = bet.data() as Map<String, dynamic>;
    
    print('Données du pari: ${data['nom']}');
    
    // Vérifier que l'utilisateur n'est pas le créateur
    final currentUserId = _authService.currentUser?.uid ?? '';
    if (data['creatorUid'] == currentUserId) {
      _showSnackBar('Vous ne pouvez pas rejoindre votre propre pari', isError: true);
      return;
    }

    // Vérifier que l'utilisateur ne participe pas déjà
    final participants = List<String>.from(data['participants'] ?? []);
    if (participants.contains(currentUserId)) {
      _showSnackBar('Vous participez déjà à ce pari', isError: true);
      return;
    }

    // Récupérer les informations sur les jetons du pari
    final tokenInfo = await _betService.getBetTokenInfo(betId);
    final suggestedAmount = tokenInfo['suggestedAmount'] ?? 10;
    
    // Vérifier si l'utilisateur a des jetons
    if (_currentTokenBalance == 0) {
      _showSnackBar('Vous n\'avez aucun jeton disponible. Gagnez des jetons pour rejoindre ce pari.', isError: true);
      return;
    }
    
    // Afficher un avertissement si le solde est insuffisant pour la mise suggérée
    if (_currentTokenBalance < suggestedAmount) {
      _showSnackBar('Solde insuffisant pour la mise suggérée ($suggestedAmount jetons). Vous pouvez miser jusqu\'à $_currentTokenBalance jetons.', isError: false);
    }

    // Stocker les infos du pari et passer à la sélection de jetons
    setState(() {
      _betToJoin = data;
      _betIdToJoin = betId;
      showTokenSelection = true;
      
      // Définir un montant par défaut basé sur le pari et le solde disponible
      _tokenAmount = suggestedAmount.clamp(1, _currentTokenBalance);
    });

  } catch (e) {
    print('Erreur complète: $e');
    String errorMessage = 'Erreur lors de la recherche du pari';
    
    if (e.toString().contains('Pari non trouvé')) {
      errorMessage = 'Code invalide. Le pari n\'existe pas.';
    } else if (e.toString().contains('participez déjà')) {
      errorMessage = 'Vous participez déjà à ce pari';
    } else if (e.toString().contains('propre pari')) {
      errorMessage = 'Vous ne pouvez pas rejoindre votre propre pari';
    }
    
    _showSnackBar(errorMessage, isError: true);
  } finally {
    if (mounted) {
      setState(() {
        isLoading = false;
      });
    }
  }
}
  // NOUVELLE MÉTHODE: Rejoindre le pari avec les jetons sélectionnés
  Future<void> _joinBetWithSelectedTokens() async {
  if (_betIdToJoin == null || _betToJoin == null) return;

  // Vérifications strictes avant de rejoindre
  if (_currentTokenBalance == 0) {
    _showSnackBar('Vous n\'avez aucun jeton disponible. Gagnez des jetons pour rejoindre ce pari.', isError: true);
    return;
  }

  if (_tokenAmount <= 0) {
    _showSnackBar('Le montant de la mise doit être supérieur à 0', isError: true);
    return;
  }

  if (_tokenAmount > _currentTokenBalance) {
    _showSnackBar('Solde de jetons insuffisant. Vous avez $_currentTokenBalance jetons, $_tokenAmount requis.', isError: true);
    return;
  }

  setState(() {
    isLoading = true;
  });

  try {
    // Vérifier une dernière fois le solde avant déduction
    final currentBalance = await _tokenService.getUserTokenBalance();
    if (currentBalance < _tokenAmount) {
      throw Exception('Solde de jetons insuffisant. Solde actuel: $currentBalance jetons.');
    }

    // UTILISER LA NOUVELLE MÉTHODE CORRIGÉE du BetService
    await _betService.joinBetWithTokens(_betIdToJoin!, _tokenAmount);

    _showSnackBar('Pari rejoint avec $_tokenAmount jetons !');

    // Navigation vers l'écran de résumé du pari
    if (mounted) {
      Navigator.pushReplacementNamed(
        context,
        '/bet_summary',
        arguments: {'betId': _betIdToJoin},
      );
    }

  } catch (e) {
    print('❌ Erreur complète: $e');
    
    String errorMessage = 'Erreur lors de la participation au pari';
    
    if (e.toString().contains('Solde de jetons insuffisant')) {
      errorMessage = 'Solde de jetons insuffisant pour cette mise';
    } else if (e.toString().contains('participez déjà')) {
      errorMessage = 'Vous participez déjà à ce pari';
    } else if (e.toString().contains('propre pari')) {
      errorMessage = 'Vous ne pouvez pas rejoindre votre propre pari';
    } else if (e.toString().contains('Firebase')) {
      errorMessage = 'Erreur de connexion. Vérifiez votre internet.';
    }
    
    _showSnackBar(errorMessage, isError: true);
    
    // Recharger le solde après une erreur
    _loadTokenBalance();
  } finally {
    if (mounted) {
      setState(() {
        isLoading = false;
      });
    }
  }
}

  void _onQRViewCreated(QRViewController controller) {
    setState(() {
      qrController = controller;
    });
    
    controller.scannedDataStream.listen((scanData) {
      if (scanData.code != null && !isLoading) {
        print('QR Code détecté: ${scanData.code}'); // Debug
        
        qrController?.pauseCamera();
        setState(() {
          isScanning = false;
        });
        
        // Parser le QR code pour extraire l'ID du pari
        String? betId = _parseBetIdFromQrCode(scanData.code!);
        if (betId != null) {
          _prepareBetJoin(betId); // MODIFIÉ: Utiliser la nouvelle méthode
        } else {
          _showSnackBar('QR Code invalide', isError: true);
        }
      }
    });
  }

  void _startScanning() async {
    final permissionStatus = await Permission.camera.status;
    if (permissionStatus.isDenied) {
      await _requestCameraPermission();
      return;
    }

    setState(() {
      isScanning = true;
    });
  }

  void _stopScanning() {
    qrController?.pauseCamera();
    setState(() {
      isScanning = false;
    });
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: SafeArea(
        child: Column(
          children: [
            // Header avec flèche retour et titre
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () {
                      if (showTokenSelection) {
                        setState(() {
                          showTokenSelection = false;
                          _betToJoin = null;
                          _betIdToJoin = null;
                        });
                      } else {
                        Navigator.pop(context);
                      }
                    },
                  ),
                  Expanded(
                    child: Center(
                      child: RichText(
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
                                color: Color(0xFF10B981),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),

            // Contenu principal
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F2937),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: showTokenSelection 
                      ? _buildTokenSelectionView()
                      : (isScanning ? _buildScannerView() : _buildMainContent()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // NOUVELLE MÉTHODE: Vue de sélection des jetons
  Widget _buildTokenSelectionView() {
    final suggestedAmount = (_betToJoin!['tokenAmount'] as num?)?.toInt() ?? 10;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // En-tête avec info du pari
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF065F46),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF10B981)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle, color: const Color(0xFF10B981), size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Pari trouvé !',
                      style: const TextStyle(
                        color: Color(0xFF10B981),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _betToJoin!['nom'] ?? 'Pari sans nom',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Mise suggérée: $suggestedAmount jetons',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Affichage du solde de jetons
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF10B981)),
          ),
          child: Row(
            children: [
              Icon(Icons.monetization_on, color: Colors.amber, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Votre solde de jetons',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                    _isLoadingTokens
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                            ),
                          )
                        : Text(
                            '$_currentTokenBalance jetons',
                            style: const TextStyle(
                              color: Color(0xFF10B981),
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _loadTokenBalance,
                icon: Icon(
                  Icons.refresh,
                  color: Color(0xFF10B981),
                ),
                tooltip: 'Actualiser le solde',
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Sélecteur de montant en jetons (repris de BuildPariScreen)
        _buildTokenAmountSelector(),

        const SizedBox(height: 32),

        // Bouton rejoindre avec validation stricte des jetons
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: (_currentTokenBalance == 0 || _tokenAmount > _currentTokenBalance || isLoading)
                ? null 
                : _joinBetWithSelectedTokens,
            style: ElevatedButton.styleFrom(
              backgroundColor: (_currentTokenBalance == 0 || _tokenAmount > _currentTokenBalance || isLoading)
                  ? Colors.grey.shade600
                  : const Color(0xFF10B981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: isLoading 
                ? const CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    strokeWidth: 2,
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _currentTokenBalance == 0 
                            ? Icons.warning 
                            : (_tokenAmount > _currentTokenBalance 
                                ? Icons.error_outline 
                                : Icons.add_circle_outline),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _currentTokenBalance == 0 
                            ? 'Aucun jeton disponible'
                            : (_tokenAmount > _currentTokenBalance 
                                ? 'Solde insuffisant'
                                : 'Rejoindre avec $_tokenAmount jetons'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        
        // Message d'aide si pas assez de jetons
        if (_currentTokenBalance == 0 || _tokenAmount > _currentTokenBalance) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      _currentTokenBalance == 0 ? Icons.warning : Icons.info_outline,
                      color: Colors.orange,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _currentTokenBalance == 0 
                            ? 'Vous devez avoir des jetons pour rejoindre un pari'
                            : 'Solde insuffisant pour cette mise',
                        style: const TextStyle(
                          color: Colors.orange,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  _currentTokenBalance == 0 
                      ? 'Gagnez des jetons gratuitement en utilisant l\'application quotidiennement ou en complétant des défis.'
                      : 'Réduisez votre mise à $_currentTokenBalance jetons maximum ou gagnez plus de jetons.',
                  style: const TextStyle(
                    color: Colors.orange,
                    fontSize: 14,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pushNamed(context, '/tokens');
                  },
                  icon: const Icon(Icons.monetization_on, color: Colors.white),
                  label: const Text(
                    'Gagner des jetons',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // Sélecteur de montant en jetons (repris et adapté de BuildPariScreen)
  Widget _buildTokenAmountSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Choisissez votre mise (en jetons)',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        
        // Sélecteur rapide
        if (_currentTokenBalance > 0) ...[
          Row(
            children: [
              if (_currentTokenBalance >= 5) _buildQuickTokenButton(5),
              if (_currentTokenBalance >= 5) const SizedBox(width: 8),
              if (_currentTokenBalance >= 10) _buildQuickTokenButton(10),
              if (_currentTokenBalance >= 10) const SizedBox(width: 8),
              if (_currentTokenBalance >= 25) _buildQuickTokenButton(25),
              if (_currentTokenBalance >= 25) const SizedBox(width: 8),
              if (_currentTokenBalance >= 50) _buildQuickTokenButton(50),
            ],
          ),
          const SizedBox(height: 16),
        ],
        
        // Slider personnalisé
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF374151),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _tokenAmount <= _currentTokenBalance 
                  ? const Color(0xFF10B981) 
                  : Colors.red, 
              width: 2
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Montant personnalisé',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _tokenAmount <= _currentTokenBalance 
                          ? const Color(0xFF10B981) 
                          : Colors.red,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.monetization_on, color: Colors.amber, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          '$_tokenAmount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_currentTokenBalance > 0) ...[
                Slider(
                  value: _tokenAmount.toDouble().clamp(1, _currentTokenBalance.toDouble()),
                  min: 1,
                  max: _currentTokenBalance.toDouble().clamp(1, 1000),
                  divisions: (_currentTokenBalance.clamp(1, 100) - 1).clamp(1, 99),
                  activeColor: _tokenAmount <= _currentTokenBalance 
                      ? const Color(0xFF10B981) 
                      : Colors.red,
                  inactiveColor: Colors.white24,
                  onChanged: (value) {
                    setState(() {
                      _tokenAmount = value.round();
                    });
                  },
                ),
                Text(
                  'Maximum: $_currentTokenBalance jetons',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ] else ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.warning, color: Colors.red, size: 24),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Aucun jeton disponible',
                              style: TextStyle(
                                color: Colors.red,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Vous devez avoir des jetons pour rejoindre un pari. Gagnez des jetons gratuitement !',
                        style: TextStyle(color: Colors.red, fontSize: 14),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pushNamed(context, '/tokens');
                        },
                        icon: const Icon(Icons.monetization_on, color: Colors.white),
                        label: const Text(
                          'Gagner des jetons maintenant',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        
        // Validation du montant
        if (_tokenAmount > _currentTokenBalance && _currentTokenBalance > 0) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.red.withOpacity(0.2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.red),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning, color: Colors.red, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Solde insuffisant. Vous avez $_currentTokenBalance jetons.',
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // Bouton de sélection rapide de jetons (repris de BuildPariScreen)
  Widget _buildQuickTokenButton(int amount) {
    final isSelected = _tokenAmount == amount;
    final canAfford = amount <= _currentTokenBalance;
    
    return Expanded(
      child: GestureDetector(
        onTap: canAfford ? () {
          setState(() {
            _tokenAmount = amount;
          });
        } : null,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected 
                ? const Color(0xFF10B981) 
                : (canAfford ? const Color(0xFF374151) : Colors.grey.withOpacity(0.3)),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected 
                  ? const Color(0xFF10B981) 
                  : (canAfford ? const Color(0xFF6B7280) : Colors.grey),
              width: 2,
            ),
          ),
          child: Column(
            children: [
              Icon(
                Icons.monetization_on, 
                color: canAfford 
                    ? (isSelected ? Colors.white : Colors.amber) 
                    : Colors.grey,
                size: 20,
              ),
              const SizedBox(height: 4),
              Text(
                '$amount',
                style: TextStyle(
                  color: canAfford 
                      ? (isSelected ? Colors.white : Colors.white70) 
                      : Colors.grey,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Titre "rejoindre un pari"
        const Text(
          'rejoindre un pari',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 24),

        // Section Scanner QR Code
        _buildScanSection(),
        
        const SizedBox(height: 32),
        
        // Séparateur avec "OU"
        _buildDividerWithText(),
        
        const SizedBox(height: 32),
        
        // Section Saisie manuelle du code
        _buildManualCodeSection(),
        
        const SizedBox(height: 48),
        
        // Bouton suivant
        _buildNextButton(),
      ],
    );
  }

  Widget _buildScanSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Scanner le QR code',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          height: 120,
          decoration: BoxDecoration(
            color: const Color(0xFF374151),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF10B981),
              width: 2,
              style: BorderStyle.solid,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: isLoading ? null : _startScanning,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.qr_code_scanner,
                    size: 48,
                    color: isLoading ? Colors.grey : const Color(0xFF10B981),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isLoading ? 'Traitement...' : 'Prendre le QR code',
                    style: TextStyle(
                      color: isLoading ? Colors.grey : const Color(0xFF10B981),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDividerWithText() {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 1,
            color: const Color(0xFF374151),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'OU',
            style: TextStyle(
              color: Color(0xFF9CA3AF),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 1,
            color: const Color(0xFF374151),
          ),
        ),
      ],
    );
  }

  Widget _buildManualCodeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Entrer le code manuellement',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF374151),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF4B5563),
            ),
          ),
          child: TextField(
            controller: _codeController,
            enabled: !isLoading,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              letterSpacing: 1.5,
            ),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              hintText: 'Saisir le code du pari (6 chiffres)',
              hintStyle: TextStyle(
                color: Color(0xFF9CA3AF),
                fontSize: 14,
              ),
              border: InputBorder.none,
              contentPadding: EdgeInsets.all(16),
            ),
            keyboardType: TextInputType.number,
            maxLength: 6,
            buildCounter: (context, {required currentLength, required isFocused, maxLength}) => null,
            onChanged: (value) {
              // Garder seulement les chiffres
              final numericValue = value.replaceAll(RegExp(r'[^0-9]'), '');
              if (value != numericValue) {
                _codeController.value = _codeController.value.copyWith(
                  text: numericValue,
                  selection: TextSelection.collapsed(offset: numericValue.length),
                );
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildNextButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: isLoading 
            ? null 
            : () => _prepareBetJoin(_codeController.text), // MODIFIÉ: Utiliser _prepareBetJoin
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF10B981),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 0,
        ),
        child: isLoading
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : const Text(
                'Continuer',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }

  Widget _buildScannerView() {
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: MediaQuery.of(context).size.height * 0.6,
        maxHeight: MediaQuery.of(context).size.height * 0.8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Titre du scanner
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Scanner le QR code',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              IconButton(
                onPressed: _stopScanning,
                icon: const Icon(
                  Icons.close,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          // Zone de scan avec hauteur contrainte
          Flexible(
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(
                minHeight: 250,
                maxHeight: 400,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF10B981),
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: QRView(
                  key: qrKey,
                  onQRViewCreated: _onQRViewCreated,
                  overlay: QrScannerOverlayShape(
                    borderColor: const Color(0xFF10B981),
                    borderRadius: 10,
                    borderLength: 30,
                    borderWidth: 5,
                    cutOutSize: 200,
                  ),
                  onPermissionSet: (ctrl, p) => _onPermissionSet(context, ctrl, p),
                ),
              ),
            ),
          ),
          
          const SizedBox(height: 16),
          
          // Instructions
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF065F46),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  color: Color(0xFF10B981),
                  size: 20,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Positionnez le QR code dans le cadre pour le scanner automatiquement',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _onPermissionSet(BuildContext context, QRViewController ctrl, bool p) {
    if (!p) {
      _showSnackBar('Permission caméra refusée', isError: true);
      setState(() {
        isScanning = false;
      });
    }
  }
}