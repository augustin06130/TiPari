import 'package:flutter/material.dart';

class FriendDetailScreen extends StatelessWidget {
  final String friendId;
  final Map<String, dynamic> friendData;

  const FriendDetailScreen({Key? key, required this.friendId, required this.friendData}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final name = friendData['name'] ?? 'Ami';
    final email = friendData['email'] ?? '';
    final bio = friendData['bio'] ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        backgroundColor: const Color(0xFF1E2A3C),
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
        elevation: 0,
        centerTitle: true,
      ),
      backgroundColor: const Color(0xFF1E2A3C),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 40,
              backgroundColor: const Color(0xFF00FFAA),
              child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : 'A',
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.black),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              name,
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
            ),
            if (bio.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                bio,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
                textAlign: TextAlign.center,
              ),
            ],
            if (email.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.email, color: Colors.white54, size: 18),
                  const SizedBox(width: 8),
                  Text(email, style: const TextStyle(color: Colors.white54, fontSize: 16)),
                ],
              ),
            ],
            // Ajoutez ici d'autres infos ou actions (paris, stats, etc.)
          ],
        ),
      ),
    );
  }
} 