import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
import 'Annual_calender/year_month_selection_page.dart';
import 'Annual_calender/calendar_view_page.dart';
import 'login/login_page.dart';
import 'pages/profile_page.dart';
import 'services/auth_service.dart';
import 'services/notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase
  await Firebase.initializeApp();
  
  // Initialize Firebase Cloud Messaging background handler
  FirebaseMessaging.onBackgroundMessage(NotificationService.firebaseMessagingBackgroundHandler);
  
  // Initialize Supabase
  await Supabase.initialize(
    url: 'https://tpovcgxoxzhcwvwwrdma.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InRwb3ZjZ3hveHpoY3d2d3dyZG1hIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjcxNzYzMTYsImV4cCI6MjA4Mjc1MjMxNn0.o9r5iLxhEmvt_ImdBfmzbbzy7ctASyhpQsbHUaPYt_o',
  );
  
  // Initialize Notification Service
  await NotificationService().initialize();
  
  runApp(const MyApp());
}

// Supabase client instance
final supabase = Supabase.instance.client;

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fotoday',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const AuthWrapper(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final AuthService _authService = AuthService();
  bool _isCheckingFirstTime = true;
  bool _isFirstTimeUser = true;

  @override
  void initState() {
    super.initState();
    _checkFirstTimeUser();
  }

  Future<void> _checkFirstTimeUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? imagePath = prefs.getString('calendar_uploaded_image');
      
      // Check if image exists and file is valid
      bool hasImage = false;
      if (imagePath != null && imagePath.isNotEmpty) {
        final imageFile = File(imagePath);
        hasImage = imageFile.existsSync();
      }
      
      setState(() {
        _isFirstTimeUser = !hasImage;
        _isCheckingFirstTime = false;
      });
    } catch (e) {
      debugPrint('Error checking first time user: $e');
      setState(() {
        _isFirstTimeUser = true; // Default to first time if error
        _isCheckingFirstTime = false;
      });
    }
  }
  
  Future<bool> _isGuestUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('is_guest_user') ?? false;
    } catch (e) {
      debugPrint('Error checking guest user: $e');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Show loading while checking first time status
    if (_isCheckingFirstTime) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(
            color: Colors.black,
          ),
        ),
      );
    }

    return StreamBuilder<firebase_auth.User?>(
      stream: _authService.authStateChanges,
      builder: (context, snapshot) {
        // Check for errors
        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: Text('Error: ${snapshot.error}'),
            ),
          );
        }

        // Show loading while checking auth state (only on initial connection)
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: CircularProgressIndicator(
                color: Colors.black,
              ),
            ),
          );
        }
        
        // Get the current user from snapshot or directly from auth service
        final firebase_auth.User? user = snapshot.data ?? _authService.currentUser;
        
        // For logged in users
        if (user != null) {
          // If first time user, show setup flow
          if (_isFirstTimeUser) {
            return const YearMonthSelectionPage();
          }
          // If returning user, go directly to calendar view page
          return const CalendarViewPage();
        }
        
        // Check if user is a guest (async check)
        return FutureBuilder<bool>(
          future: _isGuestUser(),
          builder: (context, guestSnapshot) {
            if (guestSnapshot.connectionState == ConnectionState.waiting) {
              return Scaffold(
                backgroundColor: Colors.white,
                body: Center(
                  child: CircularProgressIndicator(color: Colors.black),
                ),
              );
            }
            
            final bool isGuest = guestSnapshot.data ?? false;
            
            // For guest users, check if they have completed setup
            if (isGuest) {
              // If first time guest user, show setup flow
              if (_isFirstTimeUser) {
                return const YearMonthSelectionPage();
              }
              // If returning guest user, go directly to calendar view page
              return const CalendarViewPage();
            }
            
            // Show home page for new users (not logged in, not guest)
            return MyHomePage(user: user);
          },
        );
      },
    );
  }
}

class MyHomePage extends StatefulWidget {
  final firebase_auth.User? user;
  
  const MyHomePage({super.key, required this.user});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  bool _isGuest = false;

  @override
  void initState() {
    super.initState();
    _checkGuestStatus();
  }

  Future<void> _checkGuestStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bool isGuest = prefs.getBool('is_guest_user') ?? false;
      setState(() {
        _isGuest = isGuest;
      });
    } catch (e) {
      setState(() {
        _isGuest = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = widget.user != null;
    final canAccessCalendar = isLoggedIn || _isGuest;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Stack(
          children: [
            // Top right profile button (only for logged in users)
            if (isLoggedIn)
            Positioned(
              top: 16,
              right: 16,
                child: IconButton(
                  icon: const Icon(
                    Icons.person,
                      color: Colors.black87,
                    ),
                  tooltip: 'Profile',
                    onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const ProfilePage(),
                        ),
                      );
                    },
              ),
            ),
            
            // Main content - Centered logo and button
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo in center
                  Image.asset(
                    'assets/logo.png',
                    width: 200,
                    height: 200,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      // Fallback to icon if image not found
                      return Container(
                        width: 200,
                        height: 200,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: const Icon(
                      Icons.calendar_today,
                          size: 100,
                      color: Colors.white,
                    ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  // Tagline below logo
                  Text(
                    'your personal photo calendar',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.black87,
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 48),
                  // Button below logo
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: canAccessCalendar
                      ? ElevatedButton(
                        onPressed: () {
                          if (isLoggedIn) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const YearMonthSelectionPage(),
                              ),
                            );
                          } else {
                            // Guest user - go to calendar
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const CalendarViewPage(),
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                            minimumSize: const Size(double.infinity, 56),
                        ),
                        child: const Text(
                            'Open Calendar',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                          ),
                        ),
                        )
                      : ElevatedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const LoginPage(),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                            minimumSize: const Size(double.infinity, 56),
                        ),
                        child: const Text(
                            'Sign up / Login',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                          ),
                        ),
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}