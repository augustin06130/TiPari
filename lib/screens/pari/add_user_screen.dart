import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'dart:math';
import '../../services/bet_service.dart';

class AddParticipantsScreen extends StatefulWidget {
  const AddParticipantsScreen({Key? key}) : super(key: key);

  @override
  State<AddParticipantsScreen> createState() => _AddParticipantsScreenState();
}

class _AddParticipantsScreenState extends State<AddParticipantsScreen> {
  final BetService _betService = BetService();

  late String betId;
  late String betCode;
  bool copied = false;
  bool isLoading = true;
  String? errorMessage;
  bool _betIdInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_betIdInitialized) {
      final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;

      if (args == null || args['betId'] == null) {
        setState(() {
          errorMessage = 'Aucun ID de pari fourni.';
          isLoading = false;
        });
      } else {
        betId = args['betId'];
        _betIdInitialized = true;
        _initializeBetCode();
      }
    }
  }

  Future<void> _initializeBetCode() async {
    try {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });

      _generateBetCode();
      await _saveBetCodeToFirebase();

      setState(() {
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = e.toString();
      });
    }
  }

  void _generateBetCode() {
    final random = Random();
    betCode = (100000 + random.nextInt(900000)).toString();
  }

  Future<void> _saveBetCodeToFirebase() async {
    try {
      final qrData = 'TiPari-${betId}-$betCode';
      
      await _betService.updateBet(betId, {
        'joinCode': betCode,
        'qrCodeData': qrData,
        'codeGeneratedAt': DateTime.now().toIso8601String(),
      });

      print('Code et QR enregistrés dans Firebase pour le pari: ${betId}');
    } catch (e) {
      print('Erreur lors de l\'enregistrement du code: $e');
      throw Exception('Impossible d\'enregistrer le code: $e');
    }
  }

  void _copyToClipboard() {
    Clipboard.setData(ClipboardData(text: betCode));
    setState(() {
      copied = true;
    });
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Code copié !'),
        duration: Duration(seconds: 2),
        backgroundColor: Color(0xFF10B981),
      ),
    );

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() {
          copied = false;
        });
      }
    });
  }

  void _onNextPressed() {
    Navigator.pushNamed(
      context, 
      '/pari_screen',
      arguments: {'betId': betId},
    );
  }

  Widget _buildLoadingState() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
            color: Color(0xFF10B981),
          ),
          SizedBox(height: 16),
          Text(
            'Génération du code...',
            style: TextStyle(
              color: Color(0xFFCBD5E1),
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.error_outline,
            color: Color(0xFFEF4444),
            size: 48,
          ),
          const SizedBox(height: 16),
          Text(
            'Erreur: $errorMessage',
            style: const TextStyle(
              color: Color(0xFFEF4444),
              fontSize: 16,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _initializeBetCode,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
            ),
            child: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF1E293B), // slate-800
              Color(0xFF0F172A), // slate-900
              Color(0xFF1E293B), // slate-800
            ],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(24.0),
                child: Container(
                  // Utilisation d'une hauteur minimale fixe au lieu de ConstrainedBox + IntrinsicHeight
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 48, // 48 = padding total
                  ),
                  child: isLoading
                      ? _buildLoadingState()
                      : errorMessage != null
                          ? _buildErrorState()
                          : Column(
                              // Suppression de mainAxisAlignment: MainAxisAlignment.center
                              children: [
                                // Espace pour centrer visuellement le contenu
                                SizedBox(height: constraints.maxHeight * 0.1),

                                // Header
                                RichText(
                                  text: const TextSpan(
                                    children: [
                                      TextSpan(
                                        text: 'Ti',
                                        style: TextStyle(
                                          fontSize: 28,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                      TextSpan(
                                        text: 'Pari',
                                        style: TextStyle(
                                          fontSize: 28,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF4ADE80), // green-400
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Ajout des participants',
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: Color(0xFFCBD5E1), // slate-300
                                  ),
                                ),
                                const SizedBox(height: 40),

                                // Container principal
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(24),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF374151).withOpacity(0.5), // slate-700/50
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: const Color(0xFF4B5563).withOpacity(0.3), // slate-600/30
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      // Section QR Code
                                      Container(
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                        child: QrImageView(
                                          data: 'TiPari-${betId}-$betCode',
                                          version: QrVersions.auto,
                                          size: 120,
                                          backgroundColor: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      const Text(
                                        'Scannez le QR code pour rejoindre le pari',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: Color(0xFFCBD5E1), // slate-300
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 24),

                                      // Section Code à 6 chiffres
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Code à 6 chiffres',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xFFCBD5E1), // slate-300
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Container(
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF4B5563).withOpacity(0.5), // slate-600/50
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(
                                                color: const Color(0xFF6B7280).withOpacity(0.5), // slate-500/50
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: TextField(
                                                    controller: TextEditingController(text: betCode),
                                                    readOnly: true,
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 18,
                                                      fontFamily: 'monospace',
                                                      letterSpacing: 4,
                                                    ),
                                                    decoration: const InputDecoration(
                                                      border: InputBorder.none,
                                                      contentPadding: EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                        vertical: 12,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                IconButton(
                                                  onPressed: _copyToClipboard,
                                                  icon: Icon(
                                                    copied ? Icons.check : Icons.copy,
                                                    color: copied 
                                                        ? const Color(0xFF4ADE80) // green-400
                                                        : const Color(0xFF9CA3AF), // slate-400
                                                    size: 20,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          const Text(
                                            'Partagez ce code avec vos amis',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF9CA3AF), // slate-400
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 24),

                                      // Bouton Suivant
                                      SizedBox(
                                        width: double.infinity,
                                        child: ElevatedButton(
                                          onPressed: _onNextPressed,
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(0xFF10B981), // green-500
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(vertical: 16),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            elevation: 2,
                                          ),
                                          child: const Text(
                                            'Suivant',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),

                                      // Message d'information
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF4B5563).withOpacity(0.3), // slate-600/30
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: const Color(0xFF6B7280).withOpacity(0.3), // slate-500/30
                                          ),
                                        ),
                                        child: const Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Icon(
                                              Icons.qr_code,
                                              color: Color(0xFF4ADE80), // green-400
                                              size: 16,
                                            ),
                                            SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Vos amis peuvent rejoindre le pari en scannant le QR code ou en saisissant le code à 6 chiffres dans l\'application.',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFFCBD5E1), // slate-300
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 24),

                                // Liste des participants avec StreamBuilder
                                StreamBuilder(
                                  stream: _betService.getBet(betId).asStream(),
                                  builder: (context, snapshot) {
                                    if (!snapshot.hasData) {
                                      return Container(
                                        width: double.infinity,
                                        height: 80,
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF374151).withOpacity(0.3),
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(
                                            color: const Color(0xFF4B5563).withOpacity(0.2),
                                          ),
                                        ),
                                        child: const Center(
                                          child: CircularProgressIndicator(
                                            color: Color(0xFF10B981),
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      );
                                    }

                                    final betData = snapshot.data!.data() as Map<String, dynamic>;
                                    final participants = List<String>.from(betData['participants'] ?? []);
                                    final totalParticipants = participants.length + 1; // +1 pour le créateur

                                    return Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF374151).withOpacity(0.3),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: const Color(0xFF4B5563).withOpacity(0.2),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Participants ($totalParticipants)',
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w500,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            children: [
                                              Container(
                                                width: 32,
                                                height: 32,
                                                decoration: const BoxDecoration(
                                                  color: Color(0xFF10B981), // green-500
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    (betData['creatorName'] ?? 'U')[0].toUpperCase(),
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Text(
                                                '${betData['creatorName'] ?? 'Vous'} (créateur)',
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  color: Color(0xFFCBD5E1), // slate-300
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (participants.isNotEmpty) ...[
                                            const SizedBox(height: 8),
                                            Text(
                                              '+ ${participants.length} autre${participants.length > 1 ? 's' : ''} participant${participants.length > 1 ? 's' : ''}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xFF9CA3AF), // slate-400
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  },
                                ),

                                // Espace final pour assurer l'accessibilité
                                const SizedBox(height: 24),
                              ],
                            ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}