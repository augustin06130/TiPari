import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/bet_service.dart';

class BetAmountScreen extends StatefulWidget {
  const BetAmountScreen({Key? key}) : super(key: key);

  @override
  State<BetAmountScreen> createState() => _BetAmountScreenState();
}

class _BetAmountScreenState extends State<BetAmountScreen> {
  final BetService _betService = BetService();
  
  late String betId;
  List<String> selectedMises = [];
  Map<String, double> miseAmounts = {}; // Montant pour chaque mise
  String currentAmount = '0';
  int selectedMiseIndex = 0;
  bool isLoading = false;
  String? errorMessage;
  bool _initialized = false;

  // Données du pari et devise
  Map<String, dynamic>? betData;
  String currencySymbol = '€';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_initialized) {
      final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;

      if (args == null || args['betId'] == null) {
        setState(() {
          errorMessage = 'Aucun ID de pari fourni.';
        });
      } else {
        betId = args['betId'];
        _initialized = true;
        _loadBetData();
      }
    }
  }

  Future<void> _loadBetData() async {
    setState(() {
      isLoading = true;
    });

    try {
      // Charger les données du pari
      final bet = await _betService.getBetById(betId);
      betData = bet.data() as Map<String, dynamic>;

      // Récupérer la devise
      if (betData!['deviseInfo'] != null) {
        currencySymbol = betData!['deviseInfo']['symbol'] ?? '€';
      }

      // Charger les mises sélectionnées par l'utilisateur
      final userChoices = await _betService.getUserMiseChoices(betId);
      
      setState(() {
        selectedMises = userChoices;
        // Initialiser les montants à 0
        for (String mise in selectedMises) {
          miseAmounts[mise] = 0.0;
        }
        isLoading = false;
      });

      if (selectedMises.isEmpty) {
        setState(() {
          errorMessage = 'Aucune mise sélectionnée. Retournez à l\'écran précédent.';
        });
      }

    } catch (e) {
      setState(() {
        errorMessage = 'Erreur lors du chargement: $e';
        isLoading = false;
      });
    }
  }

  void _onNumberPressed(String number) {
    setState(() {
      if (currentAmount == '0') {
        currentAmount = number;
      } else {
        currentAmount += number;
      }
      _updateCurrentMiseAmount();
    });
  }

  void _onDecimalPressed() {
    setState(() {
      if (!currentAmount.contains('.')) {
        currentAmount += '.';
      }
    });
  }

  void _onClearPressed() {
    setState(() {
      currentAmount = '0';
      _updateCurrentMiseAmount();
    });
  }

  void _onDeletePressed() {
    setState(() {
      if (currentAmount.length > 1) {
        currentAmount = currentAmount.substring(0, currentAmount.length - 1);
      } else {
        currentAmount = '0';
      }
      _updateCurrentMiseAmount();
    });
  }

  void _updateCurrentMiseAmount() {
    if (selectedMises.isNotEmpty && selectedMiseIndex < selectedMises.length) {
      final currentMise = selectedMises[selectedMiseIndex];
      final amount = double.tryParse(currentAmount) ?? 0.0;
      miseAmounts[currentMise] = amount;
    }
  }

  void _selectMise(int index) {
    setState(() {
      selectedMiseIndex = index;
      final mise = selectedMises[index];
      final amount = miseAmounts[mise] ?? 0.0;
      currentAmount = amount == 0.0 ? '0' : amount.toString();
    });
  }

  double _getTotalAmount() {
    return miseAmounts.values.fold(0.0, (sum, amount) => sum + amount);
  }

  Future<void> _saveBetAmounts() async {
    // Vérifier qu'au moins une mise a un montant
    final totalAmount = _getTotalAmount();
    if (totalAmount <= 0) {
      _showSnackBar('Veuillez saisir au moins un montant', isError: true);
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      // Sauvegarder les montants dans Firebase
      await _betService.updateUserMiseAmounts(betId, miseAmounts);
      
      _showSnackBar('Montants sauvegardés avec succès !');

      // Navigation vers l'écran suivant (par exemple, récapitulatif)
      Navigator.pushNamed(
        context,
        '/bet_summary', // Ou l'écran suivant de votre flow
        arguments: {'betId': betId},
      );

    } catch (e) {
      _showSnackBar('Erreur lors de la sauvegarde: $e', isError: true);
    } finally {
      setState(() {
        isLoading = false;
      });
    }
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
    if (errorMessage != null) {
      return _buildErrorScreen();
    }

    if (isLoading && selectedMises.isEmpty) {
      return _buildLoadingScreen();
    }

    return Scaffold(
      backgroundColor: const Color(0xFF111827), // gray-900
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            _buildHeader(),
            
            // Contenu principal
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            children: [
                              // Titre
                              const Text(
                                'Récapitulatif du pari et mise',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              
                              const SizedBox(height: 24),
                              
                              // Nom du pari
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1F2937), // gray-800
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFF374151), // gray-700
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    const Text(
                                      'pari',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Color(0xFF9CA3AF), // gray-400
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      betData?['nom'] ?? 'Chargement...',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                              
                              const SizedBox(height: 16),
                              
                              // Section mise sélectionnée
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1F2937), // gray-800
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFF374151), // gray-700
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    const Text(
                                      'mise',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Color(0xFF9CA3AF), // gray-400
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    
                                    // Liste des mises avec sélection
                                    ...selectedMises.asMap().entries.map((entry) {
                                      final index = entry.key;
                                      final mise = entry.value;
                                      final isSelected = index == selectedMiseIndex;
                                      final amount = miseAmounts[mise] ?? 0.0;
                                      
                                      return GestureDetector(
                                        onTap: () => _selectMise(index),
                                        child: Container(
                                          width: double.infinity,
                                          margin: const EdgeInsets.only(bottom: 8),
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: isSelected 
                                                ? const Color(0xFF065F46) // green-800
                                                : const Color(0xFF374151), // gray-700
                                            borderRadius: BorderRadius.circular(8),
                                            border: isSelected 
                                                ? Border.all(color: const Color(0xFF10B981), width: 2)
                                                : null,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  mise,
                                                  style: TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                                                    color: isSelected 
                                                        ? const Color(0xFF10B981)
                                                        : Colors.white,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                amount > 0 ? '$currencySymbol${amount.toStringAsFixed(2)}' : 'Montant',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                  color: amount > 0 
                                                      ? const Color(0xFF10B981)
                                                      : const Color(0xFF9CA3AF),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ],
                                ),
                              ),
                              
                              const SizedBox(height: 16),
                              
                              // Affichage du montant actuel
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1F2937), // gray-800
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFF374151), // gray-700
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    const Text(
                                      'montant',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Color(0xFF9CA3AF), // gray-400
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      '$currencySymbol$currentAmount',
                                      style: const TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF10B981), // green-500
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              
                              const SizedBox(height: 24),
                              
                              // Clavier numérique (style calculatrice)
                              _buildCalculatorKeypad(),
                              
                              const SizedBox(height: 24),
                              
                              // Total et bouton de validation
                              _buildBottomSection(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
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
                        color: Color(0xFF10B981), // green-500
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 48), // Équilibrer avec l'icône
        ],
      ),
    );
  }

  Widget _buildCalculatorKeypad() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937), // gray-800
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF374151), // gray-700
        ),
      ),
      child: Column(
        children: [
          // Ligne 1: 1, 2, 3
          Row(
            children: [
              _buildKeypadButton('1'),
              _buildKeypadButton('2'),
              _buildKeypadButton('3'),
            ],
          ),
          
          // Ligne 2: 4, 5, 6
          Row(
            children: [
              _buildKeypadButton('4'),
              _buildKeypadButton('5'),
              _buildKeypadButton('6'),
            ],
          ),
          
          // Ligne 3: 7, 8, 9
          Row(
            children: [
              _buildKeypadButton('7'),
              _buildKeypadButton('8'),
              _buildKeypadButton('9'),
            ],
          ),
          
          // Ligne 4: ., 0, C, ⌫
          Row(
            children: [
              _buildKeypadButton('.', onPressed: _onDecimalPressed),
              _buildKeypadButton('0'),
              _buildKeypadButton('C', 
                onPressed: _onClearPressed,
                backgroundColor: const Color(0xFFEF4444), // red-500
              ),
              _buildKeypadButton('⌫', 
                onPressed: _onDeletePressed,
                backgroundColor: const Color(0xFF6B7280), // gray-500
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKeypadButton(String text, {VoidCallback? onPressed, Color? backgroundColor}) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.all(4),
        height: 60,
        child: ElevatedButton(
          onPressed: onPressed ?? () => _onNumberPressed(text),
          style: ElevatedButton.styleFrom(
            backgroundColor: backgroundColor ?? const Color(0xFF374151), // gray-700
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 0,
          ),
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomSection() {
    final totalAmount = _getTotalAmount();
    
    return Column(
      children: [
        // Récapitulatif total
        if (totalAmount > 0) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF065F46), // green-800
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                const Text(
                  'Total de vos mises',
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF34D399), // green-400
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '$currencySymbol${totalAmount.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF10B981), // green-500
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 16),
        ],
        
        // Bouton de validation
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: isLoading ? null : _saveBetAmounts,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981), // green-500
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
                : Text(
                    totalAmount > 0 
                        ? 'Confirmer mes mises ($currencySymbol${totalAmount.toStringAsFixed(2)})'
                        : 'Saisir au moins un montant',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: const SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(
                color: Color(0xFF10B981),
              ),
              SizedBox(height: 16),
              Text(
                'Chargement des mises...',
                style: TextStyle(
                  color: Color(0xFFCBD5E1),
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  color: Colors.red,
                  size: 64,
                ),
                const SizedBox(height: 16),
                Text(
                  errorMessage!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                  ),
                  child: const Text('Retour'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}