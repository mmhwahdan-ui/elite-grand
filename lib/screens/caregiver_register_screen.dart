import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../services/location_service.dart';
import '../services/pwa_install_service.dart';
import '../theme/app_theme.dart';

class CaregiverRegisterScreen extends StatefulWidget {
  const CaregiverRegisterScreen({super.key});

  @override
  State<CaregiverRegisterScreen> createState() => _CaregiverRegisterScreenState();
}

class _CaregiverRegisterScreenState extends State<CaregiverRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _nationalIdCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _customQualificationCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  static const List<String> _qualificationOptions = [
    'بكالوريوس تمريض',
    'معهد فني تمريض',
    'مساعد تمريض',
    'جليس / مرافق مسنين',
    'أخصائي علاج طبيعي',
    'أخرى',
  ];

  String _selectedQualification = 'بكالوريوس تمريض';
  String _shiftPreference = 'both';
  bool _obscurePassword = true;
  bool _isSubmitting = false;

  CaregiverRegistrationResult? _successResult;
  bool _installPromptHandled = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nationalIdCtrl.dispose();
    _phoneCtrl.dispose();
    _customQualificationCtrl.dispose();
    _areaCtrl.dispose();
    _addressCtrl.dispose();
    _weightCtrl.dispose();
    _heightCtrl.dispose();
    _notesCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  String _toEnglishDigits(String input) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const persianIndic = '۰۱۲۳۴۵۶۷۸۹';
    final buf = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      final aIdx = arabicIndic.indexOf(ch);
      if (aIdx != -1) {
        buf.write(aIdx);
        continue;
      }
      final pIdx = persianIndic.indexOf(ch);
      if (pIdx != -1) {
        buf.write(pIdx);
        continue;
      }
      buf.write(ch);
    }
    return buf.toString();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    final provider = context.read<AppProvider>();

    final qual = _selectedQualification == 'أخرى'
        ? _customQualificationCtrl.text.trim()
        : _selectedQualification;

    final weight = double.tryParse(_toEnglishDigits(_weightCtrl.text.trim()));
    final height = double.tryParse(_toEnglishDigits(_heightCtrl.text.trim()));

    final result = await provider.selfRegisterCaregiver(
      name: _nameCtrl.text,
      nationalId: _nationalIdCtrl.text,
      phone: _phoneCtrl.text,
      qualification: qual.isEmpty ? 'مقدم خدمة تمريض' : qual,
      residenceArea: _areaCtrl.text,
      address: _addressCtrl.text,
      shiftPreference: _shiftPreference,
      weight: weight,
      height: height,
      notes: _notesCtrl.text,
      password: _passwordCtrl.text,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (result.success) {
      setState(() => _successResult = result);
      // After showing the assigned code, ask smoothly if they want to install the app
      if (!PwaInstallService.isStandalone() && !_installPromptHandled) {
        Future.delayed(const Duration(milliseconds: 650), () {
          if (mounted && !_installPromptHandled) {
            _showInstallAskDialog();
          }
        });
      }
    } else if (result.isDuplicate) {
      _showDuplicateDialog(result.message);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message, style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: AppTheme.redDebt,
        ),
      );
    }
  }

  void _showDuplicateDialog(String message) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.amber.shade100, shape: BoxShape.circle),
                child: Icon(Icons.verified_user_rounded, color: Colors.amber.shade900, size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'حسابك متكود بالفعل ✅',
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
          content: Text(
            message,
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.6, fontWeight: FontWeight.bold),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
              icon: const Icon(Icons.login_rounded, size: 16),
              label: const Text('الذهاب لتسجيل الدخول', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showInstallAskDialog() {
    _installPromptHandled = true;
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.accentBright.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.install_mobile_rounded, color: Color(0xFF0F766E), size: 24),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'تثبيت تطبيق إيليت جراند على موبايلك 📲',
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ],
          ),
          content: const Text(
            'هل ترغب في تحميل وتثبيت تطبيق إيليت جراند ليظهر كأيقونة على شاشة هاتفك الرئيسية، وتتابع فرص الحالات الجديدة ومستحقاتك بلمسة واحدة في أي وقت؟',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.6, fontWeight: FontWeight.bold),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ليس الآن', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await PwaInstallService.handleInstallClick(context);
              },
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text(
                'نعم، ثبّت التطبيق الآن',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _copyCredentials() {
    final res = _successResult;
    if (res == null) return;
    final text = 'بيانات دخولي في تطبيق إيليت جراند للتمريض المنزلي 🏥\n'
        '🆔 كود الدخول: ${res.username}\n'
        '🔑 كلمة المرور: ${res.password}\n'
        '🌐 رابط الدخول: https://mmhwahdan-ui.github.io/elite-grand/';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم نسخ كود الدخول وكلمة المرور بنجاح 📋', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
        backgroundColor: Color(0xFF0F766E),
      ),
    );
  }

  void _goToLoginWithCredentials() {
    final res = _successResult;
    Navigator.pop(context, {
      'username': res?.username ?? '',
      'password': res?.password ?? '',
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppTheme.primary,
        appBar: AppBar(
          backgroundColor: AppTheme.primary,
          elevation: 0,
          foregroundColor: Colors.white,
          title: const Text(
            'تسجيل مقدم خدمة جديد',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 17),
          ),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: _successResult != null ? _buildSuccessView() : _buildFormView(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Attractive Header Banner
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF0D9488)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.medical_services_rounded, color: Colors.white, size: 26),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'انضم لفريق إيليت جراند للتمريض المنزلي 🏥',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                'سجّل بياناتك في دقيقة واحدة واحصل على كودك الرسمي وحسابك فوراً لمتابعة فرص الحالات القريبة منك وحساباتك بشفافية كاملة.',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: Color(0xFFE6FFFA),
                  height: 1.5,
                 fontWeight: FontWeight.bold,),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Form Card
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'البيانات الشخصية والمهنية',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'مقدمو الخدمة المتكودون مسبقاً لا يمكنهم إعادة التسجيل.',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF334155), fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),

                  // 1. Full Name
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'الاسم الكامل (ثلاثي أو رباعي) *',
                      hintText: 'مثال: أحمد محمد علي حسن',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    validator: (v) {
                      final words = (v ?? '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
                      if (words.length < 2) return 'يرجى إدخال الاسم ثلاثياً أو رباعياً';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  // 2. National ID
                  TextFormField(
                    controller: _nationalIdCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 14,
                    decoration: const InputDecoration(
                      labelText: 'الرقم القومي (14 رقم) *',
                      hintText: 'أدخل الـ 14 رقم بالبطاقة',
                      prefixIcon: Icon(Icons.credit_card_rounded),
                      counterText: '',
                    ),
                    validator: (v) {
                      final digits = _toEnglishDigits(v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                      if (digits.length != 14) return 'يجب إدخال الرقم القومي كاملاً (14 رقم)';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  // 3. Phone / WhatsApp
                  TextFormField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'رقم الموبايل (واتساب) *',
                      hintText: '01xxxxxxxxx',
                      prefixIcon: Icon(Icons.phone_android_rounded),
                    ),
                    validator: (v) {
                      final digits = _toEnglishDigits(v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                      if (digits.length < 10 || digits.length > 14) {
                        return 'يرجى إدخال رقم موبايل صحيح (11 رقم)';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  // 4. Qualification Dropdown
                  DropdownButtonFormField<String>(
                    initialValue: _selectedQualification,
                    decoration: const InputDecoration(
                      labelText: 'المؤهل / التخصص *',
                      prefixIcon: Icon(Icons.school_outlined),
                    ),
                    items: _qualificationOptions
                        .map((q) => DropdownMenuItem(
                              value: q,
                              child: Text(q, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold)),
                            ))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedQualification = val);
                    },
                  ),
                  if (_selectedQualification == 'أخرى') ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _customQualificationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اكتب المؤهل أو التخصص *',
                        prefixIcon: Icon(Icons.edit_note_rounded),
                      ),
                      validator: (v) => _selectedQualification == 'أخرى' && (v == null || v.trim().isEmpty)
                          ? 'يرجى كتابة المؤهل'
                          : null,
                    ),
                  ],
                  const SizedBox(height: 14),

                  // 5. Residence Area
                  TextFormField(
                    controller: _areaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'منطقة السكن / المحافظة *',
                      hintText: 'مثال: مدينة نصر - المعادي - فيصل - الجيزة',
                      prefixIcon: Icon(Icons.location_city_rounded),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'يرجى إدخال منطقة السكن' : null,
                  ),
                  const SizedBox(height: 14),

                  // 6. Detailed Address (Optional)
                  TextFormField(
                    controller: _addressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'العنوان التفصيلي (اختياري)',
                      hintText: 'الشارع / أقرب معلم',
                      prefixIcon: Icon(Icons.home_outlined),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 7. Shift Preference
                  const Text(
                    'نظام الورديات المفضل *',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.primary),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildShiftChip('both', 'الاثنين (12 و 24 ساعة)'),
                      _buildShiftChip('hours12', '12 ساعة فقط'),
                      _buildShiftChip('hours24', '24 ساعة (إقامة)'),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 8. Weight & Height (Optional)
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _heightCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'الطول (سم) اختياري',
                            hintText: '170',
                            prefixIcon: Icon(Icons.height_rounded, size: 18),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _weightCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'الوزن (كجم) اختياري',
                            hintText: '75',
                            prefixIcon: Icon(Icons.monitor_weight_outlined, size: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 9. Experience / Notes (Optional)
                  TextFormField(
                    controller: _notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'سنوات الخبرة أو الحالات التي عملت بها (اختياري)',
                      hintText: 'مثال: خبرة 3 سنوات رعاية مركزة وحالات ما بعد العمليات',
                      prefixIcon: Icon(Icons.workspace_premium_outlined),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 10. Account Password
                  const Divider(),
                  const SizedBox(height: 8),
                  const Text(
                    'كلمة مرور حسابك في التطبيق',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.primary),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _passwordCtrl,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'اختر كلمة مرور لحسابك (4 أرقام أو أكثر) *',
                      hintText: 'مثال: 123456',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                    validator: (v) {
                      final pass = _toEnglishDigits(v ?? '').trim();
                      if (pass.length < 4) return 'يرجى اختيار كلمة مرور من 4 أرقام أو أحرف على الأقل';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  // Notice: Daily price is set by management only
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF15803D)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'يتم تحديد قيمة اليومية بالاتفاق مع الإدارة حسب كل حالة ومؤهلك العلمي. وبمجرد التسجيل سيظهر لك كودك فوراً.',
                            style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: Color(0xFF166534), height: 1.4, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Submit Button
                  ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _handleSubmit,
                    icon: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.how_to_reg_rounded, size: 22),
                    label: Text(
                      _isSubmitting ? 'جاري الفحص وتوليد الكود...' : 'إتمام التسجيل والحصول على كودي الآن ✨',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F766E),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white70, size: 18),
          label: const Text(
            'لدي كود بالفعل — العودة لتسجيل الدخول',
            style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildShiftChip(String value, String label) {
    final selected = _shiftPreference == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: selected ? FontWeight.bold : FontWeight.bold,
          color: selected ? Colors.white : AppTheme.primary,
        ),
      ),
      selected: selected,
      selectedColor: const Color(0xFF0F766E),
      backgroundColor: Colors.grey.shade100,
      onSelected: (_) => setState(() => _shiftPreference = value),
    );
  }

  Widget _buildSuccessView() {
    final res = _successResult!;
    final isInstalled = PwaInstallService.isStandalone();

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF86EFAC), width: 2),
                ),
                child: const Icon(Icons.check_circle_rounded, color: Color(0xFF15803D), size: 52),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'مبروك! تم تسجيلك وتكويدك بنجاح 🎉',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'مرحباً بك د/ ${res.caregiver?.name ?? ''} في عائلة إيليت جراند.\nتم حفظ ملفك وتفعيل حسابك فوراً، وهذه بيانات دخولك الرسمية:',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Color(0xFF1E293B), height: 1.5, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 18),

            // Credentials Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF0A2540),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Text(
                    'كود مقدم الخدمة (اسم المستخدم)',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFFE2E8F0), fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    res.username ?? '',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.accentBright,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const Divider(color: Colors.white24, height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'كلمة المرور: ',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 13, color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      SelectableText(
                        res.password ?? '',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _copyCredentials,
                    icon: const Icon(Icons.copy_rounded, size: 16, color: AppTheme.accentBright),
                    label: const Text(
                      'نسخ كود الدخول وكلمة المرور 📋',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppTheme.accentBright),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // App Install Prompt Card
            if (!isInstalled) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFEFF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF67E8F9)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.install_mobile_rounded, color: Color(0xFF0E7490), size: 22),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'هل ترغب في تحميل التطبيق على موبايلك؟ 📲',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF155E75),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'ثبّت تطبيق إيليت جراند الآن ليظهر كأيقونة على شاشة هاتفك وتتابع فرص الحالات الجديدة وحساباتك بسهولة في أي وقت.',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFF164E63), height: 1.5, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () => PwaInstallService.handleInstallClick(context),
                      icon: const Icon(Icons.download_for_offline_rounded, size: 20),
                      label: const Text(
                        'نعم، ثبّت التطبيق على موبايلي الآن 📲',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0E7490),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Enter Account Now Button
            ElevatedButton.icon(
              onPressed: _goToLoginWithCredentials,
              icon: const Icon(Icons.login_rounded, size: 20),
              label: const Text(
                'الدخول إلى حسابي ومشاهدة الفرص الآن 🚀',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () => LocationService.openMapUrl('https://mmhwahdan-ui.github.io/elite-grand/tutorial.html'),
              icon: const Icon(Icons.play_circle_fill_rounded, color: Color(0xFFD97706), size: 18),
              label: const Text(
                'مشاهدة فيديو شرح استخدام التطبيق 🎥',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Color(0xFFD97706), fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
