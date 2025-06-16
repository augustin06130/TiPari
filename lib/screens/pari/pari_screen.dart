// import 'package:flutter/material.dart';
// import 'package:cloud_firestore/cloud_firestore.dart';
// import '../../services/bet_service.dart';

// class BetSubjectScreen extends StatefulWidget {
//   const BetSubjectScreen({Key? key}) : super(key: key);

//   @override
//   State<BetSubjectScreen> createState() => _BetSubjectScreenState();
// }

// class _BetSubjectScreenState extends State<BetSubjectScreen> {
//   final BetService _betService = BetService();
//   final TextEditingController _miseController = TextEditingController();
  
//   bool isLoading = false;
//   String? errorMessage;
//   DocumentSnapshot? betData;
//   List<String> selectedMises = [];

//   late String betId;
//   bool _betIdInitialized = false;

//   @override
//   void didChangeDependencies() {
//     super.didChangeDependencies();

//     if (!_betIdInitialized) {
//       final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;

//       if (args == null || args['betId'] == null) {
//         setState(() {
//           errorMessage = 'Aucun ID de pari fourni.';
//         });
//       } else {
//         betId = args['betId'];
//         _betIdInitialized = true;
//         _loadBetData();
//       }
//     }
//   }

//   Future<void> _loadBetData() async {
//     setState(() {
//       isLoading = true;
//       errorMessage = null;
//     });

//     try {
//       final bet = await _betService.getBetById(betId);
//       setState(() {
//         betData = bet;
//         final data = bet.data() as Map<String, dynamic>;
        
//         // Charger seulement les mises créées par l'utilisateur actuel
//         final currentUserId = _betService.currentUser?.uid ?? '';
//         selectedMises.clear();
        
//         if (data['mise'] != null) {
//           final allMises = List<Map<String, dynamic>>.from(data['mise']);
          
//           // Filtrer pour ne garder que les mises de l'utilisateur actuel
//           for (var mise in allMises) {
//             final createdBy = mise['createdBy']?.toString() ?? '';
//             if (createdBy == currentUserId) {
//               selectedMises.add(mise['text']?.toString() ?? '');
//             }
//           }
//         }
        
//         isLoading = false;
//       });
//     } catch (e) {
//       setState(() {
//         errorMessage = 'Erreur lors du chargement: $e';
//         isLoading = false;
//       });
//     }
//   }

//   Future<void> _addMise() async {
//     final miseText = _miseController.text.trim();
    
//     if (miseText.isEmpty) {
//       _showSnackBar('Veuillez saisir une mise', isError: true);
//       return;
//     }

//     if (selectedMises.contains(miseText)) {
//       _showSnackBar('Cette mise est déjà ajoutée', isError: true);
//       return;
//     }

//     setState(() {
//       isLoading = true;
//     });

//     try {
//       // Ajouter la mise via le service
//       await _betService.addMiseToBet(betId, miseText);
      
//       setState(() {
//         selectedMises.add(miseText);
//         _miseController.clear();
//       });
      
//       _showSnackBar('Mise ajoutée avec succès !');
//     } catch (e) {
//       _showSnackBar('Erreur lors de l\'ajout: $e', isError: true);
//     } finally {
//       setState(() {
//         isLoading = false;
//       });
//     }
//   }

//   Future<void> _removeMise(String mise) async {
//     setState(() {
//       isLoading = true;
//     });

//     try {
//       // Récupérer toutes les mises actuelles du pari
//       final betDoc = await _betService.getBetById(betId);
//       final data = betDoc.data() as Map<String, dynamic>;
      
//       if (data['mise'] != null) {
//         List<Map<String, dynamic>> allMises = List<Map<String, dynamic>>.from(data['mise']);
//         final currentUserId = _betService.currentUser?.uid ?? '';
        
//         // Supprimer seulement la mise spécifique de l'utilisateur actuel
//         allMises.removeWhere((m) => 
//           m['text']?.toString() == mise && 
//           m['createdBy']?.toString() == currentUserId
//         );
        
//         // Mettre à jour Firebase avec toutes les mises restantes
//         await _betService.updateBet(betId, {'mise': allMises});
//       }
      
//       setState(() {
//         selectedMises.remove(mise);
//       });
      
//       _showSnackBar('Mise supprimée avec succès !');
//     } catch (e) {
//       _showSnackBar('Erreur lors de la suppression: $e', isError: true);
//     } finally {
//       setState(() {
//         isLoading = false;
//       });
//     }
//   }

