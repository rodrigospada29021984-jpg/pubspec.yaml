import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Codemagic App",
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
        appBarTheme: const AppBarTheme(backgroundColor: Colors.black, foregroundColor: Colors.white),
        cardColor: const Color(0xFF111111),
      ),
      home: const Home(),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final tokenCtrl = TextEditingController();
  String mensaje = "Pega tu Token nuevo y toca Cargar";
  List<dynamic> builds = [];
  bool cargando = false;

  Future<void> cargar() async {
    final token = tokenCtrl.text.trim();
    if (token.isEmpty) {
      setState(() => mensaje = "Pega el token primero");
      return;
    }
    setState(() {
      cargando = true;
      mensaje = "Cargando...";
      builds = [];
    });
    try {
      final res = await http.get(
      Uri.parse("https://api.codemagic.io/builds?appId=$appId"),
        headers: {"x-auth-token": token},
      );
      if (res.statusCode != 200) {
        setState(() => mensaje = "Error de Token. Usa el nuevo.");
        setState(() => cargando = false);
        return;
      }
      final data = jsonDecode(res.body);
      final apps = data["applications"] as List? ?? [];
      if (apps.isEmpty) {
        setState(() => mensaje = "Conecto bien, pero no encontro apps");
        setState(() => cargando = false);
        return;
      }
      List<dynamic> todos = [];
      for (var app in apps) {
        final String appId = app["_id"].toString();
        final String appName = (app["appName"] ?? "App").toString();
        final res2 = await http.get(
          Uri.parse("https://api.codemagic.io/apps/$appId/builds"),
          headers: {"x-auth-token": token},
        );
        if (res2.statusCode == 200) {
          final d2 = jsonDecode(res2.body);
          final lista = d2["builds"] as List? ?? [];
          for (var b in lista) {
            b["appName"] = appName;
            todos.add(b);
          }
        }
      }
      todos.sort((a, b) => (b["createdAt"] ?? "").toString().compareTo((a["createdAt"] ?? "").toString()));
      setState(() {
        builds = todos;
        mensaje = "Conecto bien. Tenes ${apps.length} apps y ${todos.length} builds";
      });
    } catch (e) {
      setState(() => mensaje = "Error de conexion");
    }
    setState(() => cargando = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text("Mis Builds"), backgroundColor: Colors.black),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: tokenCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: "Token API Codemagic"),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: cargando ? null : cargar,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                child: const Text("Cargar Builds"),
              ),
            ),
            const SizedBox(height: 12),
            Text(mensaje, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (cargando) const CircularProgressIndicator(color: Colors.white),
            Expanded(
              child: builds.isEmpty && !cargando
                  ? const Center(child: Text("Sin builds para mostrar", style: TextStyle(color: Colors.white54)))
                  : ListView.builder(
                      itemCount: builds.length,
                      itemBuilder: (c, i) {
                        final b = builds[i];
                        final status = (b["status"] ?? "").toString();
                        Color color = Colors.white;
                        if (status == "finished") color = Colors.green;
                        if (status == "failed") color = Colors.red;
                        if (status == "building" || status == "waiting") color = Colors.orange;
                        return Card(
                          color: const Color(0xFF111111),
                          child: ListTile(
                            title: Text("${b["appName"] ?? ""} - Build ${b["build"] ?? ""}", style: const TextStyle(color: Colors.white)),
                            subtitle: Text("$status - ${b["workflow"] ?? ""}", style: TextStyle(color: color)),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
