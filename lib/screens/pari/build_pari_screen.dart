import 'package:flutter/material.dart';
import '../../services/bet_service.dart';

class BuildPariScreen extends StatefulWidget {
  const BuildPariScreen({super.key});

  @override
  _BuildPariScreenState createState() => _BuildPariScreenState();
}

class _BuildPariScreenState extends State<BuildPariScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomController = TextEditingController();
  final _descriptionController = TextEditingController();
  String _selectedTheme = '';
  String _selectedDevise = '';
  final TextEditingController _customThemeController = TextEditingController();
  final TextEditingController _customDeviseController = TextEditingController();
  bool _isLoading = false;

  final BetService _betService = BetService();

  final List<String> _themes = [
    'Sport',
    'Politique',
    'Divertissement',
    'Technologie',
    'Économie',
    'Autre'
  ];

  final List<Map<String, String>> _devises = [
    {'code': 'EUR', 'name': 'Euro (€)', 'symbol': '€'},
    {'code': 'Pinte', 'name': 'Pinte', 'symbol': '🍺'},
    {'code': 'GBP', 'name': 'Livre sterling (£)', 'symbol': '£'},
    {'code': 'CHF', 'name': 'Franc suisse (CHF)', 'symbol': 'CHF'},
    {'code': 'OTHER', 'name': 'Autre devise', 'symbol': ''},
  ];

  @override
  void dispose() {
    _nomController.dispose();
    _descriptionController.dispose();
    _customThemeController.dispose();
    _customDeviseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF2D3748),
      // Importante: Cette propriété évite le redimensionnement quand le clavier s'ouvre
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Création de pari',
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
                // Permet le scroll quand le clavier est ouvert
                padding: EdgeInsets.all(24.0),
                child: ConstrainedBox(
                  // Assure une hauteur minimale
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 48, // 48 = padding total
                  ),
                  child: IntrinsicHeight(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Nom/Intitulé
                          _buildInputField(
                            controller: _nomController,
                            label: 'Nom/Intitulé',
                            hint: 'Donnez un titre à votre pari',
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Veuillez saisir un nom pour le pari';
                              }
                              return null;
                            },
                          ),
                          
                          SizedBox(height: 20),
                          
                          // Description
                          // _buildInputField(
                          //   controller: _descriptionController,
                          //   label: 'Description',
                          //   hint: 'Décrivez les détails de votre pari',
                          //   maxLines: 3,
                          //   validator: (value) {
                          //     if (value == null || value.isEmpty) {
                          //       return 'Veuillez ajouter une description';
                          //     }
                          //     return null;
                          //   },
                          // ),
                          
                          SizedBox(height: 20),
                          
                          // Thème
                          _buildThemeSelector(),
                          if (_selectedTheme == 'Autre')
                            Padding(
                              padding: const EdgeInsets.only(top: 12.0),
                              child: _buildInputField(
                                controller: _customThemeController,
                                label: 'Thème personnalisé',
                                hint: 'Entrez votre thème',
                                validator: (value) {
                                  if (_selectedTheme == 'Autre' && (value == null || value.isEmpty)) {
                                    return 'Veuillez saisir un thème personnalisé';
                                  }
                                  return null;
                                },
                              ),
                            ),
                          
                          SizedBox(height: 20),
                          
                          // Devise
                          _buildDeviseSelector(),
                          if (_selectedDevise == 'OTHER')
                            Padding(
                              padding: const EdgeInsets.only(top: 12.0),
                              child: _buildInputField(
                                controller: _customDeviseController,
                                label: 'Devise personnalisée',
                                hint: 'Entrez votre devise',
                                validator: (value) {
                                  if (_selectedDevise == 'OTHER' && (value == null || value.isEmpty)) {
                                    return 'Veuillez saisir une devise personnalisée';
                                  }
                                  return null;
                                },
                              ),
                            ),
                          
                          // Espace flexible qui s'adapte
                          Expanded(
                            child: SizedBox(height: 40), // Espace minimum
                          ),
                          
                          // Bouton Suivant
                          SizedBox(
                            height: 56,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : () {
                                if (_formKey.currentState!.validate() && 
                                    _selectedTheme.isNotEmpty && 
                                    _selectedDevise.isNotEmpty) {
                                  _createPari();
                                } else {
                                  String message = '';
                                  if (_selectedTheme.isEmpty) {
                                    message = 'Veuillez sélectionner un thème';
                                  } else if (_selectedDevise.isEmpty) {
                                    message = 'Veuillez sélectionner une devise';
                                  }
                                  
                                  if (message.isNotEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(message),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isLoading ? Colors.grey : Color(0xFF48BB78),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 0,
                              ),
                              child: _isLoading 
                                  ? CircularProgressIndicator(
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                      strokeWidth: 2,
                                    )
                                  : Text(
                                      'Suivant',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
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

  Widget _buildThemeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Thème (facultatif)',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 8),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: Color(0xFF4A5568),
            borderRadius: BorderRadius.circular(12),
            border: _selectedTheme.isEmpty 
                ? null 
                : Border.all(color: Color(0xFF48BB78), width: 2),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: _selectedTheme.isEmpty ? null : _selectedTheme,
              hint: Text(
                'Sélectionnez un thème',
                style: TextStyle(color: Colors.grey[400]),
              ),
              dropdownColor: Color(0xFF4A5568),
              icon: Icon(Icons.arrow_drop_down, color: Colors.white),
              style: TextStyle(color: Colors.white),
              items: _themes.map((String theme) {
                return DropdownMenuItem<String>(
                  value: theme,
                  child: Text(theme),
                );
              }).toList(),
              onChanged: (String? newValue) {
                setState(() {
                  _selectedTheme = newValue ?? '';
                });
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDeviseSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Devise',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 8),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: Color(0xFF4A5568),
            borderRadius: BorderRadius.circular(12),
            border: _selectedDevise.isEmpty 
                ? Border.all(color: Colors.red.withOpacity(0.5), width: 1)
                : Border.all(color: Color(0xFF48BB78), width: 2),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: _selectedDevise.isEmpty ? null : _selectedDevise,
              hint: Text(
                'Sélectionnez une devise',
                style: TextStyle(color: Colors.grey[400]),
              ),
              dropdownColor: Color(0xFF4A5568),
              icon: Icon(Icons.arrow_drop_down, color: Colors.white),
              style: TextStyle(color: Colors.white),
              items: _devises.map((Map<String, String> devise) {
                return DropdownMenuItem<String>(
                  value: devise['code'],
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        child: Text(
                          devise['symbol']!,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          devise['name']!,
                          style: TextStyle(fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (String? newValue) {
                setState(() {
                  _selectedDevise = newValue ?? '';
                });
              },
            ),
          ),
        ),
        if (_selectedDevise.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 16),
            child: Text(
              'Veuillez sélectionner une devise',
              style: TextStyle(
                color: Colors.red,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  void _createPari() async {
    // Fermer le clavier avant de procéder
    FocusScope.of(context).unfocus();
    
    setState(() {
      _isLoading = true;
    });

    try {
      // Déterminer le thème à utiliser
      String themeToUse = _selectedTheme == 'Autre'
          ? _customThemeController.text.trim()
          : _selectedTheme;

      // Déterminer la devise à utiliser
      Map<String, String> deviseInfo;
      if (_selectedDevise == 'OTHER') {
        deviseInfo = {
          'code': 'OTHER',
          'name': _customDeviseController.text.trim(),
          'symbol': '',
        };
      } else {
        deviseInfo = _devises.firstWhere(
          (devise) => devise['code'] == _selectedDevise,
          orElse: () => {'code': 'EUR', 'name': 'Euro (€)', 'symbol': '€'},
        );
      }

      // Création du pari via le service
      String betId = await _betService.createBet(
        nom: _nomController.text.trim(),
        description: _descriptionController.text.trim(),
        theme: themeToUse,
        devise: 0.0,
      );

      // Mise à jour avec les informations de devise
      await _betService.updateBet(betId, {
        'deviseInfo': {
          'code': deviseInfo['code'],
          'name': deviseInfo['name'],
          'symbol': deviseInfo['symbol'],
        },
      });

      if (context.mounted) {
        Navigator.pushNamed(
          context,
          '/bet_summary',
          arguments: {
            'betId': betId,
          },
        );
      }
    } catch (e) {
      // Gestion des erreurs
      String errorMessage = 'Erreur lors de la création du pari';

      if (e.toString().contains('Utilisateur non connecté')) {
        errorMessage = 'Vous devez être connecté pour créer un pari';
      } else if (e.toString().contains('Firebase')) {
        errorMessage = 'Erreur de connexion. Vérifiez votre internet.';
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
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