//   Future<void> _selectExistingMise(String mise) async {
//     if (selectedMises.contains(mise)) {
//       _showSnackBar('Cette mise est déjà sélectionnée', isError: true);
//       return;
//     }

//     setState(() {
//       isLoading = true;
//     });

//     try {
//       // Ajouter la mise via le service
//       await _betService.addMiseToBet(betId, mise);
      
//       setState(() {
//         selectedMises.add(mise);
//       });
      
//       _showSnackBar('Mise sélectionnée et ajoutée !');
//     } catch (e) {
//       // Si la mise existe déjà dans Firebase, l'ajouter simplement à la liste locale
//       if (e.toString().contains('Cette mise existe déjà')) {
//         setState(() {
//           selectedMises.add(mise);
//         });
//         _showSnackBar('Mise sélectionnée !');
//       } else {
//         _showSnackBar('Erreur lors de la sélection: $e', isError: true);
//       }
//     } finally {
//       setState(() {
//         isLoading = false;
//       });
//     }
//   }

//   Future<void> _saveMises() async {
//     if (selectedMises.isEmpty) {
//       _showSnackBar('Veuillez ajouter au moins une mise', isError: true);
//       return;
//     }

//     setState(() {
//       isLoading = true;
//     });

//     try {
//       // Vérification finale des mises dans Firebase
//       final betDoc = await _betService.getBetById(betId);
//       final data = betDoc.data() as Map<String, dynamic>;
//       final currentUserId = _betService.currentUser?.uid ?? '';
      
//       if (data['mise'] != null) {
//         final allMises = List<Map<String, dynamic>>.from(data['mise']);
//         final userMisesCount = allMises.where((m) => 
//           m['createdBy']?.toString() == currentUserId
//         ).length;
        
//         if (userMisesCount == 0) {
//           _showSnackBar('Aucune mise trouvée. Veuillez ajouter au moins une mise.', isError: true);
//           return;
//         }
//       }

//       _showSnackBar('Mises sauvegardées avec succès !');

//       // Navigation vers l'écran suivant
//       Navigator.pushNamed(
//         context,
//         '/home',
//         arguments: {'betId': betId},
//       );
//     } catch (e) {
//       _showSnackBar('Erreur lors de la sauvegarde: $e', isError: true);
//       print('Erreur complète: $e'); // Debug détaillé
//     } finally {
//       setState(() {
//         isLoading = false;
//       });
//     }
//   }

//   void _showSnackBar(String message, {bool isError = false}) {
//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(message),
//         backgroundColor: isError ? Colors.red : const Color(0xFF10B981),
//         duration: Duration(seconds: isError ? 4 : 2),
//       ),
//     );
//   }

//   Widget _buildExistingMisesSection() {
//     return StreamBuilder<DocumentSnapshot>(
//       // Écouter seulement le pari actuel pour voir les mises des autres participants
//       stream: FirebaseFirestore.instance.collection('bets').doc(betId).snapshots(),
//       builder: (context, snapshot) {
//         if (snapshot.connectionState == ConnectionState.waiting) {
//           return Container(
//             height: 200,
//             decoration: BoxDecoration(
//               color: const Color(0xFF374151), // gray-700
//               borderRadius: BorderRadius.circular(12),
//             ),
//             child: const Center(
//               child: CircularProgressIndicator(
//                 color: Color(0xFF10B981), // green-500
//               ),
//             ),
//           );
//         }

//         if (snapshot.hasError || !snapshot.hasData || !snapshot.data!.exists) {
//           return Container(
//             height: 200,
//             padding: const EdgeInsets.all(20),
//             decoration: BoxDecoration(
//               color: const Color(0xFF374151), // gray-700
//               borderRadius: BorderRadius.circular(12),
//             ),
//             child: const Center(
//               child: Text(
//                 'Aucune mise disponible',
//                 style: TextStyle(
//                   color: Color(0xFF9CA3AF), // gray-400
//                   fontSize: 14,
//                 ),
//                 textAlign: TextAlign.center,
//               ),
//             ),
//           );
//         }

//         final betDoc = snapshot.data!;
//         final data = betDoc.data() as Map<String, dynamic>;
        
