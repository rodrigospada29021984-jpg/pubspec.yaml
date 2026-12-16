import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Home(),
    ),
  );
}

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
  String mensaje = 'Pega tu token y toca Cargar';
  int tab = 0;

  List<dynamic> get appsFiltradas {
    String q = searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) {
      return apps;
    }
    return apps.where((a) {
      String nombre = (a['appName'] ?? '').toString().toLowerCase();
      return nombre.contains(q);
    }).toList();
  }

  String timeAgo(String? iso) {
    if (iso == null || iso.isEmpty) {
      return '';
    }
    try {
      DateTime d = DateTime.parse(iso);
      Duration diff = DateTime.now().difference(d);
      if (diff.inMinutes < 60) {
        return '${diff.inMinutes} minutes ago';
      }
      if (diff.inHours < 24) {
        return '${diff.inHours} hours ago';
      }
      return '${diff.inDays} days ago';
    } catch (_) {
      return iso;
    }
  }

  List<Map<String, String>> workflowsDe(dynamic app) {
    dynamic wfs = app['workflows'];
    List<Map<String, String>> lista = [];
    if (wfs is Map) {
      wfs.forEach((key, value) {
        String nombre = key.toString();
        if (value is Map && value['name'] != null) {
          nombre = value['name'].toString();
        }
        lista.add({'id': key.toString(), 'name': nombre});
      });
      return lista;
    }
    if (wfs is List) {
      for (var w in wfs) {
        String id = '';
        String nombre = '';
        if (w['_id'] != null) {
          id = w['_id'].toString();
        } else if (w['id'] != null) {
          id = w['id'].toString();
        } else if (w['name'] != null) {
          id = w['name'].toString();
        }
        if (w['name'] != null) {
          nombre = w['name'].toString();
        } else {
          nombre = id;
        }
        lista.add({'id': id, 'name': nombre});
      }
      return lista;
    }
    return lista;
  }

  Future<void> cargar() async {
    String token = tokenCtrl.text.trim();
    if (token.isEmpty) {
      setState(() {
        mensaje = 'Pega el token primero';
      });
      return;
    }
    setState(() {
      cargando = true;
      mensaje = 'Cargando...';
    });
    try {
      final resApps = await http.get(
        Uri.parse('https://api.codemagic.io/apps'),
        headers: {'x-auth-token': token},
      );
      if (resApps.statusCode != 200) {
        setState(() {
          mensaje = 'Token invalido';
          cargando = false;
        });
        return;
      }
      Map<String, dynamic> dataApps = jsonDecode(resApps.body);
      List<dynamic> listaApps = [];
      if (dataApps['applications'] is List) {
        listaApps = dataApps['applications'];
      }
      List<dynamic> todos = [];
      for (var app in listaApps) {
        String appId = app['_id'].toString();
        final resB = await http.get(
          Uri.parse('https://api.codemagic.io/builds?appId=' + appId),
          headers: {'x-auth-token': token},
        );
        if (resB.statusCode == 200) {
          Map<String, dynamic> d2 = jsonDecode(resB.body);
          List<dynamic> lista = [];
          if (d2['builds'] is List) {
            lista = d2['builds'];
          }
          for (var b in lista) {
            b['appName'] = app['appName'] ?? 'App';
            b['appIdReal'] = appId;
            todos.add(b);
          }
        }
      }
      todos.sort((a, b) {
        String fechaA = (a['createdAt'] ?? '').toString();
        String fechaB = (b['createdAt'] ?? '').toString();
        return fechaB.compareTo(fechaA);
      });
      for (var app in listaApps) {
        String idApp = app['_id'].toString();
        List<dynamic> mis = todos.where((b) => b['appIdReal'].toString() == idApp).toList();
        if (mis.isNotEmpty) {
          app['ultimoBuild'] = mis[0];
          app['ultimoEstado'] = mis[0]['status'] ?? '';
        } else {
          app['ultimoBuild'] = null;
          app['ultimoEstado'] = '';
        }
      }
      setState(() {
        apps = listaApps;
        builds = todos;
        mensaje = '${apps.length} apps - ${todos.length} builds';
      });
    } catch (e) {
      setState(() {
        mensaje = 'Error de conexion';
      });
    }
    setState(() {
      cargando = false;
    });
  }

  Future<void> mostrarDialogoStartBuild(dynamic app) async {
    List<Map<String, String>> wfs = workflowsDe(app);
    if (wfs.isEmpty) {
      setState(() {
        mensaje = 'Esta app no tiene workflow';
      });
      return;
    }
    String wfSeleccionado = wfs[0]['id'] ?? '';
    String ramaInicial = 'main';
    if (app['ultimoBuild'] != null && app['ultimoBuild']['branch'] != null) {
      ramaInicial = app['ultimoBuild']['branch'].toString();
    }
    TextEditingController branchText = TextEditingController(text: ramaInicial);
    String nombreAppDialogo = (app['appName'] ?? '').toString();

    bool? confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1A2230),
          title: const Text('Start new build', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(nombreAppDialogo, style: const TextStyle(color: Colors.white54)),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: wfSeleccionado,
                dropdownColor: const Color(0xFF1A2230),
                decoration: const InputDecoration(
                  labelText: 'Workflow',
                  labelStyle: TextStyle(color: Colors.white54),
                ),
                items: wfs.map((w) {
                  String idW = w['id'] ?? '';
                  String nombreW = w['name'] ?? '';
                  return DropdownMenuItem(value: idW, child: Text(nombreW, style: const TextStyle(color: Colors.white)));
                }).toList(),
                onChanged: (v) {
                  if (v != null) {
                    wfSeleccionado = v;
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: branchText,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Branch',
                  labelStyle: TextStyle(color: Colors.white54),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Start new build'),
            ),
          ],
        );
      },
    );
    if (confirmar != true) {
      return;
    }
    String ramaFinal = branchText.text.trim();
    if (ramaFinal.isEmpty) {
      ramaFinal = 'main';
    }
    String appIdFinal = app['_id'].toString();
    await iniciarBuildReal(appIdFinal, wfSeleccionado, ramaFinal);
  }

  Future<void> iniciarBuildReal(String appId, String wfId, String branch) async {
    String token = tokenCtrl.text.trim();
    setState(() {
      mensaje = 'Iniciando build en ' + branch + '...';
    });
    try {
      final res = await http.post(
        Uri.parse('https://api.codemagic.io/builds'),
        headers: {'x-auth-token': token, 'Content-Type': 'application/json'},
        body: jsonEncode({'appId': appId, 'workflowId': wfId, 'branch': branch}),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        setState(() {
          mensaje = 'Build iniciado';
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Build iniciado')),
          );
        }
        await cargar();
      } else {
        setState(() {
          mensaje = 'No se pudo iniciar. Codigo: ' + res.statusCode.toString();
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error ' + res.statusCode.toString() + ': ' + res.body)),
          );
        }
      }
    } catch (_) {
      setState(() {
        mensaje = 'Error al iniciar';
      });
    }
  }

  Future<void> cancelarBuild(dynamic b) async {
    String token = tokenCtrl.text.trim();
    String id = '';
    if (b['_id'] != null) {
      id = b['_id'].toString();
    } else if (b['buildId'] != null) {
      id = b['buildId'].toString();
    }
    final res = await http.post(
      Uri.parse('https://api.codemagic.io/builds/' + id + '/cancel'),
      headers: {'x-auth-token': token},
    );
    setState(() {
      if (res.statusCode == 200) {
        mensaje = 'Build cancelado';
      } else {
        mensaje = 'No se pudo cancelar';
      }
    });
    await cargar();
  }

  void abrirSettings(dynamic app) {
    List<Map<String, String>> wfs = workflowsDe(app);
    String appId = app['_id'].toString();
    String nombreApp = (app['appName'] ?? '').toString();
    String ultimoTexto = 'Sin builds todavia';
    if (app['ultimoBuild'] != null) {
      String estadoU = (app['ultimoBuild']['status'] ?? '').toString();
      String creadoU = timeAgo(app['ultimoBuild']['createdAt']?.toString());
      String ramaU = (app['ultimoBuild']['branch'] ?? '').toString();
      ultimoTexto = estadoU + ' - ' + creadoU + ' - Branch: ' + ramaU;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: const Color(0xFF0B0F16),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0B0F16),
            title: Text(nombreApp),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text('App Settings', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('ID: ' + appId, style: const TextStyle(color: Colors.white54)),
              const SizedBox(height: 16),
              ListTile(
                tileColor: const Color(0xFF1A2230),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                title: const Text('Copiar App ID', style: TextStyle(color: Colors.white)),
                trailing: const Icon(Icons.copy, color: Colors.white70),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: appId));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('App ID copiado')),
                  );
                },
              ),
              const SizedBox(height: 12),
              ListTile(
                tileColor: const Color(0xFF1A2230),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                title: const Text('Abrir en codemagic.io', style: TextStyle(color: Colors.white)),
                subtitle: Text('codemagic.io/app/' + appId + '/settings', style: const TextStyle(color: Colors.white54)),
                trailing: const Icon(Icons.open_in_new, color: Colors.white70),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: 'https://codemagic.io/app/' + appId + '/settings'));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link copiado, pegalo en el navegador')),
                  );
                },
              ),
              const SizedBox(height: 20),
              const Text('Workflows', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (wfs.isEmpty) const Text('Sin workflows', style: TextStyle(color: Colors.white54)),
              ...wfs.map((w) {
                String nombreW = w['name'] ?? '';
                String idW = w['id'] ?? '';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: const Color(0xFF1A2230), borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(nombreW, style: const TextStyle(color: Colors.white, fontSize: 16)),
                      Text(idW, style: const TextStyle(color: Colors.white38, fontSize: 12)),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 20),
              const Text('Ultimo build', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(ultimoTexto, style: const TextStyle(color: Colors.white54)),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    mostrarDialogoStartBuild(app);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B5CFF),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('Start new build', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void abrirDetalleBuild(dynamic b) {
    String nombreB = (b['appName'] ?? 'App').toString();
    String numB = '';
    if (b['build'] != null) {
      numB = b['build'].toString();
    } else if (b['buildId'] != null) {
      numB = b['buildId'].toString();
    }
    String estadoB = (b['status'] ?? '').toString();
    String wfB = '';
    if (b['workflow'] != null) {
      wfB = b['workflow'].toString();
    } else if (b['workflowId'] != null) {
      wfB = b['workflowId'].toString();
    }
    String ramaB = (b['branch'] ?? '').toString();
    String creadoB = timeAgo(b['createdAt']?.toString());
    String idB = '';
    if (b['_id'] != null) {
      idB = b['_id'].toString();
    }
    String detalle = 'Estado: ' + estadoB + '\nWorkflow: ' + wfB + '\nBranch: ' + ramaB + '\nCreado: ' + creadoB + '\nID: ' + idB;
    bool esCancelable = estadoB == 'building' || estadoB == 'queued' || estadoB == 'running' || estadoB == 'waiting';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A2230),
        title: Text(nombreB + ' - Build ' + numB, style: const TextStyle(color: Colors.white)),
        content: Text(detalle, style: const TextStyle(color: Colors.white70)),
        actions: [
          if (esCancelable)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                cancelarBuild(b);
              },
              child: const Text('Cancelar build', style: TextStyle(color: Colors.red)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const fondo = Color(0xFF0B0F16);
    const tarjeta = Color(0xFF1A2230);
    const azul = Color(0xFF0B5CFF);
    String tituloTab = 'Overview of your apps';
    if (tab == 1) {
      tituloTab = mensaje;
    }
    if (tab == 2) {
      tituloTab = 'Tus equipos en Codemagic';
    }

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: fondo,
      drawer: Drawer(
        backgroundColor: tarjeta,
        child: ListView(
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: fondo),
              child: Text('codemagic', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.apps, color: Colors.white),
              title: const Text('Applications', style: TextStyle(color: Colors.white)),
              selected: tab == 0,
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  tab = 0;
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.build, color: Colors.white),
              title: const Text('Builds', style: TextStyle(color: Colors.white)),
              selected: tab == 1,
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  tab = 1;
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.group, color: Colors.white),
              title: const Text('Teams', style: TextStyle(color: Colors.white)),
              selected: tab == 2,
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  tab = 2;
                });
              },
            ),
            const Divider(color: Colors.white12),
            ListTile(
              leading: const Icon(Icons.refresh, color: Colors.white),
              title: const Text('Recargar', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(context);
                cargar();
              },
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('codemagic', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                  GestureDetector(
                    onTap: () => _scaffoldKey.currentState?.openDrawer(),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.menu, color: Colors.white),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() {
                      tab = 0;
                    }),
                    child: Text('Applications', style: TextStyle(color: tab == 0 ? Colors.white : Colors.white38, fontSize: 30, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 16),
                  GestureDetector(
                                      onTap: () => setState(() {
                      tab = 1;
                    }),
                    child: Text('Builds', style: TextStyle(color: tab == 1 ? Colors.white : Colors.white38, fontSize: 30, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(tituloTab, style: const TextStyle(color: Colors.white54, fontSize: 16)),
              const SizedBox(height: 16),
              TextField(
                controller: tokenCtrl,
                obscureText: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Token API Codemagic',
                  labelStyle: const TextStyle(color: Colors.white54),
                  filled: true,
                  fillColor: tarjeta,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: cargando ? null : cargar,
                      style: ElevatedButton.styleFrom(backgroundColor: azul, foregroundColor: Colors.white),
                      child: Text(cargando ? 'Cargando...' : 'Cargar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => setState(() {
                      mostrandoBusqueda = !mostrandoBusqueda;
                    }),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.search, color: Colors.white),
                    ),
                  ),
                ],
              ),
              if (mostrandoBusqueda)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: 'Buscar app por nombre...',
                      hintStyle: TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: Color(0xFF1A2230),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Text(mensaje, style: const TextStyle(color: Colors.white54, fontSize: 14)),
              const Divider(color: Colors.white12),
              const SizedBox(height: 20),
              if (tab == 0) ...[
                if (apps.isEmpty && !cargando)
                  const Center(child: Text('Pega tu token y toca Cargar', style: TextStyle(color: Colors.white54))),
                if (cargando) const Center(child: CircularProgressIndicator(color: Colors.white)),
                ...appsFiltradas.map((app) {
                  dynamic ultimo = app['ultimoBuild'];
                  String estado = (app['ultimoEstado'] ?? '').toString();
                  bool esVerde = estado == 'finished';
                  String nombreApp = (app['appName'] ?? '').toString();
                  String ultimoTxt = 'Last build: -';
                  if (ultimo != null) {
                    ultimoTxt = 'Last build: ' + timeAgo(ultimo['createdAt']?.toString());
                  }
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: tarjeta,
                      borderRadius: BorderRadius.circular(16),
                      border: Border(left: BorderSide(color: esVerde ? Colors.green : Colors.white12, width: 5)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const SizedBox(width: 40),
                            Container(
                              width: 58,
                              height: 58,
                              decoration: const BoxDecoration(color: Color(0xFF1E90FF), shape: BoxShape.circle),
                              child: const Icon(Icons.layers, color: Colors.white, size: 32),
                            ),
                            GestureDetector(
                              onTap: () => abrirSettings(app),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(10)),
                                child: const Icon(Icons.settings, color: Colors.white70),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(nombreApp, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(ultimoTxt, style: const TextStyle(color: Colors.white54, fontSize: 14)),
                        const SizedBox(height: 18),
                        ElevatedButton(
                          onPressed: () => mostrarDialogoStartBuild(app),
                          style: ElevatedButton.styleFrom(backgroundColor: azul, foregroundColor: Colors.white),
                          child: const Text('Start new build'),
                        ),
                      ],
                    ),
                  );
                }),
              ],
              if (tab == 1) ...[
                if (builds.isEmpty && !cargando) const Text('Sin builds', style: TextStyle(color: Colors.white54)),
                ...builds.map((b) {
                  String estadoB = (b['status'] ?? '').toString();
                  String nombreB = (b['appName'] ?? 'App').toString();
                  String numB = '';
                  if (b['build'] != null) {
                    numB = b['build'].toString();
                  } else if (b['buildId'] != null) {
                    numB = b['buildId'].toString();
                  }
                  String ramaB = (b['branch'] ?? '').toString();
                  String fechaB = timeAgo(b['createdAt']?.toString());
                  Color colorE = Colors.orange;
                  if (estadoB == 'finished') {
                    colorE = Colors.green;
                  }
                  if (estadoB == 'failed') {
                    colorE = Colors.red;
                  }
                  String linea1 = nombreB + ' - Build ' + numB;
                  String linea2 = estadoB + ' - ' + ramaB;
                  return GestureDetector(
                    onTap: () => abrirDetalleBuild(b),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: tarjeta, borderRadius: BorderRadius.circular(14)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(linea1, style: const TextStyle(color: Colors.white, fontSize: 18)),
                          const SizedBox(height: 4),
                          Text(linea2, style: TextStyle(color: colorE, fontSize: 15)),
                          Text(fechaB, style: const TextStyle(color: Colors.white38, fontSize: 13)),
                        ],
                      ),
                    ),
                  );
                }),
              ],
              if (tab == 2) ...[
                const Text('Teams', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text('Toca una app para entrar a sus Settings.', style: TextStyle(color: Colors.white54)),
                const SizedBox(height: 16),
                ...apps.map((app) {
                  String nombreT = (app['appName'] ?? '').toString();
                  String idT = (app['_id'] ?? '').toString();
                  return ListTile(
                    tileColor: tarjeta,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    title: Text(nombreT, style: const TextStyle(color: Colors.white)),
                    subtitle: Text('App ID: ' + idT, style: const TextStyle(color: Colors.white54)),
                    trailing: const Icon(Icons.arrow_forward_ios, color: Colors.white54, size: 16),
                    onTap: () => abrirSettings(app),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
                 
