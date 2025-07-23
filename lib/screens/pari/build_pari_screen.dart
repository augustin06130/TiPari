import 'package:flutter/material.dart';
import '../../services/bet_service.dart';
import '../../services/token_service.dart';

class BuildPariScreen extends StatefulWidget {
  const BuildPariScreen({super.key});

  @override
  _BuildPariScreenState createState() => _BuildPariScreenState();
}

class _BuildPariScreenState extends State<BuildPariScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomController = TextEditingController();
  bool _isLoading = false;

  final BetService _betService = BetService();
  final TokenService _tokenService = TokenService();

  // Variables pour les jetons
  int _tokenAmount = 10; // Montant par défaut
  int _currentTokenBalance = 0;
  bool _isLoadingTokens = true;

  @override
  void initState() {
    super.initState();
    _loadTokenBalance();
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

  @override
  void dispose() {
    _nomController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF2D3748),
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Créer un pari',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF2D3748),
              Color(0xFF1A202C),
            ],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: EdgeInsets.all(24.0),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 48,
                  ),
                  child: IntrinsicHeight(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                          
                          // Nom/Intitulé
                          _buildInputField(
                            controller: _nomController,
                            label: 'Nom du pari',
                            hint: 'Donnez un titre à votre pari',
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Veuillez saisir un nom pour le pari';
                              }
                              if (value.length < 3) {
                                return 'Le nom doit contenir au moins 3 caractères';
                              }
                              return null;
                            },
                          ),
                          SizedBox(height: 20),
                          
                          // Sélecteur de montant en jetons
                          _buildTokenAmountSelector(),

                          Expanded(
                            child: SizedBox(height: 40),
                          ),
                          
                          // Message d'information
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 20),
                            decoration: BoxDecoration(
                              color: _tokenAmount <= _currentTokenBalance && _currentTokenBalance > 0
                                  ? Colors.blue.withOpacity(0.2)
                                  : Colors.orange.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _tokenAmount <= _currentTokenBalance && _currentTokenBalance > 0
                                    ? Colors.blue.withOpacity(0.5)
                                    : Colors.orange.withOpacity(0.5),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _tokenAmount <= _currentTokenBalance && _currentTokenBalance > 0
                                      ? Icons.info_outline
                                      : Icons.warning_outlined,
                                  color: _tokenAmount <= _currentTokenBalance && _currentTokenBalance > 0
                                      ? Colors.blue
                                      : Colors.orange,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _currentTokenBalance == 0
                                        ? 'Vous devez avoir des jetons pour créer un pari. Gagnez-en d\'abord !'
                                        : (_tokenAmount > _currentTokenBalance
                                            ? 'Solde insuffisant. Réduisez votre mise à $_currentTokenBalance jetons maximum.'
                                            : 'Les $_tokenAmount jetons seront bloqués jusqu\'à la résolution du pari'),
                                    style: TextStyle(
                                      color: _tokenAmount <= _currentTokenBalance && _currentTokenBalance > 0
                                          ? Colors.blue
                                          : Colors.orange,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          
                          // Bouton Créer le pari
                          SizedBox(
                            height: 56,
                            child: ElevatedButton(
                              onPressed: _isLoading || _tokenAmount > _currentTokenBalance || _currentTokenBalance == 0
                                  ? null 
                                  : () {
                                      if (_formKey.currentState!.validate()) {
                                        _createPari();
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isLoading || _tokenAmount > _currentTokenBalance || _currentTokenBalance == 0
                                    ? Colors.grey 
                                    : const Color(0xFF48BB78),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 0,
                              ),
                              child: _isLoading 
                                  ? const CircularProgressIndicator(
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                      strokeWidth: 2,
                                    )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.add_circle_outline),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Créer le pari ($_tokenAmount jetons)',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                          SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // Sélecteur de montant en jetons
  Widget _buildTokenAmountSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Montant de la mise (en jetons)',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 12),
        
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
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Color(0xFF4A5568),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _tokenAmount <= _currentTokenBalance 
                  ? Color(0xFF48BB78) 
                  : Colors.red, 
              width: 2
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Montant personnalisé',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _tokenAmount <= _currentTokenBalance 
                          ? Color(0xFF48BB78) 
                          : Colors.red,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.monetization_on, color: Colors.amber, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          '$_tokenAmount',
                          style: TextStyle(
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
                      ? Color(0xFF48BB78) 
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
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ] else ...[
                const SizedBox(height: 20),
                Text(
                  'Vous n\'avez pas de jetons disponibles',
                  style: TextStyle(color: Colors.red, fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pushNamed(context, '/tokens');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFF10B981),
                    foregroundColor: Colors.white,
                  ),
                  child: Text('Gagner des jetons'),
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

  // Bouton de sélection rapide de jetons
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
                ? Color(0xFF48BB78) 
                : (canAfford ? Color(0xFF4A5568) : Colors.grey.withOpacity(0.3)),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected 
                  ? Color(0xFF48BB78) 
                  : (canAfford ? Color(0xFF6B7280) : Colors.grey),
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

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required String hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 8),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          validator: validator,
          style: TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey[400]),
            filled: true,
            fillColor: Color(0xFF4A5568),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Color(0xFF48BB78), width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.red, width: 1),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.red, width: 2),
            ),
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
        ),
      ],
    );
  }

void _createPari() async {
  FocusScope.of(context).unfocus();
  
  setState(() {
    _isLoading = true;
  });

  try {
    // Vérifications préalables renforcées
    if (_tokenAmount <= 0) {
      throw Exception('Le montant de la mise doit être supérieur à 0');
    }

    // Vérifier le solde en temps réel avant création
    final currentBalance = await _tokenService.getUserTokenBalance();
    if (_tokenAmount > currentBalance) {
      throw Exception('Solde de jetons insuffisant ($currentBalance/$_tokenAmount)');
    }

    if (currentBalance == 0) {
      throw Exception('Vous devez avoir au moins 1 jeton pour créer un pari');
    }

    // Créer le pari avec les jetons en utilisant la méthode corrigée
    final betId = await _betService.createBetWithTokens(
      nom: _nomController.text.trim(),
      description: 'Pari créé avec $_tokenAmount jetons',
      theme: 'Général',
      tokenAmount: _tokenAmount,
    );

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Pari créé avec $_tokenAmount jetons ! Code de jointure généré.'),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF48BB78),
          duration: const Duration(seconds: 3),
        ),
      );

      Navigator.pushReplacementNamed(
        context,
        '/bet_summary',
        arguments: {'betId': betId},
      );
    }
  } catch (e) {
    String errorMessage = 'Erreur lors de la création du pari';

    if (e.toString().contains('Utilisateur non connecté')) {
      errorMessage = 'Vous devez être connecté pour créer un pari';
    } else if (e.toString().contains('Solde de jetons insuffisant')) {
      errorMessage = 'Solde de jetons insuffisant pour créer ce pari';
    } else if (e.toString().contains('au moins 1 jeton')) {
      errorMessage = 'Vous devez avoir au moins 1 jeton pour créer un pari';
    } else if (e.toString().contains('Firebase')) {
      errorMessage = 'Erreur de connexion. Vérifiez votre internet.';
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(child: Text(errorMessage)),
            ],
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    }

    print('Erreur lors de la création du pari: $e');
  } finally {
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }
}
}