//         // Récupérer toutes les mises du pari actuel
//         List<Map<String, dynamic>> allMises = [];
//         if (data['mise'] != null) {
//           allMises = List<Map<String, dynamic>>.from(data['mise']);
//         }

//         // Filtrer les mises créées par d'autres utilisateurs
//         final currentUserId = _betService.currentUser?.uid ?? '';
//         List<Map<String, dynamic>> otherUsersMises = allMises.where((mise) {
//           final createdBy = mise['createdBy']?.toString() ?? '';
//           return createdBy != currentUserId && createdBy.isNotEmpty;
//         }).toList();

//         if (otherUsersMises.isEmpty) {
//           return Container(
//             height: 200,
//             padding: const EdgeInsets.all(20),
//             decoration: BoxDecoration(
//               color: const Color(0xFF374151), // gray-700
//               borderRadius: BorderRadius.circular(12),
//             ),
//             child: const Center(
//               child: Text(
//                 'Aucune mise créée par d\'autres participants.\nSoyez le premier à créer une mise !',
//                 style: TextStyle(
//                   color: Color(0xFF9CA3AF), // gray-400
//                   fontSize: 14,
//                   fontStyle: FontStyle.italic,
//                 ),
//                 textAlign: TextAlign.center,
//               ),
//             ),
//           );
//         }

//         return Container(
//           height: 200,
//           padding: const EdgeInsets.all(12),
//           decoration: BoxDecoration(
//             color: const Color(0xFF374151), // gray-700
//             borderRadius: BorderRadius.circular(12),
//           ),
//           child: ListView.builder(
//             itemCount: otherUsersMises.length,
//             itemBuilder: (context, index) {
//               final miseData = otherUsersMises[index];
//               final miseText = miseData['text']?.toString() ?? '';
//               final createdByName = miseData['createdByName']?.toString() ?? 'Utilisateur';
//               final isSelected = selectedMises.contains(miseText);
              
