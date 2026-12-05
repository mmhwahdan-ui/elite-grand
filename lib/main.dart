import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'providers/app_provider.dart';
import 'services/storage_service.dart';
import 'theme/app_theme.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/nurse_portal_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  final storageService = await StorageService.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AppProvider(storageService: storageService),
        ),
      ],
      child: const EliteGrandApp(),
    ),
  );
}

class EliteGrandApp extends StatelessWidget {
  const EliteGrandApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: AppProvider.scaffoldMessengerKey,
      title: 'إيليت جراند للتمريض المنزلي',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [
        Locale('ar', 'EG'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final fontScale = context.select<AppProvider, double>((p) => p.fontScale);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(fontScale),
            boldText: true,
            highContrast: true,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: Consumer<AppProvider>(
        builder: (context, provider, _) {
          if (provider.currentUser == null) {
            return const LoginScreen();
          }
          if (provider.isNurse) {
            return const NursePortalScreen();
          }
          return const HomeScreen();
        },
      ),
    );
  }
}
