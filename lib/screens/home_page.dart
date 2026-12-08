import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api_config.dart';
import 'chat_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<String?> _profile = _requestProfile();
  String? _savedName;
  bool _saving = false;

  Future<String?> _requestProfile({String? displayName}) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) throw StateError('Session manquante');

    final uri = Uri.parse('$apiUrl/api/me');
    final headers = {'Authorization': 'Bearer ${session.accessToken}'};
    final request = displayName == null
        ? http.get(uri, headers: headers)
        : http.put(
            uri,
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'display_name': displayName}),
          );
    final response = await request.timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw StateError('Profil indisponible');
    }
    final profile = jsonDecode(utf8.decode(response.bodyBytes));
    return profile['display_name'] as String?;
  }

  Future<void> _editProfile(String currentName) async {
    final formKey = GlobalKey<FormState>();
    var editedName = currentName;
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modifier le profil'),
        content: Form(
          key: formKey,
          child: TextFormField(
            initialValue: currentName,
            autofocus: true,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Nom affiché'),
            onChanged: (value) => editedName = value.trim(),
            validator: (value) {
              final length = value?.trim().runes.length ?? 0;
              return length < 1 || length > 60
                  ? 'Saisissez entre 1 et 60 caractères.'
                  : null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, editedName.trim());
              }
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (!mounted || name == null || _saving) return;

    setState(() => _saving = true);
    try {
      final savedName = await _requestProfile(displayName: name);
      if (!mounted) return;
      setState(() {
        _savedName = savedName;
        _profile = Future.value(savedName);
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profil enregistré.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enregistrement impossible. Réessayez.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _logout(BuildContext context) async {
    try {
      await Supabase.instance.client.auth.signOut();
      // AuthGate revient à LoginPage, sans navigation manuelle.
    } on AuthException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Déconnexion impossible : ${e.message}')),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Erreur réseau pendant la déconnexion.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final metadata = user?.userMetadata;
    final displayName = (metadata?['display_name'] ?? metadata?['full_name'])
        ?.toString();
    final fallbackName = displayName != null && displayName.trim().isNotEmpty
        ? displayName
        : 'Smart_App User';
    final name = _savedName ?? fallbackName;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart_App — Supabase'),
        centerTitle: true,
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(color: Colors.teal),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const CircleAvatar(
                    radius: 36,
                    backgroundColor: Colors.white,
                    foregroundImage: AssetImage(
                      'assets/images/logo rofil.webp',
                    ),
                  ),
                  const SizedBox(height: 10),
                  FutureBuilder<String?>(
                    future: _profile,
                    builder: (context, snapshot) => Text(
                      snapshot.data ?? name,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    user?.email ?? 'Email indisponible',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.home),
              title: const Text('Accueil'),
              onTap: () => Navigator.pop(context),
            ),
            ListTile(
              leading: const Icon(Icons.chat),
              title: const Text('EMSI Chatbot'),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ChatPage()),
                );
              },
            ),
            FutureBuilder<String?>(
              future: _profile,
              builder: (context, snapshot) => ListTile(
                leading: const Icon(Icons.manage_accounts_outlined),
                title: Text(_saving ? 'Enregistrement…' : 'Modifier le profil'),
                onTap: _saving
                    ? null
                    : () {
                        Navigator.pop(context);
                        _editProfile(snapshot.data ?? name);
                      },
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Déconnexion'),
              onTap: () {
                Navigator.pop(context);
                _logout(context);
              },
            ),
          ],
        ),
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.verified_user, color: Colors.teal, size: 60),
            const SizedBox(height: 12),
            FutureBuilder<String?>(
              future: _profile,
              builder: (context, snapshot) => Column(
                children: [
                  Text(
                    'Bienvenue, ${snapshot.data ?? name} !',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22),
                  ),
                  const SizedBox(height: 6),
                  if (snapshot.connectionState != ConnectionState.done)
                    const Text('Chargement du profil…')
                  else if (snapshot.hasError)
                    TextButton(
                      onPressed: () =>
                          setState(() => _profile = _requestProfile()),
                      child: const Text('Profil indisponible. Réessayer'),
                    )
                  else
                    const Text('Session vérifiée par le serveur'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
