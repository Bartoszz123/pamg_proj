import 'package:flutter/material.dart';

import 'map.dart';

//p pomocnicze
const String kHelperQuestion = 'Jak nazywa się aplikacja?';
const String kHelperAnswer = 'GeoGrav';

const String kValidUsername = 'pamg';
const String kValidPassword = 'projekt';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController helperAnswerController = TextEditingController();

  @override
  void dispose() {
    usernameController.dispose();
    passwordController.dispose();
    helperAnswerController.dispose();
    super.dispose();
  }

  //logowanie
  void login() {
    final username = usernameController.text.trim();
    final password = passwordController.text;

    if (username == kValidUsername && password == kValidPassword) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const MapPage()),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nieprawidłowe dane logowania')),
      );
    }
  }

  //p pomocnicze
  Future<void> showHelperQuestion() async {
    helperAnswerController.clear();
    String? errorText;

    final correct = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Pytanie pomocnicze'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(kHelperQuestion),
                  const SizedBox(height: 12),
                  TextField(
                    controller: helperAnswerController,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Odpowiedź',
                      border: const OutlineInputBorder(),
                      errorText: errorText,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Anuluj'),
                ),
                FilledButton(
                  onPressed: () {
                    final answer =
                        helperAnswerController.text.trim().toLowerCase();
                    if (answer == kHelperAnswer.toLowerCase()) {
                      Navigator.pop(dialogContext, true);
                    } else {
                      setDialogState(() {
                        errorText = 'Nieprawidłowa odpowiedź';
                      });
                    }
                  },
                  child: const Text('Sprawdź'),
                ),
              ],
            );
          },
        );
      },
    );

    if (correct != true || !mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Odzyskiwanie hasła'),
        content: Text('Login: $kValidUsername\nHasło: $kValidPassword'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  //interface i loginpage
  @override
  Widget build(BuildContext context) {
    const Color loginBackground = Color.fromARGB(255, 194, 251, 188);
    const Color darkGreen = Color.fromARGB(255, 0, 67, 7);

    return Scaffold(
      backgroundColor: loginBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 20),
              SizedBox(height: MediaQuery.of(context).size.height * 0.01),
              const Text(
                'GeoGrav',
                style: TextStyle(
                  fontSize: 60,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                  color: darkGreen,
                ),
              ),
              const SizedBox(height: 20),
              const Icon(Icons.lock_outline, size: 70),
              const SizedBox(height: 25),
              const Text(
                'Logowanie',
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 30),
              TextField(
                controller: usernameController,
                decoration: const InputDecoration(
                  labelText: 'Login',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Hasło',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: darkGreen,
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: login,
                  child: const Padding(
                    padding: EdgeInsets.all(15),
                    child: Text('Zaloguj', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: showHelperQuestion,
                style: TextButton.styleFrom(foregroundColor: darkGreen),
                child: const Text('Nie pamiętasz hasła?\nPytanie pomocnicze'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
