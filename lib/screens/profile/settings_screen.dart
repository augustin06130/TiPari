import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '/services/settings_service.dart';
import '/services/auth_service.dart'; // Votre service d'authentification existant

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsService _settingsService = SettingsService();
  final AuthService _authService = AuthService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _bioController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  // État des données
  Map<String, dynamic> userData = {};
  Map<String, bool> notificationSettings = {};
  Map<String, dynamic> bettingPreferences = {};
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      setState(() => isLoading = true);

      final results = await Future.wait([
        _settingsService.getUserData(),
        _settingsService.getNotificationSettings(),
        _settingsService.getBettingPreferences(),
      ]);

      setState(() {
        userData = results[0];
        notificationSettings = results[1] as Map<String, bool>;
        bettingPreferences = results[2];
        
        // Remplir les controllers
        _nameController.text = userData['name'] ?? '';
        _bioController.text = userData['bio'] ?? '';
        _phoneController.text = userData['phone'] ?? '';
        
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
      _showErrorSnackBar('Erreur lors du chargement: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E1E),
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
        ),
        title: const Text(
          'Paramètres',
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF00D4AA)),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Section Profil
                  _buildProfileSection(),
                  const SizedBox(height: 20),

                  // Section Notifications
                  _buildNotificationSection(),
                  const SizedBox(height: 20),

                  // Section Préférences de Paris
                  _buildBettingPreferencesSection(),
                  const SizedBox(height: 20),

                  // Section Sécurité
                  _buildSecuritySection(),
                  const SizedBox(height: 20),

                  // Section Données et Confidentialité
                  _buildDataSection(),
                  const SizedBox(height: 20),

                  // Section Compte
                  _buildAccountSection(),
                ],
              ),
            ),
    );
  }

  Widget _buildProfileSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF00D4AA), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Profil',
            style: TextStyle(
              color: Color(0xFF00D4AA),
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),

          // Nom
          _buildTextField(
            controller: _nameController,
            label: 'Nom',
            icon: Icons.person,
          ),
          const SizedBox(height: 15),

          // Bio
          _buildTextField(
            controller: _bioController,
            label: 'Biographie',
            icon: Icons.info,
            maxLines: 3,
          ),
          const SizedBox(height: 15),

          // Téléphone
          _buildTextField(
            controller: _phoneController,
            label: 'Téléphone',
            icon: Icons.phone,
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 20),

          // Email (non modifiable)
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.email, color: Colors.grey),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    userData['email'] ?? 'Email non disponible',
                    style: const TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Bouton Sauvegarder
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saveProfile,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00D4AA),
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Sauvegarder le profil',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF00D4AA), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Notifications',
            style: TextStyle(
              color: Color(0xFF00D4AA),
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),

          _buildSwitchTile(
            title: 'Notifications push',
            subtitle: 'Recevoir des notifications sur votre appareil',
            value: notificationSettings['pushNotifications'] ?? true,
            onChanged: (value) {
              setState(() {
                notificationSettings['pushNotifications'] = value;
              });
              _saveNotificationSettings();
            },
          ),

          _buildSwitchTile(
            title: 'Notifications email',
            subtitle: 'Recevoir des notifications par email',
            value: notificationSettings['emailNotifications'] ?? true,
            onChanged: (value) {
              setState(() {
                notificationSettings['emailNotifications'] = value;
              });
              _saveNotificationSettings();
            },
          ),

          _buildSwitchTile(
            title: 'Rappels de paris',
            subtitle: 'Rappels pour vos paris en cours',
            value: notificationSettings['betReminders'] ?? true,
            onChanged: (value) {
              setState(() {
                notificationSettings['betReminders'] = value;
              });
              _saveNotificationSettings();
            },
          ),

          _buildSwitchTile(
            title: 'Notifications d\'amis',
            subtitle: 'Activités de vos amis',
            value: notificationSettings['friendNotifications'] ?? true,
            onChanged: (value) {
              setState(() {
                notificationSettings['friendNotifications'] = value;
              });
              _saveNotificationSettings();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBettingPreferencesSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF00D4AA), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Préférences de Paris',
            style: TextStyle(
              color: Color(0xFF00D4AA),
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),

          // Mise par défaut
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Mise par défaut',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
              Row(
                children: [
                  Text(
                    '${bettingPreferences['defaultBetAmount']?.toStringAsFixed(0) ?? '10'}€',
                    style: const TextStyle(color: Color(0xFF00D4AA), fontSize: 16),
                  ),
                  IconButton(
                    onPressed: _showBetAmountDialog,
                    icon: const Icon(Icons.edit, color: Color(0xFF00D4AA)),
                  ),
                ],
              ),
            ],
          ),

          _buildSwitchTile(
            title: 'Confirmation automatique',
            subtitle: 'Confirmer automatiquement les paris',
            value: bettingPreferences['autoConfirmBets'] ?? false,
            onChanged: (value) {
              setState(() {
                bettingPreferences['autoConfirmBets'] = value;
              });
              _saveBettingPreferences();
            },
          ),

          _buildSwitchTile(
            title: 'Afficher changements de cotes',
            subtitle: 'Notifications lors des changements de cotes',
            value: bettingPreferences['showOddsChanges'] ?? true,
            onChanged: (value) {
              setState(() {
                bettingPreferences['showOddsChanges'] = value;
              });
              _saveBettingPreferences();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSecuritySection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF00D4AA), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sécurité',
            style: TextStyle(
              color: Color(0xFF00D4AA),
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),

          _buildSettingsTile(
            title: 'Changer le mot de passe',
            subtitle: 'Modifier votre mot de passe',
            icon: Icons.lock,
            onTap: _showChangePasswordDialog,
          ),

          _buildSettingsTile(
            title: 'Authentification à deux facteurs',
            subtitle: 'Sécuriser votre compte',
            icon: Icons.security,
            onTap: () {
              _showInfoSnackBar('Fonctionnalité bientôt disponible');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDataSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF00D4AA), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Données et Confidentialité',
            style: TextStyle(
              color: Color(0xFF00D4AA),
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),

          _buildSettingsTile(
            title: 'Exporter mes données',
            subtitle: 'Télécharger vos données personnelles',
            icon: Icons.download,
            onTap: _exportData,
          ),

          _buildSettingsTile(
            title: 'Vider le cache',
            subtitle: 'Supprimer les données temporaires',
            icon: Icons.cleaning_services,
            onTap: _clearCache,
          ),

          _buildSettingsTile(
            title: 'Politique de confidentialité',
            subtitle: 'Consulter notre politique',
            icon: Icons.privacy_tip,
            onTap: () {
              _showInfoSnackBar('Redirection vers la politique de confidentialité');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAccountSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF2A2A2A),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.red, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Compte',
            style: TextStyle(
              color: Colors.red,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),

          _buildSettingsTile(
            title: 'Se déconnecter',
            subtitle: 'Déconnexion de votre compte',
            icon: Icons.logout,
            onTap: _logout,
            textColor: Colors.orange,
          ),

          _buildSettingsTile(
            title: 'Supprimer le compte',
            subtitle: 'Suppression définitive de votre compte',
            icon: Icons.delete_forever,
            onTap: _showDeleteAccountDialog,
            textColor: Colors.red,
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: Colors.white),
      maxLines: maxLines,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        prefixIcon: Icon(icon, color: const Color(0xFF00D4AA)),
        filled: true,
        fillColor: const Color(0xFF1E1E1E),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: const Color(0xFF00D4AA).withOpacity(0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: const Color(0xFF00D4AA).withOpacity(0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF00D4AA)),
        ),
      ),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.7),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: const Color(0xFF00D4AA),
            inactiveThumbColor: Colors.grey,
            inactiveTrackColor: Colors.grey.withOpacity(0.3),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    Color? textColor,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon, color: textColor ?? const Color(0xFF00D4AA)),
        title: Text(
          title,
          style: TextStyle(
            color: textColor ?? Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            color: Colors.white.withOpacity(0.7),
            fontSize: 14,
          ),
        ),
        trailing: Icon(
          Icons.chevron_right,
          color: textColor ?? const Color(0xFF00D4AA),
        ),
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 0),
      ),
    );
  }

  // Méthodes d'actions
  Future<void> _saveProfile() async {
    try {
      await _settingsService.updateUserProfile(
        name: _nameController.text.trim(),
        bio: _bioController.text.trim(),
        phone: _phoneController.text.trim(),
      );
      _showSuccessSnackBar('Profil mis à jour avec succès');
    } catch (e) {
      _showErrorSnackBar('Erreur: $e');
    }
  }

  Future<void> _saveNotificationSettings() async {
    try {
      await _settingsService.saveNotificationSettings(
        pushNotifications: notificationSettings['pushNotifications']!,
        emailNotifications: notificationSettings['emailNotifications']!,
        betReminders: notificationSettings['betReminders']!,
        friendNotifications: notificationSettings['friendNotifications']!,
      );
    } catch (e) {
      _showErrorSnackBar('Erreur: $e');
    }
  }

  Future<void> _saveBettingPreferences() async {
    try {
      await _settingsService.saveBettingPreferences(
        defaultBetAmount: bettingPreferences['defaultBetAmount'],
        autoConfirmBets: bettingPreferences['autoConfirmBets'],
        showOddsChanges: bettingPreferences['showOddsChanges'],
        defaultBetType: bettingPreferences['defaultBetType'],
      );
    } catch (e) {
      _showErrorSnackBar('Erreur: $e');
    }
  }

  void _showBetAmountDialog() {
    final TextEditingController amountController = TextEditingController(
      text: bettingPreferences['defaultBetAmount']?.toString() ?? '10',
    );

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2A2A2A),
          title: const Text(
            'Mise par défaut',
            style: TextStyle(color: Colors.white),
          ),
          content: TextField(
            controller: amountController,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Montant en euros',
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
              suffixText: '€',
              suffixStyle: const TextStyle(color: Color(0xFF00D4AA)),
              enabledBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF00D4AA)),
              ),
              focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF00D4AA)),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () {
                final amount = double.tryParse(amountController.text);
                if (amount != null && amount > 0) {
                  setState(() {
                    bettingPreferences['defaultBetAmount'] = amount;
                  });
                  _saveBettingPreferences();
                  Navigator.pop(context);
                } else {
                  _showErrorSnackBar('Montant invalide');
                }
              },
              child: const Text('Sauvegarder', style: TextStyle(color: Color(0xFF00D4AA))),
            ),
          ],
        );
      },
    );
  }

  void _showChangePasswordDialog() {
    final TextEditingController currentPasswordController = TextEditingController();
    final TextEditingController newPasswordController = TextEditingController();
    final TextEditingController confirmPasswordController = TextEditingController();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2A2A2A),
          title: const Text(
            'Changer le mot de passe',
            style: TextStyle(color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentPasswordController,
                obscureText: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Mot de passe actuel',
                  hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00D4AA)),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00D4AA)),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: newPasswordController,
                obscureText: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Nouveau mot de passe',
                  hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00D4AA)),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00D4AA)),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: confirmPasswordController,
                obscureText: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Confirmer le nouveau mot de passe',
                  hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00D4AA)),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00D4AA)),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () async {
                if (newPasswordController.text != confirmPasswordController.text) {
                  _showErrorSnackBar('Les mots de passe ne correspondent pas');
                  return;
                }
                
                if (newPasswordController.text.length < 6) {
                  _showErrorSnackBar('Le mot de passe doit contenir au moins 6 caractères');
                  return;
                }

                try {
                  await _settingsService.changePassword(
                    currentPasswordController.text,
                    newPasswordController.text,
                  );
                  Navigator.pop(context);
                  _showSuccessSnackBar('Mot de passe modifié avec succès');
                } catch (e) {
                  _showErrorSnackBar('Erreur: $e');
                }
              },
              child: const Text('Modifier', style: TextStyle(color: Color(0xFF00D4AA))),
            ),
          ],
        );
      },
    );
  }

  void _showDeleteAccountDialog() {
    final TextEditingController passwordController = TextEditingController();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2A2A2A),
          title: const Text(
            'Supprimer le compte',
            style: TextStyle(color: Colors.red),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Cette action est irréversible. Toutes vos données seront définitivement supprimées.',
                style: TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: passwordController,
                obscureText: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Confirmez avec votre mot de passe',
                  hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Colors.red),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Colors.red),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () async {
                if (passwordController.text.isEmpty) {
                  _showErrorSnackBar('Veuillez entrer votre mot de passe');
                  return;
                }

                try {
                  await _settingsService.deleteAccount(passwordController.text);
                  Navigator.pop(context);
                  // Naviguer vers l'écran de connexion ou d'accueil
                  Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
                } catch (e) {
                  _showErrorSnackBar('Erreur: $e');
                }
              },
              child: const Text('Supprimer', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _logout() async {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2A2A2A),
          title: const Text(
            'Déconnexion',
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            'Êtes-vous sûr de vouloir vous déconnecter ?',
            style: TextStyle(color: Colors.white),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () async {
                try {
                  await _authService.signOut();
                  Navigator.pop(context);
                  Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
                } catch (e) {
                  _showErrorSnackBar('Erreur lors de la déconnexion: $e');
                }
              },
              child: const Text('Se déconnecter', style: TextStyle(color: Colors.orange)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _exportData() async {
    try {
      _showInfoSnackBar('Exportation des données en cours...');
      
      final data = await _settingsService.exportUserData();
      
      // Ici, vous pourriez implémenter l'export vers un fichier
      // Pour l'instant, on affiche juste un message de succès
      _showSuccessSnackBar('Données exportées avec succès');
      
      // Exemple d'implémentation :
      // final jsonString = json.encode(data);
      // await _saveToFile(jsonString);
      
    } catch (e) {
      _showErrorSnackBar('Erreur lors de l\'exportation: $e');
    }
  }

  Future<void> _clearCache() async {
    try {
      await _settingsService.clearCache();
      _showSuccessSnackBar('Cache vidé avec succès');
    } catch (e) {
      _showErrorSnackBar('Erreur lors du nettoyage: $e');
    }
  }

  // Méthodes utilitaires pour les SnackBars
  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showInfoSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF00D4AA),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}