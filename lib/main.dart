import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: Home()));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final tokenCtrl = TextEditingController();
  final searchCtrl = TextEditingController();
  List<dynamic> apps = [];
  List<dynamic> builds = [];
  bool cargando = false;
  bool mostrandoBusqueda = false;
  String mensaje = "Pegá tu token y tocá Cargar";
  int tab = 0; // 0=Applications, 1=Builds, 2=Teams

  List<dynamic> get appsFiltradas {
    if (searchCtrl.text.trim().isEmpty) return apps;
    final q = searchCtrl.text.toLowerCase();
    return apps.where((a) => (a["appName"] ?? "").toString().toLowerCase().contains(q)).toList();
  }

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

  // Devuelve [id, nombre] de los workflows, entienda Mapa o Lista
  List<Map<String, String>> workflowsDe(dynamic app) {
    final wfs = app["workflows"];
    if (wfs is Map) {
      return wfs.entries.map((e) {
        final v = e.value is Map ? e.value as Map : {};
        return {"id": e.key.toString(), "name": (v["name"] ?? e.key).toString()};
      }).toList();
    }
    if (wfs is List) {
      return wfs.map((w) => {"id": (w["_id"] ?? w["id"] ?? w["name"] ?? "").toString(), "name": (w["name"] ?? w["_id"] ?? "").toString()}).toList();
    }
    return [];
  }

  Future<void> cargar() async {
    final token = tokenCtrl.text.trim();
    if (token.isEmpty) { setState(() => mensaje = "Pegá el token primero"); return; }
    setState(() { cargando = true; mensaje = "Cargando..."; });
    try {
      final resApps = await http.get(Uri.parse("https://api.codemagic.io/apps"), headers: {"x-auth-token": token});
      if (resApps.statusCode != 200) { setState(() { mensaje = "Token inválido (${resApps.statusCode})"; cargando = false; }); return; }
      final listaApps = (jsonDecode(resApps.body)["applications"] as List? ?? []);
      List<dynamic> todos = [];
      for (var app in listaApps) {
        final appId = app["_id"].toString();
        final resB = await http.get(Uri.parse("https://api.codemagic.io/builds?appId=$appId"), headers: {"x-auth-token": token});
        if (resB.statusCode == 200) {
          for (var b in (jsonDecode(resB.body)["builds"] as List? ?? [])) {
            b["appName"] = app["appName"] ?? "App"; b["appIdReal"] = appId; todos.add(b);
          }
        }
      }
      todos.sort((a, b) => (b["createdAt"] ?? "").toString().compareTo((a["createdAt"] ?? "").toString()));
      for (var app in listaApps) {
        final mis = todos.where((b) => b["appIdReal"] == app["_id"].toString()).toList();
        app["ultimoBuild"] = mis.isNotEmpty ? mis[0] : null;
        app["ultimoEstado"] = mis.isNotEmpty ? mis[0]["status"] : "";
      }
      setState(() { apps = listaApps; builds = todos; mensaje = "${apps.length} apps • ${todos.length} builds"; });
    } catch (e) { setState(() => mensaje = "Error de conexión"); }
    setState(() => cargando = false);
  }

  // === COMO EN LA WEB: dialogo para elegir Workflow + Branch ===
  Future<void> mostrarDialogoStartBuild(dynamic app) async {
    final wfs = workflowsDe(app);
    if (wfs.isEmpty) { setState(() => mensaje = "Esta app no tiene workflow"); return; }
    String wfSeleccionado = wfs.first["id"]!;
    String branchCtrl = (app["ultimoBuild"]?["branch"] ?? "main").toString();
    final branchText = TextEditingController(text: branchCtrl);

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A2230),
        title: const Text("Start new build", style: TextStyle(color: Colors.white)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Align(alignment: Alignment.centerLeft, child: Text(app["appName"] ?? "", style: const TextStyle(color: Colors.white54))),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: wfSeleccionado,
            dropdownColor: const Color(0xFF1A2230),
            decoration: const InputDecoration(labelText: "Workflow", labelStyle: TextStyle(color: Colors.white54)),
            items: wfs.map((w) => DropdownMenuItem(value: w["id"], child: Text(w["name"]!, style: const TextStyle(color: Colors.white)))).toList(),
            onChanged: (v) => wfSeleccionado = v ?? wfSeleccionado,
          ),
          const SizedBox(height: 12),
          TextField(controller: branchText, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(labelText: "Branch", labelStyle: TextStyle(color: Colors.white54))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancelar")),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Start new build")),
        ],
      ),
    );
    if (confirmar != true) return;
    await iniciarBuildReal(app["_id"].toString(), wfSeleccionado, branchText.text.trim().isEmpty ? "main" : branchText.text.trim());
  }

  Future<void> iniciarBuildReal(String appId, String wfId, String branch) async {
    final token = tokenCtrl.text.trim();
    setState(() => mensaje = "Iniciando build en $branch...");
    try {
      final res = await http.post(Uri.parse("https://api.codemagic.io/builds"),
        headers: {"x-auth-token": token, "Content-Type": "application/json"},
        body: jsonEncode({"appId": appId, "workflowId": wfId, "branch": branch}));
      if (res.statusCode == 200 || res.statusCode == 201) {
        setState(() => mensaje = "Build iniciado ✅");
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Build iniciado ✅")));
        await cargar();
      } else {
        setState(() => mensaje = "No se pudo iniciar (${res.statusCode}): ${res.body}");
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error ${res.statusCode}: ${res.body}")));
      }
    } catch (_) { setState(() => mensaje = "Error al iniciar"); }
  }

  Future<void> cancelarBuild(dynamic b) async {
    final token = tokenCtrl.text.trim();
    final id = (b["_id"] ?? b["buildId"] ?? "").toString();
    final res = await http.post(Uri.parse("https://api.codemagic.io/builds/$id/cancel"), headers: {"x-auth-token": token});
    setState(() => mensaje = res.statusCode == 200 ? "Build cancelado" : "No se pudo cancelar (${res.statusCode})");
    await cargar();
  }

  // === PANTALLA DE SETTINGS COMO EN LA WEB (engranaje) ===
  void abrirSettings(dynamic app) {
    final wfs = workflowsDe(app);
    final appId = app["_id"].toString();
    Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(
      backgroundColor: const Color(0xFF0B0F16),
      appBar: AppBar(backgroundColor: const Color(0xFF0B0F16), title: Text(app["appName"] ?? "Settings"), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text("App Settings", style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text("ID: $appId", style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 16),
        ListTile(tileColor: const Color(0xFF1A2230), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), title: const Text("Copiar App ID", style: TextStyle(color: Colors.white)), trailing: const Icon(Icons.copy, color: Colors.white70),
          onTap: () { Clipboard.setData(ClipboardData(text: appId)); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("App ID copiado"))); }),
        const SizedBox(height: 12),
        ListTile(tileColor: const Color(0xFF1A2230), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), title: const Text("Abrir en codemagic.io", style: TextStyle(color: Colors.white)), subtitle: Text("codemagic.io/app/$appId/settings", style: const TextStyle(color: Colors.white54)), trailing: const Icon(Icons.open_in_new, color: Colors.white70),
          onTap: () { Clipboard.setData(ClipboardData(text: "https://codemagic.io/app/$appId/settings")); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Link copiado, pegalo en el navegador"))); }),
        const SizedBox(height: 20),
        const Text("Workflows", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (wfs.isEmpty) const Text("Sin workflows", style: TextStyle(color: Colors.white54)),
        ...wfs.map((w) => Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: const Color(0xFF1A2230), borderRadius: BorderRadius.circular(12)), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(w["name"]!, style: const TextStyle(color: Colors.white, fontSize: 16)), Text(w["id"]!, style: const TextStyle(color: Colors.white38, fontSize: 12))]))),
        const SizedBox(height: 20),
        const Text("Último build", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(app["ultimoBuild"] != null ? "${app["ultimoBuild"]["status"]} • ${timeAgo(app["ultimoBuild"]["createdAt"]?.toString())} • Branch: ${app["ultimoBuild"]["branch"]}" : "Sin builds todavía", style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 24),
        SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () { Navigator.pop(context); mostrarDialogoStartBuild(app); }, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B5CFF), padding: const EdgeInsets.symmetric(vertical: 16)), child: const Text("Start new build →", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)))),
      ]),
    )));
  }

  void abrirDetalleBuild(dynamic b) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1A2230),
      title: Text("${b["appName"]} - Build ${b["build"] ?? b["buildId"] ?? ""}", style: const TextStyle(color: Colors.white)),
      content: Text("Estado: ${b["status"]}\nWorkflow: ${b["workflow"] ?? b["workflowId"]}\nBranch: ${b["branch"]}\nCreado: ${timeAgo(b["createdAt"]?.toString())}\nID: ${b["_id"]}", style: const TextStyle(color: Colors.white70)),
      actions: [
        if (["building", "queued", "running", "waiting"].contains(b["status"].toString())) TextButton(onPressed: () { Navigator.pop(ctx); cancelarBuild(b); }, child: const Text("Cancelar build", style: TextStyle(color: Colors.red))),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cerrar")),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    const fondo = Color(0xFF0B0F16);
    const tarjeta = Color(0xFF1A2230);
    const azul = Color(0xFF0B5CFF);
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: fondo,
      // === MENÚ LATERAL REAL DE CODEMAGIC ===
      drawer: Drawer(
        backgroundColor: tarjeta,
        child: ListView(children: [
          const DrawerHeader(decoration: BoxDecoration(color: fondo), child: Text("codemagic", style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold))),
          ListTile(leading: const Icon(Icons.apps, color: Colors.white), title: const Text("Applications", style: TextStyle(color: Colors.white)), selected: tab == 0, onTap: () { Navigator.pop(context); setState(() => tab = 0); }),
          ListTile(leading: const Icon(Icons.build, color: Colors.white), title: const Text("Builds", style: TextStyle(color: Colors.white)), selected: tab == 1, onTap: () { Navigator.pop(context); setState(() => tab = 1); }),
          ListTile(leading: const Icon(Icons.group, color: Colors.white), title: const Text("Teams", style: TextStyle(color: Colors.white)), selected: tab == 2, onTap: () { Navigator.pop(context); setState(() => tab = 2); }),
          const Divider(color: Colors.white12),
          ListTile(leading: const Icon(Icons.refresh, color: Colors.white), title: const Text("Recargar", style: TextStyle(color: Colors.white)), onTap: () { Navigator.pop(context); cargar(); }),
          ListTile(leading: const Icon(Icons.key, color: Colors.white), title: const Text("Token API", style: TextStyle(color: Colors.white)), subtitle: const Text("Se guarda solo en esta sesión", style: TextStyle(color: Colors.white54)), onTap: () { Navigator.pop(context); setState(() => tab = 0); }),
        ]),
      ),
      body: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text("codemagic", style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
          GestureDetector(onTap: () => _scaffoldKey.currentState?.openDrawer(), child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.menu, color: Colors.white))),
        ]),
        const SizedBox(height: 28),
        Row(children: [
          GestureDetector(onTap: () => setState(() => tab = 0), child: Text("Applications", style: TextStyle(color: tab == 0 ? Colors.white : Colors.white38, fontSize: 30, fontWeight: FontWeight.bold))),
          const SizedBox(width: 16),
          GestureDetector(onTap: () => setState(() => tab = 1), child: Text("Builds", style: TextStyle(color: tab == 1 ? Colors.white : Colors.white38, fontSize: 30, fontWeight: FontWeight.bold))),
        ]),
        const SizedBox(height: 6),
        Text(tab == 0 ? "Overview of your apps" : tab == 1 ? mensaje : "Tus equipos en Codemagic", style: const TextStyle(color: Colors.white54, fontSize: 16)),
        const SizedBox(height: 16),
        TextField(controller: tokenCtrl, obscureText: true, style: const TextStyle(color: Colors.white), decoration: InputDecoration(labelText: "Token API Codemagic", labelStyle: const TextStyle(color: Colors.white54), filled: true, fillColor: tarjeta, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none))),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: ElevatedButton(onPressed: cargando ? null : cargar, style: ElevatedButton.styleFrom(backgroundColor: azul, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: Text(cargando ? "Cargando..." : "Cargar"))),
          const SizedBox(width: 10),
          // === LUPA: AHORA SÍ FILTRA ===
          GestureDetector(
            onTap: () => setState(() => mostrandoBusqueda = !mostrandoBusqueda),
            child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: mostrandoBusqueda ? azul : tarjeta, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.search, color: Colors.white)),
          ),
        ]),
        if (mostrandoBusqueda) ...[
          const SizedBox(height: 12),
          TextField(controller: searchCtrl, onChanged: (_) => setState(() {}), style: const TextStyle(color: Colors.white), decoration: InputDecoration(hintText: "Buscar app por nombre...", hintStyle: const TextStyle(color: Colors.white38), filled: true, fillColor: tarjeta, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none), suffixIcon: IconButton(icon: const Icon(Icons.clear, color: Colors.white54), onPressed: () => setState(() { searchCtrl.clear(); mostrandoBusqueda = false; })))),
        ],
        const SizedBox(height: 20),
        Text(mensaje, style: const TextStyle(color: Colors.white54, fontSize: 14)),
        const Divider(color: Colors.white12),
        const SizedBox(height: 20),
        if (tab == 0) ...[
          if (apps.isEmpty && !cargando) const Center(child: Padding(padding: EdgeInsets.all(20), child: Text("Pegá tu token y tocá Cargar", style: TextStyle(color: Colors.white54), textAlign: TextAlign.center))),
          if (cargando) const Center(child: CircularProgressIndicator(color: Colors.white)),
          ...appsFiltradas.map((app) {
            final ultimo = app["ultimoBuild"];
            final estado = (app["ultimoEstado"] ?? "").toString();
            final esVerde = estado == "finished";
            return Container(margin: const EdgeInsets.only(bottom: 16), decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(16), border: Border(left: BorderSide(color: esVerde ? Colors.green : Colors.white12, width: 5))), padding: const EdgeInsets.all(20), child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const SizedBox(width: 40),
                Container(padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: esVerde ? Colors.green.withOpacity(0.2) : Colors.white10, shape: BoxShape.circle), child: Container(width: 58, height: 58, decoration: const BoxDecoration(color: Color(0xFF1E90FF), shape: BoxShape.circle), child: const Icon(Icons.layers, color: Colors.white, size: 32))),
                // === ENGRANAJE: AHORA ABRE SETTINGS ===
                GestureDetector(onTap: () => abrirSettings(app), child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.settings, color: Colors.white70))),
              ]),
              const SizedBox(height: 16),
              Text("${app["appName"] ?? ""}", textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(ultimo != null ? "Last build: ${timeAgo(ultimo["createdAt"]?.toString())}" : "Last build: -", style: const TextStyle(color: Colors.white54, fontSize: 14)),
              const SizedBox(height: 18),
              // === START NEW BUILD: AHORA ABRE DIÁLOGO WORKFLOW + BRANCH ===
              ElevatedButton(onPressed: () => mostrarDialogoStartBuild(app), style: ElevatedButton.styleFrom(backgroundColor: azul, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: const Row(mainAxisSize: MainAxisSize.min, children: [Text("Start new build", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)), SizedBox(width: 8), Icon(Icons.arrow_forward, size: 20)])),
            ]));
          }),
        ],
        if (tab == 1) ...[
          if (builds.isEmpty && !cargando) const Text("Sin builds", style: TextStyle(color: Colors.white54)),
          ...builds.map((b) {
            final status = (b["status"] ?? "").toString();
            return GestureDetector(onTap: () => abrirDetalleBuild(b), child: Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(14)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("${b["appName
