import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Codemagic App',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
        appBarTheme: const AppBarTheme(backgroundColor: Colors.black, foregroundColor: Colors.white),
        cardColor: const Color(0xFF111111),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          labelStyle: TextStyle(color: Colors.white70),
        ),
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
  String mensaje = 'Pegá tu Token nuevo y tocá Cargar';
  List<dynamic> builds = [];
  bool cargando = false;

  Future<void> cargar() async {
    final token = tokenCtrl.text.trim();
    if (token.isEmpty) { setState(() => mensaje = 'Pegá el token primero'); return; }
    setState(() { cargando = true; mensaje = 'Cargando...'; builds = []; });
    try {
      final res = await http.get(Uri.parse('https://api.codemagic.io/apps'), headers: {'x-auth-token': token});
      if (res.statusCode != 200) {
        setState(() => mensaje = 'Error ${res.statusCode}: Token inválido. Revisá que sea
