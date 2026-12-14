import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const CodemagicApp());

class CodemagicApp extends StatelessWidget {
  const CodemagicApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Codemagic App',
      theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple)),
      home: const HomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? token;
  List builds = [];
  bool loading = false;
  final tokenController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadToken();
  }

  Future<void> _loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => token = prefs.getString('cm_token'));
    if (token != null) _loadBuilds();
  }

  Future<void> _saveToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cm_token', tokenController.text.trim());
    setState(() => token = tokenController.text.trim());
    _loadBuilds();
  }

  Future<void> _loadBuilds() async {
    if (token == null) return;
    setState(() => loading = true);
    try {
      final res = await http.get(
        Uri.parse('https://api.codemagic.io/builds?limit=20'),
        headers: {'Authorization': token!},
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        setState(() => builds = data['builds'] ?? []);
      }
    } catch (e) {}
    setState(() => loading = false);
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cm_token');
    setState(() { token = null; builds = []; });
  }

  @override
  Widget build(BuildContext context) {
    if (token == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Codemagic App')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.rocket_launch, size: 80, color: Colors.deepPurple),
              const SizedBox(height: 20),
              const Text('Pegá tu API Token', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              const Text('Queda guardado solo en tu celu. Nunca sale de acá.', textAlign: TextAlign.center),
              const SizedBox(height: 20),
              TextField(controller: tokenController, decoration: const InputDecoration(labelText: 'API Token', border: OutlineInputBorder())),
              const SizedBox(height: 20),
              ElevatedButton(onPressed: _saveToken, child: const Text('Entrar')),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis Builds'),
        actions: [
          IconButton(onPressed: _loadBuilds, icon: const Icon(Icons.refresh)),
          IconButton(onPressed: _logout, icon: const Icon(Icons.logout)),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : builds.isEmpty
              ? const Center(child: Text('No hay builds todavía'))
              : ListView.builder(
                  itemCount: builds.length,
                  itemBuilder: (context, i) {
                    final b = builds[i];
                    final appName = b['appName'] ?? 'App';
                    final status = b['status'] ?? '';
                    Color c = Colors.grey;
                    if (status == 'finished') c = Colors.green;
                    if (status == 'failed') c = Colors.red;
                    if (status == 'building') c = Colors.orange;
                    return Card(
                      margin: const EdgeInsets.all(10),
                      child: ListTile(
                        leading: CircleAvatar(backgroundColor: c, child: const Icon(Icons.build, color: Colors.white)),
                        title: Text(appName),
                        subtitle: Text('Estado: $status\nBranch: ${b['branch'] ?? ''}'),
                      ),
                    );
                  },
                ),
    );
  }
}
