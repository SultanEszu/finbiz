import 'package:finbiz/data/services/api_client.dart';
import 'package:finbiz/core/widgets/finbiz_logo.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.go(
        ApiClient.instance.currentUser == null ? '/login' : '/dashboard',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FinBizLogo(size: 36),
            SizedBox(height: 20),
            Text('Keuangan bisnis dalam kendali Anda'),
          ],
        ),
      ),
    );
  }
}
