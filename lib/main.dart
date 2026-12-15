import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: Home()));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final _scaffoldKey = GlobalKey<ScaffoldState>(); // <-- NUEVO: para abrir el menú
  final tokenCtrl = TextEditingController();
  List<dynamic> apps = [];
  List<dynamic> builds = [];
  bool cargando = false;
  String mensaje = "Pegá tu token y tocá Cargar";
  int tab = 0;

  String timeAgo(String? iso) {
    if (iso == null || iso.isEmpty) return "";
    try {
      final d = DateTime.parse(iso);
      final diff = DateTime.now().difference(d);
      if (diff.inMinutes < 60) return "${diff.inMinutes} minutes ago";
      if (diff.inHours < 24) return "${diff.inHours} hours ago";
      return "${diff.inDays} days ago";
    } catch (_) { return iso; }
  }

  Future<void> cargar() async {
    final token = tokenCtrl.text.trim();
    if (token.isEmpty) { setState(() => mensaje = "Pegá el token primero"); return; }
    setState(() { cargando = true; mensaje = "Cargando..."; });
    try {
      final resApps = await http.get(Uri.parse("https://api.codemagic.io/apps"), headers: {"x-auth-token": token});
      if (resApps.statusCode != 200) { setState(() { mensaje = "Token inválido"; cargando = false; }); return; }
      final dataApps = jsonDecode(resApps.body);
      final listaApps = dataApps["applications"] as List? ?? [];
      List<dynamic> todos = [];
      for (var app in listaApps) {
        final String appId = app["_id"].toString();
        final resB = await http.get(Uri.parse("https://api.codemagic.io/builds?appId=$appId"), headers: {"x-auth-token": token});
        if (resB.statusCode == 200) {
          final d2 = jsonDecode(resB.body);
          final lista = d2["builds"] as List? ?? [];
          for (var b in lista) {
            b["appName"] = app["appName"] ?? "App";
            b["appIdReal"] = appId;
            todos.add(b);
          }
        }
      }
      todos.sort((a, b) => (b["createdAt"] ?? "").toString().compareTo((a["createdAt"] ?? "").toString()));
      for (var app in listaApps) {
        final misBuilds = todos.where((b) => b["appIdReal"] == app["_id"].toString()).toList();
        app["ultimoBuild"] = misBuilds.isNotEmpty ? misBuilds[0] : null;
        app["ultimoEstado"] = misBuilds.isNotEmpty ? misBuilds[0]["status"] : "";
      }
      setState(() { apps = listaApps; builds = todos; mensaje = "${apps.length} apps • ${todos.length} builds"; });
    } catch (e) {
      setState(() => mensaje = "Error de conexión");
    }
    setState(() => cargando = false);
  }

  // --- CORREGIDO: ahora entiende workflows como Mapa o Lista ---
  Future<void> iniciarBuild(String appId) async {
    final token = tokenCtrl.text.trim();
    if (token.isEmpty) { setState(() => mensaje = "Pegá el token primero"); return; }

    final app = apps.firstWhere((a) => a["_id"].toString() == appId, orElse: () => null);
    if (app == null) return;

    String? wfId;
    final dynamic wfs = app["workflows"];
    if (wfs is Map && wfs.isNotEmpty) {
      wfId = wfs.keys.first.toString(); // <-- En Codemagic la KEY es el workflowId
    } else if (wfs is List && wfs.isNotEmpty) {
      wfId = wfs[0]["_id"]?.toString() ?? wfs[0]["id"]?.toString() ?? wfs[0]["name"]?.toString();
    }

    if (wfId == null || wfId.isEmpty) { setState(() => mensaje = "Esta app no tiene workflow"); return; }

    // Usa la rama del último build, si no, usa "main"
    String branch = "main";
    final ultimo = app["ultimoBuild"];
    if (ultimo != null && (ultimo["branch"]?.toString().isNotEmpty ?? false)) {
      branch = ultimo["branch"].toString();
    }

    setState(() => mensaje = "Iniciando build en $branch...");
    try {
      final res = await http.post(
        Uri.parse("https://api.codemagic.io/builds"),
        headers: {"x-auth-token": token, "Content-Type": "application/json"},
        body: jsonEncode({"appId": appId, "workflowId": wfId, "branch": branch}),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        setState(() => mensaje = "Build iniciado ✅");
        await cargar();
      } else {
        setState(() => mensaje = "No se pudo iniciar. Código: ${res.statusCode} - ${res.body}");
      }
    } catch (_) { setState(() => mensaje = "Error al iniciar"); }
  }

  @override
  Widget build(BuildContext context) {
    const fondo = Color(0xFF0B0F16);
    const tarjeta = Color(0xFF1A2230);
    const azul = Color(0xFF0B5CFF);

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: fondo,
      // --- NUEVO: EL MENÚ LATERAL ---
      drawer: Drawer(
        backgroundColor: tarjeta,
        child: ListView(
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: Color(0xFF0B0F16)),
              child: Text("codemagic", style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.apps, color: Colors.white),
              title: const Text("Applications", style: TextStyle(color: Colors.white)),
              onTap: () { Navigator.pop(context); setState(() => tab = 0); },
            ),
            ListTile(
              leading: const Icon(Icons.build, color: Colors.white),
              title: const Text("Builds", style: TextStyle(color: Colors.white)),
              onTap: () { Navigator.pop(context); setState(() => tab = 1); },
            ),
            ListTile(
              leading: const Icon(Icons.refresh, color: Colors.white),
              title: const Text("Recargar", style: TextStyle(color: Colors.white)),
              onTap: () { Navigator.pop(context); cargar(); },
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text("codemagic", style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold, letterSpacing: -0.5)),
              // --- CORREGIDO: ahora sí es botón y abre el Drawer ---
              GestureDetector(
                onTap: () => _scaffoldKey.currentState?.openDrawer(),
                child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.menu, color: Colors.white)),
              ),
            ]),
            const SizedBox(height: 28),
            Row(children: [
              GestureDetector(onTap: () => setState(() => tab = 0), child: Text("Applications", style: TextStyle(color: tab == 0 ? Colors.white : Colors.white38, fontSize: 30, fontWeight: FontWeight.bold))),
              const SizedBox(width: 16),
              GestureDetector(onTap: () => setState(() => tab = 1), child: Text("Builds", style: TextStyle(color: tab == 1 ? Colors.white : Colors.white38, fontSize: 30, fontWeight: FontWeight.bold))),
            ]),
            const SizedBox(height: 6),
            Text(tab == 0 ? "Overview of your apps" : mensaje, style: const TextStyle(color: Colors.white54, fontSize: 16)),
            const SizedBox(height: 16),
            TextField(controller: tokenCtrl, obscureText: true, style: const TextStyle(color: Colors.white), decoration: InputDecoration(labelText: "Token API Codemagic", labelStyle: const TextStyle(color: Colors.white54), filled: true, fillColor: tarjeta, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none))),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: ElevatedButton(onPressed: cargando ? null : cargar, style: ElevatedButton.styleFrom(backgroundColor: azul, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: Text(cargando ? "Cargando..." : "Cargar"))),
              const SizedBox(width: 10),
              Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.search, color: Colors.white)),
            ]),
            const SizedBox(height: 20),
            Text(mensaje, style: const TextStyle(color: Colors.white54, fontSize: 14)),
            const Divider(color: Colors.white12),
            const SizedBox(height: 20),
            if (tab == 0) ...[
              if (apps.isEmpty && !cargando) const Center(child: Padding(padding: EdgeInsets.all(20), child: Text("Pegá tu token y tocá Cargar para ver tus apps", style: TextStyle(color: Colors.white54), textAlign: TextAlign.center))),
              if (cargando) const Center(child: CircularProgressIndicator(color: Colors.white)),
              ...apps.map((app) {
                final ultimo = app["ultimoBuild"];
                final estado = (app["ultimoEstado"] ?? "").toString();
                final esVerde = estado == "finished";
                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(16), border: Border(left: BorderSide(color: esVerde ? Colors.green : Colors.white12, width: 5))),
                  padding: const EdgeInsets.all(20),
                  child: Column(children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const SizedBox(width: 40),
                      Container(padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: esVerde ? Colors.green.withOpacity(0.2) : Colors.white10, shape: BoxShape.circle), child: Container(width: 58, height: 58, decoration: const BoxDecoration(color: Color(0xFF1E90FF), shape: BoxShape.circle), child: const Icon(Icons.layers, color: Colors.white, size: 32))),
                      Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.settings, color: Colors.white70)),
                    ]),
                    const SizedBox(height: 16),
                    Text("${app["appName"] ?? ""}", textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(ultimo != null ? "Last build: ${timeAgo(ultimo["createdAt"]?.toString())}" : "Last build: -", style: const TextStyle(color: Colors.white54, fontSize: 14)),
                    const SizedBox(height: 18),
                    ElevatedButton(onPressed: () => iniciarBuild(app["_id"].toString()), style: ElevatedButton.styleFrom(backgroundColor: azul, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: const Row(mainAxisSize: MainAxisSize.min, children: [Text("Start new build", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)), SizedBox(width: 8), Icon(Icons.arrow_forward, size: 20)])),
                  ]),
                );
              }).toList(),
            ],
            if (tab == 1) ...[
              if (builds.isEmpty && !cargando) const Text("Sin builds", style: TextStyle(color: Colors.white54)),
              ...builds.map((b) {
                final status = (b["status"] ?? "").toString();
                final num = b["build"] ?? b["buildId"] ?? b["number"] ?? "";
                final wf = b["workflow"] ?? b["workflowId"] ?? b["workflowName"] ?? "";
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text("${b["appName"]} - Build $num", style: const TextStyle(color: Colors.white, fontSize: 18)),
                    const SizedBox(height: 4),
                    Text("$status - $wf • ${b["branch"] ?? ""}", style: TextStyle(color: status == "finished" ? Colors.green : status == "failed" ? Colors.red : Colors.orange, fontSize: 15)),
                    Text(timeAgo(b["createdAt"]?.toString()), style: const TextStyle(color: Colors.white38, fontSize: 13)),
                  ]),
                );
              }).toList(),
            ],
          ]),
        ),
      ),
    );
  }
}
