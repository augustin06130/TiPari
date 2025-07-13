import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '/services/settings_service.dart';
import '/services/auth_service.dart';
import '/background/background_widget.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({Key? key}) : super(key: key);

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
        userData = results[0] as Map<String, dynamic>;
        notificationSettings = results[1] as Map<String, bool>;
        bettingPreferences = results[2] as Map<String, dynamic>;
        
        // Remplir les controllers
        // _nameController.text = userData['name'] ?? ''; TODO: delete this line in future
        _nameController.text = userData['displayName'] ?? '';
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
      body: RefreshIndicator(
        onRefresh: _loadSettings,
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
                        // Header
                        _buildHeader(),
                        const SizedBox(height: 24),

                        // Section Profil
                        _buildProfileSection(),
                        const SizedBox(height: 24),

                        // Section Notifications
                        _buildNotificationSection(),
                        const SizedBox(height: 24),

                        // Section Sécurité
                        _buildSecuritySection(),
                        const SizedBox(height: 24),

                        // Section Données et Confidentialité
                        _buildDataSection(),
                        const SizedBox(height: 24),

                        // Section Compte
                        _buildAccountSection(),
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
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paramètres',
                style: TextStyle(
                  fontSize: 24,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
          tooltip: 'Retour',
        ),
      ],
    );
  }

  Widget _buildProfileSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A3C),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('Profil'),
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
              color: const Color(0xFF111827),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.email, color: Colors.white54),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    userData['email'] ?? 'Email non disponible',
                    style: const TextStyle(color: Colors.white54, fontSize: 16),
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
                backgroundColor: const Color(0xFF00FFAA),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Sauvegarder le profil',
                style: TextStyle(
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
        color: const Color(0xFF1E2A3C),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('Notifications'),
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

  Widget _buildSecuritySection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A3C),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('Sécurité'),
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
        color: const Color(0xFF1E2A3C),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('Données et Confidentialité'),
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
    final user = _auth.currentUser;
    final bool isAnonymous = user?.isAnonymous ?? false;
    
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2A3C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isAnonymous ? const Color(0xFF00FFAA).withOpacity(0.3) : Colors.red.withOpacity(0.3), 
          width: 1
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Compte',
            style: TextStyle(
              color: isAnonymous ? const Color(0xFF00FFAA) : Colors.red.shade300,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),

          // Section pour compte anonyme
          if (isAnonymous) ...[
            // Message d'information pour compte anonyme
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF00FFAA).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF00FFAA).withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFF00FFAA)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Compte temporaire',
                          style: TextStyle(
                            color: Color(0xFF00FFAA),
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Créez un compte permanent pour sauvegarder vos données définitivement.',
                          style: TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Bouton créer un compte permanent
            _buildSettingsTile(
              title: 'Créer un compte permanent',
              subtitle: 'Sauvegarder vos données avec email et mot de passe',
              icon: Icons.account_circle_outlined,
              onTap: _showCreateAccountDialog,
              textColor: const Color(0xFF00FFAA),
            ),

            const Divider(color: Colors.white24, height: 32),
          ],

          // Actions communes
          _buildSettingsTile(
            title: 'Se déconnecter',
            subtitle: isAnonymous 
                ? 'Supprimer les données temporaires' 
                : 'Déconnexion de votre compte',
            icon: Icons.logout,
            onTap: _logout,
            textColor: Colors.orange,
          ),

          if (!isAnonymous)
            _buildSettingsTile(
              title: 'Supprimer le compte',
              subtitle: 'Suppression définitive de votre compte',
              icon: Icons.delete_forever,
              onTap: _showDeleteAccountDialog,
              textColor: Colors.red,
            ),

          if (isAnonymous)
            _buildSettingsTile(
              title: 'Supprimer les données',
              subtitle: 'Supprimer définitivement toutes les données temporaires',
              icon: Icons.delete_forever,
              onTap: _showDeleteAnonymousDataDialog,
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
        prefixIcon: Icon(icon, color: const Color(0xFF00FFAA)),
        filled: true,
        fillColor: const Color(0xFF111827),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF00FFAA)),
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
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(12),
      ),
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
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: const Color(0xFF00FFAA),
            inactiveThumbColor: Colors.white54,
            inactiveTrackColor: Colors.white24,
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
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, color: textColor ?? const Color(0xFF00FFAA)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: textColor ?? Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  color: textColor ?? const Color(0xFF00FFAA),
                ),
              ],
            ),
          ),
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

  void _showChangePasswordDialog() {
    final TextEditingController currentPasswordController = TextEditingController();
    final TextEditingController newPasswordController = TextEditingController();
    final TextEditingController confirmPasswordController = TextEditingController();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E2A3C),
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
                    borderSide: BorderSide(color: Color(0xFF00FFAA)),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00FFAA)),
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
                    borderSide: BorderSide(color: Color(0xFF00FFAA)),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00FFAA)),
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
                    borderSide: BorderSide(color: Color(0xFF00FFAA)),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF00FFAA)),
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
              child: const Text('Modifier', style: TextStyle(color: Color(0xFF00FFAA))),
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
          backgroundColor: const Color(0xFF1E2A3C),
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

  void _showCreateAccountDialog() {
    final TextEditingController emailController = TextEditingController();
    final TextEditingController passwordController = TextEditingController();
    final TextEditingController confirmPasswordController = TextEditingController();
    bool isLoading = false;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E2A3C),
              title: const Text(
                'Créer un compte permanent',
                style: TextStyle(color: Color(0xFF00FFAA)),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Vos données actuelles seront conservées et associées à votre nouveau compte.',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Email',
                      hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                      prefixIcon: const Icon(Icons.email, color: Color(0xFF00FFAA)),
                      enabledBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFF00FFAA)),
                      ),
                      focusedBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFF00FFAA)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Mot de passe (min. 6 caractères)',
                      hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                      prefixIcon: const Icon(Icons.lock, color: Color(0xFF00FFAA)),
                      enabledBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFF00FFAA)),
                      ),
                      focusedBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFF00FFAA)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: confirmPasswordController,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Confirmer le mot de passe',
                      hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                      prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF00FFAA)),
                      enabledBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFF00FFAA)),
                      ),
                      focusedBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFF00FFAA)),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isLoading ? null : () => Navigator.pop(context),
                  child: const Text('Annuler', style: TextStyle(color: Colors.white70)),
                ),
                TextButton(
                  onPressed: isLoading ? null : () async {
                    if (emailController.text.trim().isEmpty) {
                      _showErrorSnackBar('Veuillez entrer un email');
                      return;
                    }
                    
                    if (passwordController.text.length < 6) {
                      _showErrorSnackBar('Le mot de passe doit contenir au moins 6 caractères');
                      return;
                    }
                    
                    if (passwordController.text != confirmPasswordController.text) {
                      _showErrorSnackBar('Les mots de passe ne correspondent pas');
                      return;
                    }

                    setDialogState(() => isLoading = true);

                    try {
                      await _convertAnonymousToRegular(
                        emailController.text.trim(),
                        passwordController.text,
                      );
                      Navigator.pop(context);
                      _showSuccessSnackBar('Compte créé avec succès ! Vos données ont été conservées.');
                      // Recharger les paramètres pour mettre à jour l'interface
                      _loadSettings();
                    } catch (e) {
                      setDialogState(() => isLoading = false);
                      _showErrorSnackBar('Erreur: $e');
                    }
                  },
                  child: isLoading 
                      ? const SizedBox(
                          width: 16, 
                          height: 16, 
                          child: CircularProgressIndicator(
                            strokeWidth: 2, 
                            color: Color(0xFF00FFAA),
                          ),
                        )
                      : const Text('Créer le compte', style: TextStyle(color: Color(0xFF00FFAA))),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showDeleteAnonymousDataDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E2A3C),
          title: const Text(
            'Supprimer les données',
            style: TextStyle(color: Colors.red),
          ),
          content: const Text(
            'Êtes-vous sûr de vouloir supprimer toutes vos données temporaires ? Cette action est irréversible.',
            style: TextStyle(color: Colors.white),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler', style: TextStyle(color: Colors.white70)),
            ),
            TextButton(
              onPressed: () async {
                Navigator.pop(context);
                await _deleteAnonymousData();
              },
              child: const Text('Supprimer', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _convertAnonymousToRegular(String email, String password) async {
    try {
      final user = _auth.currentUser;
      if (user == null || !user.isAnonymous) {
        throw Exception('Aucun compte anonyme trouvé');
      }

      // Créer les credentials pour la conversion
      final credential = EmailAuthProvider.credential(email: email, password: password);
      
      // Convertir le compte anonyme en compte permanent
      final userCredential = await user.linkWithCredential(credential);
      
      // Mettre à jour le profil avec l'email
      await _settingsService.updateUserProfile(name: userData['name'] ?? 'Utilisateur');
      
      // Mettre à jour les données utilisateur dans Firestore
      await _settingsService.getUserData(); // Cela créera/mettra à jour le document avec le nouvel email
      
      print('✅ Compte anonyme converti avec succès');
      
    } catch (e) {
      print('❌ Erreur lors de la conversion: $e');
      
      // Gestion des erreurs spécifiques
      if (e.toString().contains('email-already-in-use')) {
        throw Exception('Cet email est déjà utilisé par un autre compte');
      } else if (e.toString().contains('invalid-email')) {
        throw Exception('Format d\'email invalide');
      } else if (e.toString().contains('weak-password')) {
        throw Exception('Le mot de passe est trop faible');
      } else {
        throw Exception('Erreur lors de la création du compte: $e');
      }
    }
  }

  Future<void> _deleteAnonymousData() async {
    try {
      final user = _auth.currentUser;
      if (user != null && user.isAnonymous) {
        // Supprimer le document Firestore
        await _settingsService.clearCache();
        
        // Supprimer l'utilisateur Firebase Auth
        await user.delete();
        
        // Rediriger vers la page de connexion
        if (mounted) {
          Navigator.of(context).pushReplacementNamed('/login');
        }
      }
    } catch (e) {
      _showErrorSnackBar('Erreur lors de la suppression: $e');
    }
  }

  Future<void> _logout() async {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E2A3C),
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
        backgroundColor: const Color(0xFF10B981),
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
        backgroundColor: const Color(0xFF00FFAA),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}