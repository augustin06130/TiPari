import 'package:flutter/material.dart';
import '../../services/bet_service.dart'; // Ajoutez cette import dans votre projet

class BuildPariScreen extends StatefulWidget {
  @override
  _BuildPariScreenState createState() => _BuildPariScreenState();
}

class _BuildPariScreenState extends State<BuildPariScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _deviseController = TextEditingController();
  String _selectedTheme = '';
  bool _isLoading = false;

  final BetService _betService = BetService();

  final List<String> _themes = [
    'Sport',
    'Politique',
    'Divertissement',
    'Technologie',
    'Économie',
    'Autre'
  ]; //TODO faire une collection de thèmes pour pouvoir les utiliser dans l'onglet categories

  @override
  void dispose() {
    _nomController.dispose();
    _descriptionController.dispose();
    _deviseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF2D3748), // Couleur de fond sombre comme votre app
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
          child: Padding(
            padding: EdgeInsets.all(24.0),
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
                  _buildInputField(
                    controller: _descriptionController,
                    label: 'Description',
                    hint: 'Décrivez les détails de votre pari',
                    maxLines: 3,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Veuillez ajouter une description';
                      }
                      return null;
                    },
                  ),
                  
                  SizedBox(height: 20),
                  
                  // Thème
                  _buildThemeSelector(),
                  
                  SizedBox(height: 20),
                  
                  // Devise
                  _buildInputField(
                    controller: _deviseController,
                    label: 'Devise',
                    hint: 'Montant du pari (€)',
                    keyboardType: TextInputType.number,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Veuillez saisir un montant';
                      }
                      if (double.tryParse(value) == null) {
                        return 'Veuillez saisir un montant valide';
                      }
                      return null;
                    },
                  ),
                  
                  Spacer(),
                  
                  // Bouton Suivant
                  Container(
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : () {
                        if (_formKey.currentState!.validate() && _selectedTheme.isNotEmpty) {
                          // Logique de création du pari
                          _createPari();
                        } else if (_selectedTheme.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Veuillez sélectionner un thème'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isLoading ? Colors.grey : Color(0xFF48BB78), // Vert comme votre bouton de connexion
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

void _createPari() async {
  setState(() {
    _isLoading = true;
  });

  try {
    // Validation des données
    double devise = double.parse(_deviseController.text);

    // Création du pari via le service
    String betId = await _betService.createBet(
      nom: _nomController.text.trim(),
      description: _descriptionController.text.trim(),
      theme: _selectedTheme,
      devise: devise,
    );

    if (context.mounted) {
      Navigator.pushNamed(
        context,
        '/add_user', // Redirige vers l'écran d'ajout de participants
        arguments: {
          'betId': betId, // Assurez-vous de passer l'ID du pari créé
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