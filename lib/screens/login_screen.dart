import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../services/location_service.dart';
import 'home_screen.dart';
import 'nurse_portal_screen.dart';
import 'caregiver_register_screen.dart';
import '../services/pwa_install_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _openedAutoRegister = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_openedAutoRegister && mounted) {
        try {
          final regParam = Uri.base.queryParameters['register'];
          if (regParam == '1' || regParam == 'true') {
            _openedAutoRegister = true;
            _openCaregiverRegister();
          }
        } catch (_) {}
      }
    });
  }

  Future<void> _openCaregiverRegister() async {
    final result = await Navigator.push<Map<String, String>?>(
      context,
      MaterialPageRoute(builder: (_) => const CaregiverRegisterScreen()),
    );
    if (result != null && mounted) {
      final user = result['username'] ?? '';
      final pass = result['password'] ?? '';
      if (user.isNotEmpty) {
        _usernameController.text = user;
        _passwordController.text = pass;
        setState(() {});
        _handleLogin();
      }
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final provider = context.read<AppProvider>();

    final success = await provider.login(
      _usernameController.text,
      _passwordController.text,
      autoNotify: false,
    );

    if (mounted) {
      if (success) {
        if (provider.isNurse) {
          // 1. منع دخول مقدم الخدمة من الواي فاي (Wi-Fi) — الدخول من داتا الموبايل (بيانات الشبكة 4G) فقط!
          if (LocationService.isUsingWifi()) {
            await provider.logout();
            if (mounted) {
              setState(() => _isLoading = false);
              _showWifiBlockedDialog(context);
            }
            return;
          }

          // 2. فحص الـ GPS قبل السماح لمقدم الخدمة بفتح البوابة (يسمح حتى 300م داخل المباني المغلقة ويرفض الموقع التقريبي تماماً)
          final loc = await LocationService.getCurrentLocation(
            maxAccuracyMeters: GeoLocationResult.maxAllowedLoginAccuracyMeters,
          );
          final hasValidGps = loc != null && loc.isAcceptableForLogin;

          if (hasValidGps) {
            final cg = provider.currentNurseCaregiver;
            if (cg != null) {
              await provider.recordCaregiverOnlinePing(
                caregiverId: cg.id,
                latitude: loc.latitude,
                longitude: loc.longitude,
                accuracy: loc.accuracy,
                isLoginEvent: true,
              );
            }
            if (mounted) {
              setState(() => _isLoading = false);
              provider.notifyLoginComplete();
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const NursePortalScreen(hasInitialGps: true)),
              );
            }
          } else {
            // إلغاء الجلسة مؤقتاً وحجب الدخول إذا لم يتم تفعيل الـ GPS حتى لا تتجاوز الشاشة الحظر
            await provider.logout();
            if (mounted) {
              setState(() => _isLoading = false);
              _showGpsRequiredDialog(context, provider, gpsError: loc?.errorMessage);
            }
          }
        } else {
          setState(() => _isLoading = false);
          provider.notifyLoginComplete();
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const HomeScreen()),
          );
        }
      } else {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              provider.loginError ?? 'خطأ في اسم المستخدم أو كلمة المرور',
              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            backgroundColor: AppTheme.redDebt,
          ),
        );
      }
    }
  }

  void _showWifiBlockedDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.red.shade50, shape: BoxShape.circle),
                child: const Icon(Icons.wifi_off_rounded, color: Color(0xFFDC2626), size: 24),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  '🛑 ممنوع الدخول من الواي فاي (Wi-Fi)',
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 15.5, color: Color(0xFF991B1B)),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFCA5A5)),
                ),
                child: const Text(
                  'الدخول لمقدمي الخدمة مسموح من خلال «داتا الموبايل / بيانات الشبكة (4G)» فقط، لأن الواي فاي قد يرسل موقعاً جغرافياً خاطئاً.',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF991B1B)),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'الخطوات المطلوبة الآن:\n'
                '1) أغلق الواي فاي (Wi-Fi) تماماً من هاتفك.\n'
                '2) افتح بيانات الهاتف (داتا الشبكة / 4G).\n'
                '3) اضغط على الزر الأخضر بالأسفل للدخول فوراً.',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), height: 1.6),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: Color(0xFF475569))),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(c);
                _handleLogin();
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              icon: const Icon(Icons.signal_cellular_alt_rounded, size: 18),
              label: const Text('أغلقت الواي فاي — دخول بالداتا الآن', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
  }

  void _showGpsRequiredDialog(BuildContext context, AppProvider provider, {String? gpsError}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.red.shade50, shape: BoxShape.circle),
                child: const Icon(Icons.location_off_rounded, color: Colors.red, size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('يلزم تفعيل الـ GPS أولاً 📍', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (gpsError != null && gpsError.trim().isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFEF4444)),
                  ),
                  child: Text(
                    gpsError,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.5, fontWeight: FontWeight.w900, color: Color(0xFF991B1B)),
                  ),
                ),
              ],
              const Text(
                'تنبيه إداري إلزامي: لا يُسمح بفتح البرنامج أو تسجيل الدخول إلا بتفعيل «الموقع الدقيق (Precise GPS)» بالظبط — الموقع التقريبي مرفوض نهائياً.',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('📌 خطوات تفعيل الموقع الدقيق (وليس التقريبي):', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, fontSize: 11.5, color: Color(0xFF92400E))),
                    SizedBox(height: 4),
                    Text('1. شغّل GPS في هاتفك من الشريط العلوي.', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF78350F), fontWeight: FontWeight.bold)),
                    Text('2. في أندرويد: الإعدادات ← التطبيقات ← Chrome ← الأذونات ← الموقع ← فعّل «استخدام الموقع الدقيق (Precise)».', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF78350F), fontWeight: FontWeight.bold)),
                    Text('3. في آيفون: الإعدادات ← الخصوصية ← خدمات الموقع ← Safari ← فعّل «الموقع الدقيق (Precise Location)».', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF78350F), fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () => LocationService.openMapUrl('https://mmhwahdan-ui.github.io/elite-grand/tutorial.html'),
              icon: const Icon(Icons.play_circle_fill_rounded, size: 15, color: Colors.amber),
              label: const Text('فيديو الشرح 🎥', style: TextStyle(fontFamily: 'Cairo', color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(c);
                _handleLogin();
              },
              icon: const Icon(Icons.my_location_rounded, size: 16),
              label: const Text('تفعيل الـ GPS والمحاولة الآن 📍', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F766E), foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppTheme.primary,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Hospital Logo & Name
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white.withValues(alpha: 0.15), width: 2),
                      ),
                      child: const Icon(
                        Icons.local_hospital_rounded,
                        color: AppTheme.accentBright,
                        size: 52,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'إيليت جراند',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        fontFamily: 'Cairo',
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'نظام إدارة ومتابعة وحسابات التمريض المنزلي',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFFE2E8F0),
                        fontFamily: 'Cairo',
                       fontWeight: FontWeight.bold,),
                    ),
                    const SizedBox(height: 32),

                    // Login Card
                    Card(
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'تسجيل الدخول',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Cairo',
                                  color: AppTheme.primary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'أدخل اسم المستخدم وكلمة المرور المسندة إليك:',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF334155),
                                  fontFamily: 'Cairo',
                                 fontWeight: FontWeight.bold,),
                              ),
                              const SizedBox(height: 16),

                              if (provider.sessionRevokedReason != null && provider.sessionRevokedReason!.isNotEmpty) ...[
                                Container(
                                  margin: const EdgeInsets.only(bottom: 14),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFF87171), width: 1.4),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Icon(Icons.lock_reset_rounded, color: Color(0xFFDC2626), size: 20),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          provider.sessionRevokedReason!,
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFF991B1B),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              // Username Input
                              TextFormField(
                                controller: _usernameController,
                                decoration: const InputDecoration(
                                  labelText: 'كود مقدم الخدمة أو رقم التليفون المسجل',
                                  hintText: 'التمريض: الكود (مثال: CG-014) أو رقم الموبايل (010...)',
                                  prefixIcon: Icon(Icons.badge_outlined),
                                  helperText: 'يمكن لمقدم الخدمة الدخول بالكود الخاص به أو برقم التليفون المسجل',
                                  helperStyle: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: AppTheme.accentBright, fontWeight: FontWeight.bold),
                                ),
                                validator: (v) => v == null || v.trim().isEmpty ? 'يرجى إدخال الكود أو رقم التليفون أو اسم المستخدم' : null,
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFFF59E0B)),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.signal_cellular_alt_rounded, color: Color(0xFFB45309), size: 18),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '📶 تنبيه لمقدمي الخدمة: يجب غلق الواي فاي (Wi-Fi) والدخول من خلال داتا الموبايل (بيانات الشبكة) فقط.',
                                        style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF92400E)),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),

                              // Password Input
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                decoration: InputDecoration(
                                  labelText: 'كلمة المرور (Password)',
                                  hintText: '••••••••',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                                    onPressed: () {
                                      setState(() => _obscurePassword = !_obscurePassword);
                                    },
                                  ),
                                ),
                                validator: (v) => v == null || v.trim().isEmpty ? 'يرجى إدخال كلمة المرور' : null,
                              ),
                              const SizedBox(height: 24),

                              // Submit Button
                              ElevatedButton(
                                onPressed: _isLoading ? null : _handleLogin,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primary,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                child: _isLoading
                                    ? const SizedBox(
                                        height: 22,
                                        width: 22,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Text(
                                        'دخول إلى النظام',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: 'Cairo',
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Self-Registration Button for New Caregivers
                    ElevatedButton.icon(
                      onPressed: _openCaregiverRegister,
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
                      label: const Text(
                        'مقدم خدمة جديد؟ سجّل بياناتك واحصل على كودك فوراً ✨',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentBright,
                        foregroundColor: const Color(0xFF0A2540),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 2,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // PWA Install Button (For PC and Mobile devices without browser bar)
                    if (!PwaInstallService.isStandalone())
                      OutlinedButton.icon(
                        onPressed: () => PwaInstallService.handleInstallClick(context),
                        icon: const Icon(Icons.install_mobile_rounded, color: AppTheme.accentBright, size: 20),
                        label: const Text(
                          'تثبيت البرنامج على الجهاز (كمبيوتر / أندرويد)',
                          style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppTheme.accentBright, width: 1.2),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () => LocationService.openMapUrl('https://mmhwahdan-ui.github.io/elite-grand/tutorial.html'),
                      icon: const Icon(Icons.play_circle_fill_rounded, color: Colors.amber, size: 18),
                      label: const Text(
                        'فيديو شرح استخدام وتثبيت البرنامج لمقدمي الخدمة 🎥',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.amber, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Cloud Sync indicator footer
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: provider.hasPendingOfflineSync
                                ? Colors.amber
                                : provider.isOnline
                                    ? AppTheme.accentBright
                                    : Colors.orange,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            provider.hasPendingOfflineSync
                                ? 'وضع محلي (توجد بيانات محفوظة بانتظار الرفع السحابي)'
                                : provider.isOnline
                                    ? 'متصل بالسحابة 24/7 (يدعم العمل بدون إنترنت)'
                                    : 'الوضع المحلي (البيانات محفوظة على جهازك)',
                            style: const TextStyle(
                              color: Color(0xFFE2E8F0),
                              fontSize: 11,
                              fontFamily: 'Cairo',
                             fontWeight: FontWeight.bold,),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