//               return GestureDetector(
//                 onTap: isSelected ? null : () => _selectExistingMise(miseText),
//                 child: Container(
//                   margin: const EdgeInsets.only(bottom: 8),
//                   padding: const EdgeInsets.all(12),
//                   decoration: BoxDecoration(
//                     color: isSelected 
//                         ? const Color(0xFF6B7280) // gray-500 si sélectionné
//                         : const Color(0xFF4B5563), // gray-600
//                     borderRadius: BorderRadius.circular(8),
//                     border: isSelected 
//                         ? Border.all(color: const Color(0xFF10B981), width: 2) // green-500
//                         : null,
//                   ),
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Row(
//                         children: [
//                           Expanded(
//                             child: Text(
//                               miseText,
//                               style: TextStyle(
//                                 color: isSelected 
//                                     ? const Color(0xFF10B981) // green-500
//                                     : Colors.white,
//                                 fontSize: 14,
//                                 fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
//                               ),
//                             ),
//                           ),
//                           if (isSelected)
//                             const Icon(
//                               Icons.check_circle,
//                               color: Color(0xFF10B981), // green-500
//                               size: 20,
//                             ),
//                         ],
//                       ),
//                       const SizedBox(height: 4),
//                       Text(
//                         'Par: $createdByName',
//                         style: const TextStyle(
//                           color: Color(0xFF9CA3AF), // gray-400
//                           fontSize: 12,
//                           fontStyle: FontStyle.italic,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//               );
//             },
//           ),
//         );
//       },
//     );
//   }

//   @override
//   Widget build(BuildContext context) {
//     if (errorMessage != null && betData == null) {
//       return Scaffold(
//         backgroundColor: const Color(0xFF111827), // gray-900
//         body: SafeArea(
//           child: Center(
//             child: Column(
//               mainAxisAlignment: MainAxisAlignment.center,
//               children: [
//                 const Icon(
//                   Icons.error_outline,
//                   color: Colors.red,
//                   size: 64,
//                 ),
//                 const SizedBox(height: 16),
//                 Text(
//                   errorMessage!,
//                   style: const TextStyle(color: Colors.white, fontSize: 16),
//                   textAlign: TextAlign.center,
//                 ),
//                 const SizedBox(height: 24),
//                 ElevatedButton(
//                   onPressed: () => Navigator.pop(context),
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: const Color(0xFF10B981), // green-500
//                   ),
//                   child: const Text('Retour'),
//                 ),
//               ],
//             ),
//           ),
//         ),
//       );
//     }

//     return Scaffold(
//       backgroundColor: const Color(0xFF111827), // gray-900
//       body: SafeArea(
//         child: Column(
//           children: [
//             // Header avec flèche retour et titre
//             Padding(
//               padding: const EdgeInsets.all(16.0),
//               child: Row(
//                 children: [
//                   IconButton(
//                     icon: const Icon(Icons.arrow_back, color: Colors.white),
//                     onPressed: () => Navigator.pop(context),
//                   ),
//                   Expanded(
//                     child: Center(
//                       child: RichText(
//                         text: const TextSpan(
//                           children: [
//                             TextSpan(
//                               text: 'Ti',
//                               style: TextStyle(
//                                 fontSize: 24,
//                                 fontWeight: FontWeight.bold,
//                                 color: Colors.white,
//                               ),
//                             ),
//                             TextSpan(
//                               text: 'Pari',
//                               style: TextStyle(
//                                 fontSize: 24,
//                                 fontWeight: FontWeight.bold,
//                                 color: Color(0xFF10B981), // green-500
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//                     ),
//                   ),
//                   const SizedBox(width: 48), // Équilibrer avec l'icône
//                 ],
//               ),
//             ),

//             // Contenu principal
//             Expanded(
//               child: Container(
//                 margin: const EdgeInsets.all(16),
//                 padding: const EdgeInsets.all(20),
//                 decoration: BoxDecoration(
//                   color: const Color(0xFF1F2937), // gray-800
//                   borderRadius: BorderRadius.circular(16),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     // Titre "pari"
//                     const Text(
//                       'pari',
//                       style: TextStyle(
//                         fontSize: 18,
//                         fontWeight: FontWeight.w600,
//                         color: Colors.white,
//                       ),
//                     ),
//                     const SizedBox(height: 16),
                    
//                     // Champ de saisie "je mise sur..."
//                     Container(
//                       decoration: BoxDecoration(
//                         color: const Color(0xFF374151), // gray-700
//                         borderRadius: BorderRadius.circular(12),
//                       ),
//                       child: TextField(
//                         controller: _miseController,
//                         enabled: !isLoading,
//                         style: const TextStyle(
//                           color: Colors.white,
//                           fontSize: 16,
//                         ),
//                         decoration: const InputDecoration(
//                           hintText: 'je mise sur...',
//                           hintStyle: TextStyle(
//                             color: Color(0xFF9CA3AF), // gray-400
//                             fontSize: 16,
//                           ),
//                           border: InputBorder.none,
//                           contentPadding: EdgeInsets.all(16),
//                         ),
//                         onSubmitted: (_) => _addMise(),
//                       ),
//                     ),
                    
//                     // Liste des mises sélectionnées
//                     if (selectedMises.isNotEmpty) ...[
//                       const SizedBox(height: 16),
//                       Container(
//                         padding: const EdgeInsets.all(12),
//                         decoration: BoxDecoration(
//                           color: const Color(0xFF065F46), // green-800
//                           borderRadius: BorderRadius.circular(12),
//                         ),
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             const Text(
//                               'Mises sélectionnées:',
//                               style: TextStyle(
//                                 color: Color(0xFF10B981), // green-500
//                                 fontSize: 14,
//                                 fontWeight: FontWeight.w600,
//                               ),
//                             ),
//                             const SizedBox(height: 8),
//                             ...selectedMises.map((mise) => Container(
//                               margin: const EdgeInsets.only(bottom: 4),
//                               child: Row(
//                                 children: [
//                                   Expanded(
//                                     child: Text(
//                                       mise,
//                                       style: const TextStyle(
//                                         color: Colors.white,
//                                         fontSize: 14,
//                                       ),
//                                     ),
//                                   ),
//                                   IconButton(
//                                     onPressed: isLoading ? null : () => _removeMise(mise),
//                                     icon: const Icon(
//                                       Icons.close,
//                                       color: Colors.red,
//                                       size: 16,
//                                     ),
//                                   ),
//                                 ],
//                               ),
//                             )).toList(),
//                           ],
//                         ),
//                       ),
//                     ],
                    
//                     const SizedBox(height: 24),
                    
//                     // Section "liste des mises"
//                     const Text(
//                       'mises des autres participants',
//                       style: TextStyle(
//                         fontSize: 16,
//                         fontWeight: FontWeight.w600,
//                         color: Colors.white,
//                       ),
//                     ),
//                     const SizedBox(height: 8),
//                     const Text(
//                       '(vous pouvez sélectionner une mise créée par un autre participant)',
//                       style: TextStyle(
//                         fontSize: 12,
//                         color: Color(0xFF9CA3AF), // gray-400
//                         fontStyle: FontStyle.italic,
//                       ),
//                     ),
//                     const SizedBox(height: 12),
                    
//                     // Liste des mises existantes
//                     Expanded(
//                       child: _buildExistingMisesSection(),
//                     ),
                    
//                     const SizedBox(height: 20),
                    
//                     // Bouton suivant
//                     SizedBox(
//                       width: double.infinity,
//                       child: ElevatedButton(
//                         onPressed: isLoading ? null : _saveMises,
//                         style: ElevatedButton.styleFrom(
//                           backgroundColor: const Color(0xFF10B981), // green-500
//                           foregroundColor: Colors.white,
//                           padding: const EdgeInsets.symmetric(vertical: 16),
//                           shape: RoundedRectangleBorder(
//                             borderRadius: BorderRadius.circular(12),
//                           ),
//                           elevation: 0,
//                         ),
//                         child: isLoading
//                             ? const SizedBox(
//                                 height: 20,
//                                 width: 20,
//                                 child: CircularProgressIndicator(
//                                   strokeWidth: 2,
//                                   valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
//                                 ),
//                               )
//                             : Text(
//                                 selectedMises.isEmpty 
//                                     ? 'ajouter au moins une mise'
//                                     : 'suivant (${selectedMises.length} mise${selectedMises.length > 1 ? 's' : ''})',
//                                 style: const TextStyle(
//                                   fontSize: 16,
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//       // FloatingActionButton pour ajouter une mise
//       floatingActionButton: _miseController.text.trim().isNotEmpty && !isLoading
//           ? FloatingActionButton(
//               onPressed: _addMise,
//               backgroundColor: const Color(0xFF10B981), // green-500
//               child: const Icon(Icons.add, color: Colors.white),
//             )
//           : null,
//     );
//   }

//   @override
//   void dispose() {
//     _miseController.dispose();
//     super.dispose();
//   }
// }

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/bet_service.dart';

class BetSubjectScreen extends StatefulWidget {
  const BetSubjectScreen({Key? key}) : super(key: key);

  @override
  State<BetSubjectScreen> createState() => _BetSubjectScreenState();
}

class _BetSubjectScreenState extends State<BetSubjectScreen> {
  final BetService _betService = BetService();
  final TextEditingController _miseController = TextEditingController();
  
  bool isLoading = false;
  String? errorMessage;
  DocumentSnapshot? betData;
  List<String> selectedMises = []; // Mises que l'utilisateur a sélectionnées

  late String betId;
  bool _betIdInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_betIdInitialized) {
      final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;

      if (args == null || args['betId'] == null) {
        setState(() {
          errorMessage = 'Aucun ID de pari fourni.';
        });
      } else {
        betId = args['betId'];
        _betIdInitialized = true;
        _loadBetData();
      }
    }
  }

  Future<void> _loadBetData() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final bet = await _betService.getBetById(betId);
      setState(() {
        betData = bet;
        final data = bet.data() as Map<String, dynamic>;
        
        // Charger les mises que l'utilisateur actuel a choisies/créées
        final currentUserId = _betService.currentUser?.uid ?? '';
        selectedMises.clear();
        
        // Charger les choix de mises de l'utilisateur depuis Firebase
        if (data['userMiseChoices'] != null) {
          final userChoices = Map<String, dynamic>.from(data['userMiseChoices']);
          if (userChoices[currentUserId] != null) {
            selectedMises = List<String>.from(userChoices[currentUserId]);
          }
        }
        
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        errorMessage = 'Erreur lors du chargement: $e';
        isLoading = false;
      });
    }
  }

  Future<void> _addMise() async {
    final miseText = _miseController.text.trim();
    
    if (miseText.isEmpty) {
      _showSnackBar('Veuillez saisir une mise', isError: true);
      return;
    }

    if (selectedMises.contains(miseText)) {
      _showSnackBar('Cette mise est déjà sélectionnée', isError: true);
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      // 1. Ajouter la mise à la liste globale des mises du pari
      await _betService.addMiseToBet(betId, miseText);
      
      // 2. Ajouter la mise aux choix de l'utilisateur
      await _addMiseToUserChoices(miseText);
      
      setState(() {
        selectedMises.add(miseText);
        _miseController.clear();
      });
      
      _showSnackBar('Mise ajoutée avec succès !');
    } catch (e) {
      if (e.toString().contains('Cette mise existe déjà')) {
        // Si la mise existe déjà globalement, on l'ajoute juste aux choix de l'utilisateur
        await _addMiseToUserChoices(miseText);
        setState(() {
          selectedMises.add(miseText);
          _miseController.clear();
        });
        _showSnackBar('Mise sélectionnée avec succès !');
      } else {
        _showSnackBar('Erreur lors de l\'ajout: $e', isError: true);
      }
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _addMiseToUserChoices(String mise) async {
    try {
      // Utiliser la nouvelle méthode du service
      await _betService.addMiseToUserChoices(betId, mise);
    } catch (e) {
      print('Erreur lors de l\'ajout aux choix utilisateur: $e');
      throw Exception('Erreur lors de la sauvegarde des choix: $e');
    }
  }

  Future<void> _removeMiseFromUserChoices(String mise) async {
    try {
      // Utiliser la nouvelle méthode du service
      await _betService.removeMiseFromUserChoices(betId, mise);
    } catch (e) {
      print('Erreur lors de la suppression des choix utilisateur: $e');
      throw Exception('Erreur lors de la suppression: $e');
    }
  }

  Future<void> _removeMise(String mise) async {
    setState(() {
      isLoading = true;
    });

    try {
      // Supprimer la mise des choix de l'utilisateur
      await _removeMiseFromUserChoices(mise);
      
      setState(() {
        selectedMises.remove(mise);
      });
      
      _showSnackBar('Mise supprimée de vos choix !');
    } catch (e) {
      _showSnackBar('Erreur lors de la suppression: $e', isError: true);
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _selectExistingMise(String mise) async {
    if (selectedMises.contains(mise)) {
      _showSnackBar('Cette mise est déjà sélectionnée', isError: true);
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      // Ajouter la mise aux choix de l'utilisateur
      await _addMiseToUserChoices(mise);
      
      setState(() {
        selectedMises.add(mise);
      });
      
      _showSnackBar('Mise sélectionnée !');
    } catch (e) {
      _showSnackBar('Erreur lors de la sélection: $e', isError: true);
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _saveMises() async {
    if (selectedMises.isEmpty) {
      _showSnackBar('Veuillez sélectionner au moins une mise', isError: true);
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      // Les choix sont déjà sauvegardés dans Firebase à chaque ajout/suppression
      // On fait juste une vérification finale
      final hasChoices = await _betService.hasUserMadeChoices(betId);
      
      if (hasChoices && selectedMises.isNotEmpty) {
        _showSnackBar('Choix sauvegardés avec succès !');

        // Navigation vers l'écran suivant
        Navigator.pushNamed(
          context,
          '/home',
          arguments: {'betId': betId},
        );
        return;
      }
      
      _showSnackBar('Erreur: aucun choix trouvé. Veuillez réessayer.', isError: true);
    } catch (e) {
      _showSnackBar('Erreur lors de la sauvegarde: $e', isError: true);
      print('Erreur complète: $e'); // Debug détaillé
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

  Widget _buildExistingMisesSection() {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('bets').doc(betId).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            height: 200,
            decoration: BoxDecoration(
              color: const Color(0xFF374151), // gray-700
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF10B981), // green-500
              ),
            ),
          );
        }

        if (snapshot.hasError || !snapshot.hasData || !snapshot.data!.exists) {
          return Container(
            height: 200,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF374151), // gray-700
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: Text(
                'Aucune mise disponible',
                style: TextStyle(
                  color: Color(0xFF9CA3AF), // gray-400
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final betDoc = snapshot.data!;
        final data = betDoc.data() as Map<String, dynamic>;
        
        // Récupérer toutes les mises du pari
        List<Map<String, dynamic>> allMises = [];
        if (data['mise'] != null) {
          allMises = List<Map<String, dynamic>>.from(data['mise']);
        }

        if (allMises.isEmpty) {
          return Container(
            height: 200,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF374151), // gray-700
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: Text(
                'Aucune mise créée pour l\'instant.\nSoyez le premier à créer une mise !',
                style: TextStyle(
                  color: Color(0xFF9CA3AF), // gray-400
                  fontSize: 14,
                  fontStyle: FontStyle.italic,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        // Regrouper les mises par texte pour éviter les doublons visuels
        Map<String, Map<String, dynamic>> uniqueMises = {};
        for (var mise in allMises) {
          final miseText = mise['text']?.toString() ?? '';
          if (miseText.isNotEmpty && !uniqueMises.containsKey(miseText)) {
            uniqueMises[miseText] = mise;
          }
        }

        return Container(
          height: 200,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF374151), // gray-700
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListView.builder(
            itemCount: uniqueMises.length,
            itemBuilder: (context, index) {
              final miseText = uniqueMises.keys.elementAt(index);
              final miseData = uniqueMises[miseText]!;
              final createdByName = miseData['createdByName']?.toString() ?? 'Utilisateur';
              final isSelected = selectedMises.contains(miseText);
              
              return GestureDetector(
                onTap: isSelected ? null : () => _selectExistingMise(miseText),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected 
                        ? const Color(0xFF065F46) // green-800 si sélectionné
                        : const Color(0xFF4B5563), // gray-600
                    borderRadius: BorderRadius.circular(8),
                    border: isSelected 
                        ? Border.all(color: const Color(0xFF10B981), width: 2) // green-500
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              miseText,
                              style: TextStyle(
                                color: isSelected 
                                    ? const Color(0xFF10B981) // green-500
                                    : Colors.white,
                                fontSize: 14,
                                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                              ),
                            ),
                          ),
                          if (isSelected)
                            const Icon(
                              Icons.check_circle,
                              color: Color(0xFF10B981), // green-500
                              size: 20,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Créée par: $createdByName',
                        style: TextStyle(
                          color: isSelected 
                              ? const Color(0xFF34D399) // green-400
                              : const Color(0xFF9CA3AF), // gray-400
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (errorMessage != null && betData == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF111827), // gray-900
        body: SafeArea(
          child: Center(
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
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981), // green-500
                  ),
                  child: const Text('Retour'),
                ),
              ],
            ),
          ),
        ),
      );
    }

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

            // Contenu principal
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F2937), // gray-800
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Titre "pari"
                    const Text(
                      'vos choix de mises',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    
                    // Champ de saisie "je mise sur..."
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF374151), // gray-700
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: TextField(
                        controller: _miseController,
                        enabled: !isLoading,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'je mise sur...',
                          hintStyle: TextStyle(
                            color: Color(0xFF9CA3AF), // gray-400
                            fontSize: 16,
                          ),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.all(16),
                        ),
                        onSubmitted: (_) => _addMise(),
                      ),
                    ),
                    
                    // Liste des mises sélectionnées
                    if (selectedMises.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF065F46), // green-800
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Vos choix (${selectedMises.length}):',
                              style: const TextStyle(
                                color: Color(0xFF10B981), // green-500
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ...selectedMises.map((mise) => Container(
                              margin: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      mise,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: isLoading ? null : () => _removeMise(mise),
                                    icon: const Icon(
                                      Icons.close,
                                      color: Colors.red,
                                      size: 16,
                                    ),
                                  ),
                                ],
                              ),
                            )).toList(),
                          ],
                        ),
                      ),
                    ],
                    
                    const SizedBox(height: 24),
                    
                    // Section "liste des mises"
                    const Text(
                      'toutes les mises disponibles',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Tapez pour sélectionner une mise existante ou créez la vôtre',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF9CA3AF), // gray-400
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 12),
                    
                    // Liste des mises existantes
                    Expanded(
                      child: _buildExistingMisesSection(),
                    ),
                    
                    const SizedBox(height: 20),
                    
                    // Bouton suivant
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isLoading ? null : _saveMises,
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
                                selectedMises.isEmpty 
                                    ? 'sélectionner au moins une mise'
                                    : 'confirmer mes choix (${selectedMises.length} mise${selectedMises.length > 1 ? 's' : ''})',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      // FloatingActionButton pour ajouter une mise
      floatingActionButton: _miseController.text.trim().isNotEmpty && !isLoading
          ? FloatingActionButton(
              onPressed: _addMise,
              backgroundColor: const Color(0xFF10B981), // green-500
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
    );
  }

  @override
  void dispose() {
    _miseController.dispose();
    super.dispose();
  }
}