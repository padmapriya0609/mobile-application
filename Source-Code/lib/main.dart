import 'package:flutter/material.dart';
import 'parent_registration_screen.dart';
import 'login_screen.dart';

void main() {
  runApp(const LittleLightsApp());
}

class LittleLightsApp extends StatelessWidget {
  const LittleLightsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Little Lights',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7FBFF),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4A86F7),
          primary: const Color(0xFF4A86F7),
        ),
      ),
      home: const ChildCareHomeScreen(),
    );
  }
}

class ChildCareHomeScreen extends StatelessWidget {
  const ChildCareHomeScreen({super.key});

  static const blue = Color(0xFF4A86F7);
  static const navy = Color(0xFF183B66);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 380;

            return Stack(
              children: [
                Positioned(
                  right: -70,
                  top: -42,
                  child: Container(
                    width: 180,
                    height: 180,
                    decoration: const BoxDecoration(
                      color: Color(0xFFE7F1FF),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Positioned(
                  left: -36,
                  bottom: -42,
                  child: Container(
                    width: 130,
                    height: 130,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFF1D7),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 24 : 36,
                      vertical: 20,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const _AppLogo(),
                          const SizedBox(height: 18),
                          const Text(
                            'Little Lights',
                            style: TextStyle(
                              color: navy,
                              fontSize: 25,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 32),
                          const _WelcomeIllustration(),
                          const SizedBox(height: 28),
                          const Text(
                            'Welcome!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: navy,
                              fontSize: 36,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'A happy place for little minds\nto learn, play, and grow.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF73849A),
                              fontSize: 16,
                              height: 1.45,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 34),
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: FilledButton(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const LoginScreen(),
                                  ),
                                );
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: blue,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: const Text('Login'),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: OutlinedButton(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const ParentRegistrationScreen(),
                                  ),
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: blue,
                                side: const BorderSide(color: blue, width: 1.5),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: const Text('Register'),
                            ),
                          ),
                          const SizedBox(height: 18),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AppLogo extends StatelessWidget {
  const _AppLogo();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 78,
      height: 78,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4A86F7).withOpacity(0.14),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: Color(0xFF4A86F7),
              shape: BoxShape.circle,
            ),
          ),
          const Icon(
            Icons.wb_sunny_rounded,
            color: Colors.white,
            size: 34,
          ),
          const Positioned(
            right: 5,
            top: 8,
            child: Icon(
              Icons.star_rounded,
              color: Color(0xFFFFCA58),
              size: 18,
            ),
          ),
        ],
      ),
    );
  }
}

class _WelcomeIllustration extends StatelessWidget {
  const _WelcomeIllustration();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 170,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            width: 220,
            height: 132,
            decoration: const BoxDecoration(
              color: Color(0xFFEAF3FF),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(110),
                topRight: Radius.circular(110),
              ),
            ),
          ),
          Positioned(
            left: 18,
            top: 28,
            child: Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: Color(0xFFFFD56A),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.star_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
          Positioned(
            right: 26,
            top: 12,
            child: Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(
                color: Color(0xFFFFA6B8),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            right: 15,
            top: 52,
            child: Transform.rotate(
              angle: 0.8,
              child: Container(
                width: 15,
                height: 15,
                decoration: const BoxDecoration(
                  color: Color(0xFF84C9C7),
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            child: Container(
              width: 104,
              height: 130,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: 14,
                    child: Icon(
                      Icons.face_rounded,
                      size: 74,
                      color: Color(0xFFFFCBAA),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    child: Icon(
                      Icons.checkroom_rounded,
                      size: 64,
                      color: Color(0xFF77A7F7),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
