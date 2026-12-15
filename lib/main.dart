import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(title: 'Codemagic App', theme: ThemeData(primarySwatch: Colors.blue), home: const Home());
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final tokenCtrl = TextEditingController();
  String mensaje = 'Pegá tu Token y tocá Cargar Builds';
  List<dynamic> builds = [];
  bool cargando = false;

  Future<void> cargar() async {
    final token = tokenCtrl.text.trim();
    if (token.isEmpty) { setState(() => mensaje = 'Pegá el token primero'); return; }
    setState(() { cargando = true; mensaje = 'Cargando...'; builds = []; });
    try {
      final res = await http.get(Uri.parse('https://api.codemagic.io/apps'), headers: {'x-auth-token': token, 'Content-Type': 'application/json'});
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final apps = data['applications'] ?? [];
        if (apps.isEmpty) { setState(() => mensaje = 'Conectó bien, pero no encontró apps'); }
        else { setState(() => mensaje = 'Conectó bien. Tenés ${apps.length} apps'); }
        // Ahora traemos builds de la primera app
        if (apps.isNotEmpty) {
          final appId = apps[0]['_id'];
          final res2 = await http.get(Uri.parse('https://api.codemagic.io/apps/$appId/builds'), headers: {'x-auth-token': token});
          if (res2.statusCode == 200) {
            final d2 = jsonDecode(res2.body);
            setState(() => builds = d2['builds'] ?? []);
          }
        }
      } else {
        setState(() => mensaje = 'Error ${res.statusCode}: Token inválido o sin permiso. Generá uno nuevo.');
      }
    } catch (e) {
      setState(() => mensaje = 'Error de conexión: $e');
    }
    setState(() => cargando = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mis Builds')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          TextField(controller: tokenCtrl, decoration: const InputDecoration(labelText: 'Token API Codemagic', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: cargando ? null : cargar, child: const Text('Cargar Builds')),
          const SizedBox(height: 12),
          Text(mensaje, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (cargando) const CircularProgressIndicator(),
          Expanded(child: builds.isEmpty ? const Center(child: Text('Sin builds para mostrar')) : ListView.builder(itemCount: builds.length, itemBuilder: (c,i){
            final b = builds[i];
            return Card(child: ListTile(title: Text('Build ${b['build'] ?? ''}'), subtitle: Text('${b['status'] ?? ''} - ${b['workflow'] ?? ''}')));
          })),
        ]),
      ),
    );
  }
}
