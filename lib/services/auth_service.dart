import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static const String baseUrl =
      'https://flaskapiexample-production.up.railway.app';

  // 🔹 Web usa SharedPreferences, móvil usa SecureStorage
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Future<void> _saveData(String key, String value) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } else {
      await _storage.write(key: key, value: value);
    }
  }

  Future<String?> _readData(String key) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    } else {
      return await _storage.read(key: key);
    }
  }

  Future<void> _deleteData(String key) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } else {
      await _storage.delete(key: key);
    }
  }

  // 🔹 LOGIN
  Future<String?> login(String username, String password) async {
    final url = Uri.parse('$baseUrl/users/login');
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username, 'password': password}),
      );

      print('LOGIN => Código: ${response.statusCode}, Body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final token = data['access_token'];
        await _saveData('jwt', token);
        await _saveData('username', username);
        return token;
      } else if (response.statusCode == 404) {
        throw Exception('Usuario no encontrado');
      } else if (response.statusCode == 401) {
        throw Exception('Usuario o contraseña incorrectos');
      } else {
        throw Exception('Error al iniciar sesión (${response.statusCode})');
      }
    } catch (e) {
      throw Exception('Error de conexión: $e');
    }
  }

  // 🔹 REGISTRO
  Future<bool> register(String username, String password) async {
    final url = Uri.parse('$baseUrl/users/register');
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username, 'password': password}),
      );

      print(
          'REGISTER => Código: ${response.statusCode}, Body: ${response.body}');

      if (response.statusCode == 201 || response.statusCode == 200) {
        await _saveData('username', username);
        return true;
      } else if (response.statusCode == 409) {
        throw Exception('Usuario ya registrado');
      } else {
        throw Exception('Error al registrarse (${response.statusCode})');
      }
    } catch (e) {
      throw Exception('Error de conexión: $e');
    }
  }

  // 🔹 TOKEN
  Future<String?> getToken() async => await _readData('jwt');

  // 🔹 NOMBRE USUARIO
  Future<String?> getUsername() async => await _readData('username');

  // 🔹 LOGOUT
  Future<void> logout() async {
    await _deleteData('jwt');
    await _deleteData('username');
  }
}
