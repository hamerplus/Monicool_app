import 'package:flutter/material.dart';
import 'package:monicool_app/screens/login_screen.dart';
import 'package:monicool_app/services/auth_service.dart';
import 'screens/home_screen.dart';

void main() => runApp(const MonicoolApp());

class MonicoolApp extends StatelessWidget {
  const MonicoolApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Monicool',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: ThemeMode.system,
      routes: {
        '/home': (context) => const HomeScreen(),
        '/login': (context) => const LoginScreen(),
      },
      home: FutureBuilder<String?>(
        future: AuthService().getToken(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          } else if (snapshot.hasData && snapshot.data != null) {
            return const HomeScreen();
          } else {
            return const LoginScreen();
          }
        },
      ),
    );
  }
}
