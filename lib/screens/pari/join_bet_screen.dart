import 'package:flutter/material.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/bet_service.dart';
import '../../services/auth_service.dart';

class JoinBetScreen extends StatefulWidget {
  const JoinBetScreen({Key? key}) : super(key: key);

  @override
  State<JoinBetScreen> createState() => _JoinBetScreenState();
}

class _JoinBetScreenState extends State<JoinBetScreen> {
  final BetService _betService = BetService();
  final AuthService _authService = AuthService();
  final TextEditingController _codeController = TextEditingController();
  
  bool isLoading = false;
  bool isScanning = false;
  QRViewController? qrController;
  final GlobalKey qrKey = GlobalKey(debugLabel: 'QR');

  @override
  void dispose() {
    qrController?.dispose();
    _codeController.dispose();
    super.dispose();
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
      // if (qrData.startsWith('TiPari-')) {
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

  Future<void> _joinBetWithCode(String input) async {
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

      print('BetId trouvé: $betId'); // Debug

      // Vérifier que le pari existe
      final bet = await _betService.getBetById(betId);
      final data = bet.data() as Map<String, dynamic>;
      
      print('Données du pari: ${data['nom']}'); // Debug
      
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

      // Rejoindre le pari
      await _betService.joinBet(betId);

      _showSnackBar('Pari rejoint avec succès !');

      // Navigation vers l'écran de résumé du pari
      if (mounted) {
        Navigator.pushReplacementNamed(
          context,
          '/bet_summary',
          arguments: {'betId': betId},
        );
      }

    } catch (e) {
      print('Erreur complète: $e'); // Debug
      String errorMessage = 'Erreur lors de la participation au pari';
      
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
          _joinBetWithCode(betId);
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
      backgroundColor: const Color(0xFF111827), // gray-900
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
            ),

            // Contenu principal avec SingleChildScrollView pour éviter l'overflow
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F2937), // gray-800
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: isScanning ? _buildScannerView() : _buildMainContent(),
                ),
              ),
            ),
          ],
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
            color: const Color(0xFF374151), // gray-700
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF10B981), // green-500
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
            color: const Color(0xFF374151), // gray-700
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'OU',
            style: const TextStyle(
              color: Color(0xFF9CA3AF), // gray-400
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 1,
            color: const Color(0xFF374151), // gray-700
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
            color: const Color(0xFF374151), // gray-700
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF4B5563), // gray-600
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
                color: Color(0xFF9CA3AF), // gray-400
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
            : () => _joinBetWithCode(_codeController.text),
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
            : const Text(
                'suivant',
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
              color: const Color(0xFF065F46), // green-800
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
                Expanded(
                  child: Text(
                    'Positionnez le QR code dans le cadre pour le scanner automatiquement',
                    style: const TextStyle(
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