import 'package:finbiz/core/widgets/finbiz_logo.dart';
import 'package:finbiz/data/services/supabase_service.dart';
import 'package:material_ui/material_ui.dart';

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FinBizLogo(),
                SizedBox(height: 24),
                Text(
                  'FinBiz siap digunakan',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 12),
                Text(
                  SupabaseService.isConfigured
                      ? 'Supabase dikonfigurasi untuk autentikasi dan sinkronisasi profil usaha serta stok.'
                      : 'Aplikasi berjalan dalam mode lokal tanpa backend.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
