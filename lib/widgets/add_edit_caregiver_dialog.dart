import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/caregiver_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

class AddEditCaregiverDialog extends StatefulWidget {
  final CaregiverModel? caregiver;
  final String? initialName;
  final String? initialClientName;

  const AddEditCaregiverDialog({
    super.key,
    this.caregiver,
    this.initialName,
    this.initialClientName,
  });

  @override
  State<AddEditCaregiverDialog> createState() => _AddEditCaregiverDialogState();
}

class _AddEditCaregiverDialogState extends State<AddEditCaregiverDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _codeController;
  late TextEditingController _nameController;
  late TextEditingController _nationalIdController;
  late TextEditingController _phoneController;
  late TextEditingController _qualificationController;
  late TextEditingController _educationLevelController;
  late TextEditingController _workSystemController;
  late TextEditingController _ageController;
  late TextEditingController _recommendationNoteController;
  late TextEditingController _notRecommendedReasonController;
  late TextEditingController _addressController;
  late TextEditingController _residenceAreaController;
  late TextEditingController _weightController;
  late TextEditingController _heightController;
  late TextEditingController _priceController;
  late TextEditingController _blockReasonController;
  late TextEditingController _currentClientController;
  late TextEditingController _newPastClientController;
  late TextEditingController _notesController;
  late TextEditingController _loginUsernameController;
  late TextEditingController _loginPasswordController;

  String _shiftPreference = 'both';
  String _gender = 'female';
  bool _acceptsQuickVisits = false; // 'hours12', 'hours24', 'both'
  double _rating = 5.0;
  bool _isBlocked = false;
  bool _isBlockedOffice = false;
  bool _isRecommended = false;
  bool _isNotRecommended = false;
  bool? _offersAccessOverride;
  bool _isSmoker = false;
  bool _hasWorkedWithUs = false;
  bool _isCurrentlyWorking = false;
  bool _enableLoginAccount = false;
  bool _sendSmsOnSave = true;
  List<String> _pastClients = [];

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.caregiver;
    final provider = Provider.of<AppProvider>(context, listen: false);

    _codeController = TextEditingController(
      text: (c != null && c.code.isNotEmpty) ? c.code : provider.generateNextCaregiverCode(),
    );
    _nameController = TextEditingController(text: c?.name ?? (widget.initialName?.trim() ?? ''));
    _nationalIdController = TextEditingController(text: c?.nationalId ?? '');
    _phoneController = TextEditingController(text: c?.phone ?? '');
    _qualificationController = TextEditingController(text: c?.qualification ?? 'بكالوريوس تمريض');
    _educationLevelController = TextEditingController(text: c?.educationLevel ?? '');
    _workSystemController = TextEditingController(text: c?.workSystem ?? '');
    _ageController = TextEditingController(
      text: c?.effectiveAge != null ? '${c!.effectiveAge}' : '',
    );
    _recommendationNoteController = TextEditingController(text: c?.recommendationNote ?? '');
    _notRecommendedReasonController = TextEditingController(text: c?.notRecommendedReason ?? '');
    _addressController = TextEditingController(text: c?.address ?? '');
    _residenceAreaController = TextEditingController(text: c?.residenceArea ?? '');
    _weightController = TextEditingController(text: c?.weight != null ? c!.weight!.toStringAsFixed(0) : '');
    _heightController = TextEditingController(text: c?.height != null ? c!.height!.toStringAsFixed(0) : '');
    _priceController = TextEditingController(
      text: (c != null && c.dailyPrice > 0) ? c.dailyPrice.toStringAsFixed(0) : '400',
    );
    _blockReasonController = TextEditingController(text: c?.blockReason ?? '');
    _currentClientController = TextEditingController(
      text: c?.currentClientName ??
          (c != null
              ? (provider.getCaregiverCurrentCase(c.name) ?? '')
              : (widget.initialClientName?.trim() ?? '')),
    );
    _newPastClientController = TextEditingController();
    _notesController = TextEditingController(text: c?.notes ?? '');
    _enableLoginAccount = c?.hasLoginAccount ?? false;
    _loginUsernameController = TextEditingController(
      text: c?.loginUsername?.isNotEmpty == true
          ? c!.loginUsername!.toUpperCase()
          : (c != null && c.code.isNotEmpty ? c.code.toUpperCase() : _codeController.text.trim().toUpperCase()),
    );
    _loginPasswordController = TextEditingController(
      text: c?.loginPassword ?? '123456',
    );

    if (c != null) {
      _shiftPreference = c.shiftPreference;
      _gender = c.effectiveGender;
      _acceptsQuickVisits = c.effectiveAcceptsQuickVisits;
      _rating = c.rating;
      _isBlocked = c.isBlocked;
      _isBlockedOffice = c.isBlockedOffice;
      _isRecommended = c.isRecommended;
      _isNotRecommended = c.isNotRecommended;
      _offersAccessOverride = c.offersAccessOverride;
      _isSmoker = c.isSmoker;
      _hasWorkedWithUs = c.hasWorkedWithUs || provider.getCaregiverPastClients(c.name).isNotEmpty;
      _isCurrentlyWorking = c.isCurrentlyWorking || provider.getCaregiverCurrentCase(c.name) != null;
      _pastClients = List<String>.from(provider.getCaregiverPastClients(c.name));
      if (_pastClients.isEmpty) {
        _pastClients = List<String>.from(c.pastClients);
      }
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _nationalIdController.dispose();
    _phoneController.dispose();
    _qualificationController.dispose();
    _educationLevelController.dispose();
    _workSystemController.dispose();
    _ageController.dispose();
    _recommendationNoteController.dispose();
    _notRecommendedReasonController.dispose();
    _addressController.dispose();
    _residenceAreaController.dispose();
    _weightController.dispose();
    _heightController.dispose();
    _priceController.dispose();
    _blockReasonController.dispose();
    _currentClientController.dispose();
    _newPastClientController.dispose();
    _notesController.dispose();
    _loginUsernameController.dispose();
    _loginPasswordController.dispose();
    super.dispose();
  }

  void _addPastClient() {
    final name = _newPastClientController.text.trim();
    if (name.isNotEmpty && !_pastClients.contains(name)) {
      setState(() {
        _pastClients.add(name);
        _hasWorkedWithUs = true;
        _newPastClientController.clear();
      });
    }
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    if (_isBlocked && _blockReasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى توضيح نوع المشكلة وسبب الحظر', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    final provider = context.read<AppProvider>();

    try {
      final code = _codeController.text.trim().toUpperCase();
      final name = _nameController.text.trim();

      // منع تكرار الكود بين اثنين من مقدمي الخدمة
      if (code.isNotEmpty) {
        final duplicateCodeCg = provider.caregivers.where((cg) {
          if (widget.caregiver != null && cg.id == widget.caregiver!.id) return false;
          return cg.code.trim().toUpperCase() == code;
        }).firstOrNull;
        if (duplicateCodeCg != null) {
          if (mounted) {
            setState(() => _isSaving = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'الكود ($code) مستخدم بالفعل لمقدم الخدمة: ${duplicateCodeCg.name}. يرجى اختيار كود آخر غير مكرر.',
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                ),
                backgroundColor: Colors.redAccent,
              ),
            );
          }
          return;
        }
      }
      final nationalId = _nationalIdController.text.trim();
      final phone = CaregiverModel.normalizeEgyptianPhone(_phoneController.text.trim());
      final qualification = _qualificationController.text.trim();
      final educationLevel = _educationLevelController.text.trim();
      final workSystem = _workSystemController.text.trim();
      final age = int.tryParse(_ageController.text.trim()) ??
          CaregiverModel.extractAgeFromNationalId(nationalId);
      final recommendationNote = _recommendationNoteController.text.trim();
    final notRecommendedReason = _notRecommendedReasonController.text.trim();
      final address = _addressController.text.trim();
      final residenceArea = _residenceAreaController.text.trim();
      final weight = double.tryParse(_weightController.text.trim());
      final height = double.tryParse(_heightController.text.trim());
      final dailyPrice = double.tryParse(_priceController.text.trim()) ?? 0.0;
      final blockReason = _isBlocked ? _blockReasonController.text.trim() : null;
      final currentClientName = _isCurrentlyWorking ? _currentClientController.text.trim() : null;
      final notes = _notesController.text.trim();

      // 🚨 إنذار الحماية التلقائي ضد البلوك العام والمكاتب المحظورة بالرقم القومي أو الموبايل
      if (!_isBlocked) {
        final blockedHit = provider.findBlockedCaregiverOrOffice(
          phone: phone,
          nationalId: nationalId,
          excludeId: widget.caregiver?.id,
        );
        if (blockedHit != null && mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (c) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                title: Row(
                  children: [
                    const Icon(Icons.gpp_bad_rounded, color: Color(0xFFDC2626), size: 28),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        blockedHit.isBlockedOffice
                            ? '🚨 تحذير: الرقم مسجل في «المكاتب المحظورة»!'
                            : '🚨 تحذير: هذا الشخص موجود في «البلوك العام»!',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.w900, color: Color(0xFF991B1B)),
                      ),
                    ),
                  ],
                ),
                content: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('الاسم في البلوك: ${blockedHit.name}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF7F1D1D))),
                      if (blockedHit.phone.isNotEmpty)
                        Text('الهاتف: ${blockedHit.phone}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                      if (blockedHit.nationalId.isNotEmpty)
                        Text('الرقم القومي: ${blockedHit.nationalId}', style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text(
                        'سبب الحظر / التهمة: ${blockedHit.blockReason ?? "محظور في القائمة السوداء"}',
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFFDC2626)),
                      ),
                    ],
                  ),
                ),
                actions: [
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('إلغاء الحفظ (حماية المكتب)', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('تجاهل والمتابعة على مسؤوليتي', style: TextStyle(fontFamily: 'Cairo', color: Colors.blueGrey, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          );
          if (proceed != true) {
            if (mounted) setState(() => _isSaving = false);
            return;
          }
        }
      }

      if (widget.caregiver == null) {
        // Check if caregiver with same name already exists (e.g. was auto-created during service start)
        final existingCg = provider.caregivers.where((cg) => provider.isNurseNameMatch(cg.name, name)).firstOrNull;
        if (existingCg != null) {
          var updated = existingCg.copyWith(
            code: code.isNotEmpty ? code : existingCg.code,
            name: name,
            nationalId: nationalId,
            phone: phone,
            qualification: qualification,
            educationLevel: educationLevel,
            workSystem: workSystem,
            age: age,
            address: address,
            residenceArea: residenceArea,
            weight: weight,
            height: height,
            shiftPreference: _shiftPreference,
            gender: _gender,
            acceptsQuickVisits: _acceptsQuickVisits,
            dailyPrice: dailyPrice,
            rating: _rating,
            isRecommended: _isRecommended && !_isNotRecommended,
            recommendationNote: recommendationNote.isNotEmpty ? recommendationNote : existingCg.recommendationNote,
            isNotRecommended: _isNotRecommended,
            notRecommendedReason: _isNotRecommended ? (notRecommendedReason.isNotEmpty ? notRecommendedReason : existingCg.notRecommendedReason) : null,
            clearNotRecommendedReason: !_isNotRecommended,
            offersAccessOverride: _offersAccessOverride,
            clearOffersAccessOverride: _offersAccessOverride == null,
            isSmoker: _isSmoker,
            isBlocked: _isBlocked,
            isBlockedOffice: _isBlockedOffice,
            blockReason: blockReason,
            hasWorkedWithUs: _hasWorkedWithUs || _pastClients.isNotEmpty || existingCg.hasWorkedWithUs,
            pastClients: _pastClients.isNotEmpty ? _pastClients : existingCg.pastClients,
            isCurrentlyWorking: _isCurrentlyWorking || existingCg.isCurrentlyWorking,
            currentClientName: (currentClientName?.isNotEmpty ?? false) ? currentClientName : existingCg.currentClientName,
            notes: notes.isNotEmpty ? notes : existingCg.notes,
            hasLoginAccount: _enableLoginAccount,
            loginUsername: _enableLoginAccount ? _loginUsernameController.text.trim() : existingCg.loginUsername,
            loginPassword: _enableLoginAccount ? _loginPasswordController.text.trim() : existingCg.loginPassword,
            updatedAt: DateTime.now(),
          );
          await provider.updateCaregiver(updated);
          if (_enableLoginAccount) {
            await provider.createOrUpdateNurseAccount(
              caregiver: updated,
              username: _loginUsernameController.text.trim(),
              password: _loginPasswordController.text.trim(),
              sendSms: _sendSmsOnSave,
            );
          }
        } else {
          // Add new
          var newCaregiver = CaregiverModel(
            id: 'cg_${DateTime.now().millisecondsSinceEpoch}',
            code: code,
            name: name,
            nationalId: nationalId,
            phone: phone,
            qualification: qualification,
            educationLevel: educationLevel,
            workSystem: workSystem,
            age: age,
            address: address,
            residenceArea: residenceArea,
            weight: weight,
            height: height,
            shiftPreference: _shiftPreference,
            gender: _gender,
            acceptsQuickVisits: _acceptsQuickVisits,
            dailyPrice: dailyPrice,
            rating: _rating,
            isRecommended: _isRecommended && !_isNotRecommended,
            recommendationNote: recommendationNote.isNotEmpty ? recommendationNote : null,
            isNotRecommended: _isNotRecommended,
            notRecommendedReason: _isNotRecommended && notRecommendedReason.isNotEmpty ? notRecommendedReason : null,
            offersAccessOverride: _offersAccessOverride,
            isSmoker: _isSmoker,
            isBlocked: _isBlocked,
            isBlockedOffice: _isBlockedOffice,
            blockReason: blockReason,
            hasWorkedWithUs: _hasWorkedWithUs || _pastClients.isNotEmpty,
            pastClients: _pastClients,
            isCurrentlyWorking: _isCurrentlyWorking,
            currentClientName: currentClientName,
            notes: notes.isNotEmpty ? notes : null,
            createdBy: provider.currentUser?.username ?? 'shimaa',
            hasLoginAccount: _enableLoginAccount,
            loginUsername: _enableLoginAccount ? _loginUsernameController.text.trim() : null,
            loginPassword: _enableLoginAccount ? _loginPasswordController.text.trim() : null,
          );
          await provider.addCaregiver(newCaregiver);
          if (_enableLoginAccount) {
            await provider.createOrUpdateNurseAccount(
              caregiver: newCaregiver,
              username: _loginUsernameController.text.trim(),
              password: _loginPasswordController.text.trim(),
              sendSms: _sendSmsOnSave,
            );
          }
        }
      } else {
        // Update existing
        var updated = widget.caregiver!.copyWith(
          code: code,
          name: name,
          nationalId: nationalId,
          phone: phone,
          qualification: qualification,
          educationLevel: educationLevel,
          workSystem: workSystem,
          age: age,
          address: address,
          residenceArea: residenceArea,
          weight: weight,
          height: height,
          shiftPreference: _shiftPreference,
          gender: _gender,
          acceptsQuickVisits: _acceptsQuickVisits,
          dailyPrice: dailyPrice,
          rating: _rating,
          isRecommended: _isRecommended && !_isNotRecommended,
          recommendationNote: recommendationNote.isNotEmpty ? recommendationNote : null,
          isNotRecommended: _isNotRecommended,
          notRecommendedReason: _isNotRecommended && notRecommendedReason.isNotEmpty ? notRecommendedReason : null,
          clearNotRecommendedReason: !_isNotRecommended,
          offersAccessOverride: _offersAccessOverride,
          clearOffersAccessOverride: _offersAccessOverride == null,
          isSmoker: _isSmoker,
          isBlocked: _isBlocked,
          isBlockedOffice: _isBlockedOffice,
          blockReason: blockReason,
          hasWorkedWithUs: _hasWorkedWithUs || _pastClients.isNotEmpty,
          pastClients: _pastClients,
          isCurrentlyWorking: _isCurrentlyWorking,
          currentClientName: currentClientName,
          notes: notes.isNotEmpty ? notes : null,
          hasLoginAccount: _enableLoginAccount,
          loginUsername: _enableLoginAccount ? _loginUsernameController.text.trim() : null,
          loginPassword: _enableLoginAccount ? _loginPasswordController.text.trim() : null,
        );
        await provider.updateCaregiver(updated);
        if (_enableLoginAccount) {
          await provider.createOrUpdateNurseAccount(
            caregiver: updated,
            username: _loginUsernameController.text.trim(),
            password: _loginPasswordController.text.trim(),
            sendSms: _sendSmsOnSave,
          );
        } else if (widget.caregiver!.hasLoginAccount) {
          await provider.deleteNurseAccount(updated.id);
        }
      }

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.caregiver == null
                  ? 'تمت إضافة مقدم الخدمة بنجاح إلى قاعدة البيانات'
                  : 'تم تحديث بيانات مقدم الخدمة بنجاح',
              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            backgroundColor: AppTheme.accent,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('حدث خطأ أثناء الحفظ: $e', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.caregiver != null;
    final provider = context.watch<AppProvider>();
    final activeClientList = provider.activeClients;
    final isNarrow = MediaQuery.of(context).size.width < 560;

    Widget responsivePair(Widget first, Widget second, {int firstFlex = 1, int secondFlex = 1}) {
      if (isNarrow) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 12), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: firstFlex, child: first),
          const SizedBox(width: 12),
          Expanded(flex: secondFlex, child: second),
        ],
      );
    }

    return Dialog(
      insetPadding: EdgeInsets.symmetric(horizontal: isNarrow ? 10 : 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        width: 720,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        padding: EdgeInsets.all(isNarrow ? 14 : 24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.badge_rounded,
                      color: AppTheme.primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEdit ? 'تعديل بيانات مقدم الخدمة' : 'إضافة مقدم خدمة جديد لقاعدة البيانات',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Cairo',
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        Text(
                          isEdit
                              ? 'تعديل السجل الكامل للكوادر التمريضية والطبية'
                              : 'تسجيل بيانات التمريض والمواصفات ونظام العمل والأسعار',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Colors.grey),
                  ),
                ],
              ),
              const Divider(height: 24),

              // Form Scrollable Body
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Code & Name Row
                      responsivePair(
                        TextFormField(
                          controller: _codeController,
                          decoration: InputDecoration(
                            labelText: 'كود مقدم الخدمة *',
                            prefixIcon: const Icon(Icons.qr_code_2, color: Colors.indigo),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                          ),
                          validator: (val) => val == null || val.trim().isEmpty ? 'الكود مطلوب' : null,
                        ),
                        TextFormField(
                          controller: _nameController,
                          decoration: InputDecoration(
                            labelText: 'الاسم الكامل لمقدم الخدمة *',
                            prefixIcon: const Icon(Icons.person, color: AppTheme.primary),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                          ),
                          validator: (val) => val == null || val.trim().isEmpty ? 'يرجى كتابة الاسم' : null,
                        ),
                        firstFlex: 1,
                        secondFlex: 2,
                      ),
                      const SizedBox(height: 14),

                      // 2. National ID & Phone (with live Auto-Age & Blacklist Check!)
                      Builder(
                        builder: (ctx) {
                          final liveProvider = ctx.read<AppProvider>();
                          final liveBlock = !_isBlocked
                              ? liveProvider.findBlockedCaregiverOrOffice(
                                  phone: _phoneController.text,
                                  nationalId: _nationalIdController.text,
                                  excludeId: widget.caregiver?.id,
                                )
                              : null;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              responsivePair(
                                TextFormField(
                                  controller: _nationalIdController,
                                  keyboardType: TextInputType.number,
                                  maxLength: 14,
                                  onChanged: (v) {
                                    final autoAge = CaregiverModel.extractAgeFromNationalId(v);
                                    if (autoAge != null && _ageController.text.trim().isEmpty) {
                                      _ageController.text = '$autoAge';
                                    }
                                    setState(() {});
                                  },
                                  decoration: InputDecoration(
                                    labelText: 'الرقم القومي (14 رقم — يحسب السن تلقائياً)',
                                    prefixIcon: const Icon(Icons.credit_card, color: Colors.teal),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                    filled: true,
                                    fillColor: Colors.grey.shade50,
                                    counterText: '',
                                  ),
                                ),
                                TextFormField(
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    labelText: 'رقم التليفون للتواصل *',
                                    prefixIcon: const Icon(Icons.phone, color: Colors.green),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                    filled: true,
                                    fillColor: Colors.grey.shade50,
                                  ),
                                  validator: (val) => val == null || val.trim().isEmpty ? 'رقم التليفون مطلوب' : null,
                                ),
                              ),
                              if (liveBlock != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFEF4444), width: 1.5),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.gpp_bad_rounded, color: Color(0xFFDC2626), size: 22),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '🚨 إنذار بلوك فوري: الرقم يطابق "${liveBlock.name}" (${liveBlock.blockReason ?? "محظور"})',
                                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF991B1B)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 14),

                      // 2b. Age, Education & Work System
                      responsivePair(
                        TextFormField(
                          controller: _ageController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'السن (سنة)',
                            prefixIcon: const Icon(Icons.cake_outlined, color: Colors.deepPurple),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            helperText: 'يُحسب تلقائياً من الرقم القومي',
                          ),
                        ),
                        TextFormField(
                          controller: _educationLevelController,
                          decoration: InputDecoration(
                            labelText: 'مستوى التعليم',
                            prefixIcon: const Icon(Icons.menu_book_rounded, color: Colors.indigo),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            helperText: 'مثال: متعلمة / دبلوم / كلية تمريض',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _workSystemController,
                        decoration: InputDecoration(
                          labelText: 'نظام الشغل المفضل (شفتات / إقامة / سد إجازة / روستر)',
                          prefixIcon: const Icon(Icons.work_outline_rounded, color: Colors.teal),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: Colors.grey.shade50,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: _isNotRecommended
                              ? const Color(0xFFFEF2F2)
                              : (_isRecommended ? const Color(0xFFFFFBEB) : Colors.grey.shade50),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isNotRecommended
                                ? const Color(0xFFEF4444)
                                : (_isRecommended ? const Color(0xFFF59E0B) : Colors.grey.shade300),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'تصنيف التقييم والترشيح (متاح لـ أ/ شيماء والإدارة):',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ChoiceChip(
                                  label: const Text('مقدم خدمة جديد', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                  selected: !_isRecommended && !_isNotRecommended,
                                  selectedColor: const Color(0xFF0284C7),
                                  labelStyle: TextStyle(color: (!_isRecommended && !_isNotRecommended) ? Colors.white : Colors.grey.shade800),
                                  onSelected: (_) => setState(() {
                                    _isRecommended = false;
                                    _isNotRecommended = false;
                                  }),
                                ),
                                ChoiceChip(
                                  label: const Text('⭐ مرشح وموثوق', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                  selected: _isRecommended && !_isNotRecommended,
                                  selectedColor: const Color(0xFFD97706),
                                  labelStyle: TextStyle(color: (_isRecommended && !_isNotRecommended) ? Colors.white : Colors.grey.shade800),
                                  onSelected: (_) => setState(() {
                                    _isRecommended = true;
                                    _isNotRecommended = false;
                                  }),
                                ),
                                ChoiceChip(
                                  label: const Text('⚠️ غير مرشح', style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, fontWeight: FontWeight.bold)),
                                  selected: _isNotRecommended,
                                  selectedColor: const Color(0xFFDC2626),
                                  labelStyle: TextStyle(color: _isNotRecommended ? Colors.white : Colors.grey.shade800),
                                  onSelected: (_) => setState(() {
                                    _isRecommended = false;
                                    _isNotRecommended = true;
                                  }),
                                ),
                              ],
                            ),
                            if (_isRecommended && !_isNotRecommended)
                              Padding(
                                padding: const EdgeInsets.only(top: 8, bottom: 4),
                                child: TextFormField(
                                  controller: _recommendationNoteController,
                                  decoration: InputDecoration(
                                    labelText: 'سبب الترشيح / تقييم الإدارة',
                                    hintText: 'مثال: كويسة - مش خاينة - بتشيل دروبات',
                                    isDense: true,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                ),
                              ),
                            if (_isNotRecommended)
                              Padding(
                                padding: const EdgeInsets.only(top: 8, bottom: 4),
                                child: TextFormField(
                                  controller: _notRecommendedReasonController,
                                  decoration: InputDecoration(
                                    labelText: 'سبب عدم الترشيح (إدخال أ/ شيماء أو الإدارة)',
                                    hintText: 'مثال: غير ملتزم بالمواعيد / ملاحظة تعامل...',
                                    isDense: true,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                    filled: true,
                                    fillColor: Colors.white,
                                  ),
                                ),
                              ),
                            const Divider(height: 12),
                            Row(
                              children: [
                                const Text('الفرص الجديدة:', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w900)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      ChoiceChip(
                                        label: const Text('مفتوح للفرص (يُحجب فقط عند التسكين)', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                        selected: _offersAccessOverride == null,
                                        selectedColor: const Color(0xFF0F766E),
                                        labelStyle: TextStyle(color: _offersAccessOverride == null ? Colors.white : Colors.grey.shade800),
                                        onSelected: (_) => setState(() => _offersAccessOverride = null),
                                      ),
                                      ChoiceChip(
                                        label: const Text('حجب الفرص يدوياً', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                        selected: _offersAccessOverride == false,
                                        selectedColor: const Color(0xFFB91C1C),
                                        labelStyle: TextStyle(color: _offersAccessOverride == false ? Colors.white : Colors.grey.shade800),
                                        onSelected: (_) => setState(() => _offersAccessOverride = false),
                                      ),
                                      ChoiceChip(
                                        label: const Text('فتح دائم حتى مع التسكين', style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.bold)),
                                        selected: _offersAccessOverride == true,
                                        selectedColor: const Color(0xFF15803D),
                                        labelStyle: TextStyle(color: _offersAccessOverride == true ? Colors.white : Colors.grey.shade800),
                                        onSelected: (_) => setState(() => _offersAccessOverride = true),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text('🚬 مدخن / مدخنة', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900)),
                              subtitle: const Text('لتسهيل الفلترة والبحث عن غير المدخنين للحالات الحساسة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                              value: _isSmoker,
                              activeThumbColor: const Color(0xFFDC2626),
                              onChanged: (v) => setState(() => _isSmoker = v),
                            ),
                            const Divider(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text('⚡ يقبل زيارات سريعة', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900)),
                              subtitle: const Text('كانيولا، حقن، غيار جروح، متابعة منزلية سريعة', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                              value: _acceptsQuickVisits,
                              activeThumbColor: const Color(0xFF0284C7),
                              onChanged: (v) => setState(() => _acceptsQuickVisits = v),
                            ),
                            const Divider(height: 8),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  const Text('النوع:', style: TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w900)),
                                  const SizedBox(width: 12),
                                  ChoiceChip(
                                    label: const Text('بنات (أنثى)', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                    selected: _gender == 'female',
                                    selectedColor: const Color(0xFFDB2777),
                                    labelStyle: TextStyle(color: _gender == 'female' ? Colors.white : Colors.grey.shade800),
                                    onSelected: (_) => setState(() => _gender = 'female'),
                                  ),
                                  const SizedBox(width: 8),
                                  ChoiceChip(
                                    label: const Text('ولاد (ذكر)', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                    selected: _gender == 'male',
                                    selectedColor: const Color(0xFF1D4ED8),
                                    labelStyle: TextStyle(color: _gender == 'male' ? Colors.white : Colors.grey.shade800),
                                    onSelected: (_) => setState(() => _gender = 'male'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 3. Qualification & Residence Area
                      responsivePair(
                        TextFormField(
                          controller: _qualificationController,
                          decoration: InputDecoration(
                            labelText: 'المؤهل العلمي / التخصص',
                            prefixIcon: const Icon(Icons.school, color: Colors.blueAccent),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            helperText: 'مثال: بكالوريوس تمريض / معهد تمريض / رعاية مسنين',
                          ),
                        ),
                        TextFormField(
                          controller: _residenceAreaController,
                          decoration: InputDecoration(
                            labelText: 'مكان السكن / المنطقة والمحافظة',
                            prefixIcon: const Icon(Icons.location_city, color: Colors.orange),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            helperText: 'مثال: مدينة نصر، فيصل، إمبابة، شبرا...',
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 4. Detailed Address
                      TextFormField(
                        controller: _addressController,
                        decoration: InputDecoration(
                          labelText: 'العنوان بالتفصيل',
                          prefixIcon: const Icon(Icons.home_outlined, color: Colors.purple),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: Colors.grey.shade50,
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 5. Physical Specs: Weight & Height
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.accessibility_new, color: Colors.blueGrey, size: 20),
                                SizedBox(width: 8),
                                Text(
                                  'المواصفات البدنية والجسدية (الوزن والطول):',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _weightController,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: 'الوزن (كجم)',
                                      suffixText: 'كجم',
                                      prefixIcon: const Icon(Icons.monitor_weight_outlined),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      filled: true,
                                      fillColor: Colors.white,
                                    ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _heightController,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: 'الطول (سم)',
                                      suffixText: 'سم',
                                      prefixIcon: const Icon(Icons.height_outlined),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      filled: true,
                                      fillColor: Colors.white,
                                    ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 6. Shift Preference & Daily Price
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.teal.shade50.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.teal.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.schedule, color: Colors.teal, size: 20),
                                SizedBox(width: 8),
                                Text(
                                  'نظام العمل واليومية المعتمدة:',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13, color: Colors.teal),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                // Shift Preference
                                Expanded(
                                  flex: 3,
                                  child: DropdownButtonFormField<String>(
                                    value: _shiftPreference,
                                    decoration: InputDecoration(
                                      labelText: 'بيشتغل 12 ساعة ولا 24 ساعة؟',
                                      prefixIcon: const Icon(Icons.timelapse, color: Colors.teal),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      filled: true,
                                      fillColor: Colors.white,
                                    ),
                                    items: const [
                                      DropdownMenuItem(value: 'hours12', child: Text('12 ساعة فقط')),
                                      DropdownMenuItem(value: 'hours24', child: Text('24 ساعة (إقامة)')),
                                      DropdownMenuItem(value: 'both', child: Text('متاح للاثنين (12 و 24 ساعة)')),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) setState(() => _shiftPreference = val);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                // Daily Price
                                Expanded(
                                  flex: 2,
                                  child: TextFormField(
                                    controller: _priceController,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: 'سعره اليومي الافتراضي *',
                                      suffixText: 'ج.م',
                                      prefixIcon: const Icon(Icons.payments_outlined, color: Colors.teal),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      filled: true,
                                      fillColor: Colors.white,
                                    ),
                                    validator: (val) => val == null || val.trim().isEmpty ? 'السعر مطلوب' : null,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 7. Rating (التقييم من 1 إلى 5 نجوم)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.amber.shade300),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.star, color: Colors.amber, size: 24),
                            const SizedBox(width: 10),
                            const Text(
                              'تقييم مقدم الخدمة:',
                              style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
                            ),
                            const Spacer(),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List.generate(5, (index) {
                                final starValue = index + 1.0;
                                return IconButton(
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                  icon: Icon(
                                    _rating >= starValue ? Icons.star : Icons.star_border,
                                    color: Colors.amber.shade700,
                                    size: 26,
                                  ),
                                  onPressed: () {
                                    setState(() => _rating = starValue);
                                  },
                                );
                              }),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '(${_rating.toStringAsFixed(0)} / 5)',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', color: Colors.amber),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 8. Currently Working Status (ولما يكون شغال معانا الآن تظهر بجوار اسمه اسم الحالة)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _isCurrentlyWorking ? Colors.green.shade50 : Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _isCurrentlyWorking ? Colors.green.shade400 : Colors.grey.shade300,
                            width: _isCurrentlyWorking ? 1.5 : 1.0,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _isCurrentlyWorking ? Icons.check_circle : Icons.radio_button_unchecked,
                                  color: _isCurrentlyWorking ? Colors.green : Colors.grey,
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'هل يعمل معنا الآن بحالة قائمة؟',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
                                      ),
                                      Text(
                                        'تظهر شارة خضراء واسم الحالة بجوار اسمه في كل القوائم',
                                        style: TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: _isCurrentlyWorking,
                                  activeColor: Colors.green,
                                  onChanged: (val) {
                                    setState(() {
                                      _isCurrentlyWorking = val;
                                      if (!val) {
                                        _currentClientController.clear();
                                      }
                                    });
                                  },
                                ),
                              ],
                            ),
                            if (_isCurrentlyWorking) ...[
                              const SizedBox(height: 12),
                              // Fast pick from active clients or custom
                              if (activeClientList.isNotEmpty) ...[
                                const Text(
                                  'اختر الحالة النشطة التي يعمل بها حالياً:',
                                  style: TextStyle(fontSize: 11, fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: activeClientList.map((cl) {
                                    final isSelected = _currentClientController.text.trim() == cl.name.trim();
                                    return ChoiceChip(
                                      label: Text(cl.name, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                      selected: isSelected,
                                      selectedColor: Colors.green.shade100,
                                      onSelected: (selected) {
                                        setState(() {
                                          _currentClientController.text = selected ? cl.name : '';
                                        });
                                      },
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 8),
                              ],
                              TextFormField(
                                controller: _currentClientController,
                                decoration: InputDecoration(
                                  labelText: 'اسم الحالة التي يعمل فيها الآن *',
                                  prefixIcon: const Icon(Icons.person_pin, color: Colors.green),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  filled: true,
                                  fillColor: Colors.white,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 9. Worked with us before & Past Clients list
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.history, color: Colors.blue, size: 20),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'هل اشتغل مع شركتنا من قبل؟',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
                                  ),
                                ),
                                Switch(
                                  value: _hasWorkedWithUs || _pastClients.isNotEmpty,
                                  activeColor: Colors.blue,
                                  onChanged: (val) {
                                    setState(() => _hasWorkedWithUs = val);
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'أسماء العملاء الذين اشتغل معهم سابقاً:',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
                            ),
                            const SizedBox(height: 6),
                            if (_pastClients.isNotEmpty)
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: _pastClients.map((clientName) {
                                  return Chip(
                                    label: Text(clientName, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                    backgroundColor: Colors.white,
                                    deleteIcon: const Icon(Icons.close, size: 14),
                                    onDeleted: () {
                                      setState(() {
                                        _pastClients.remove(clientName);
                                        if (_pastClients.isEmpty) _hasWorkedWithUs = false;
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _newPastClientController,
                                    decoration: InputDecoration(
                                      hintText: 'إضافة اسم عميل اشتغل معه...',
                                      hintStyle: const TextStyle(fontSize: 12, fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      filled: true,
                                      fillColor: Colors.white,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    ),
                                    onFieldSubmitted: (_) => _addPastClient(),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  onPressed: _addPastClient,
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('إضافة', style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.blue,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 10. Block & Problem Details (حظره بسبب مشاكل ونوع المشكلة)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _isBlocked ? Colors.red.shade50 : Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _isBlocked ? Colors.red.shade400 : Colors.grey.shade300,
                            width: _isBlocked ? 1.5 : 1.0,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.block,
                                  color: _isBlocked ? Colors.red : Colors.grey,
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'حظر مقدم الخدمة بسبب مشاكل (Blacklist)',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13, color: Colors.red),
                                      ),
                                      Text(
                                        'يمنع إسناده للحالات ويعطي تحذيراً فورياً عند اختياره',
                                        style: TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: _isBlocked,
                                  activeColor: Colors.red,
                                  onChanged: (val) {
                                    setState(() => _isBlocked = val);
                                  },
                                ),
                              ],
                            ),
                            if (_isBlocked) ...[
                              const SizedBox(height: 12),
                              // Fast common problem chips
                              const Text(
                                'أسباب شائعة للمشكلة:',
                                style: TextStyle(fontSize: 11, fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  'ترك الوردية فجأة',
                                  'تكرار التأخير والغياب',
                                  'إهمال في الرعاية والتمريض',
                                  'شكوى وسوء معاملة مع الحالة',
                                  'خلاف مالي',
                                  'عدم التزام بمواعيد التسليم',
                                ].map((reason) {
                                  return ActionChip(
                                    label: Text(reason, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11, fontWeight: FontWeight.bold)),
                                    backgroundColor: Colors.red.shade100,
                                    onPressed: () {
                                      setState(() {
                                        if (_blockReasonController.text.trim().isEmpty) {
                                          _blockReasonController.text = reason;
                                        } else {
                                          _blockReasonController.text += ' - $reason';
                                        }
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: _blockReasonController,
                                maxLines: 2,
                                decoration: InputDecoration(
                                  labelText: 'نوع المشكلة وتفاصيل سبب الحظر *',
                                  prefixIcon: const Icon(Icons.warning_amber_rounded, color: Colors.red),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  filled: true,
                                  fillColor: Colors.white,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 10. Nurse System Login Account & SMS
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _enableLoginAccount ? Colors.teal.shade50.withOpacity(0.4) : Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _enableLoginAccount ? Colors.teal.shade400 : Colors.grey.shade300,
                            width: _enableLoginAccount ? 1.5 : 1.0,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _enableLoginAccount ? Icons.verified_user : Icons.no_accounts_outlined,
                                  color: _enableLoginAccount ? Colors.teal : Colors.grey,
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'تفعيل حساب دخول في النظام للممرض (بوابة التمريض)',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
                                      ),
                                      Text(
                                        'يسمح له بالدخول لمتابعة حالته فقط وحساباته دون رؤية أسعار وتعاملات العميل',
                                        style: TextStyle(fontSize: 11, color: Color(0xFF334155), fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: _enableLoginAccount,
                                  activeColor: Colors.teal,
                                  onChanged: (val) {
                                    setState(() {
                                      _enableLoginAccount = val;
                                      if (val) {
                                        if (_loginUsernameController.text.trim().isEmpty) {
                                          _loginUsernameController.text = _codeController.text.trim().isNotEmpty
                                              ? _codeController.text.trim().toUpperCase()
                                              : provider.generateNextCaregiverCode();
                                        }
                                        if (_loginPasswordController.text.trim().isEmpty) {
                                          _loginPasswordController.text = '123456';
                                        }
                                      }
                                    });
                                  },
                                ),
                              ],
                            ),
                            if (_enableLoginAccount) ...[
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _loginUsernameController,
                                      decoration: InputDecoration(
                                        labelText: 'كود مقدم الخدمة للدخول (Code) *',
                                        prefixIcon: const Icon(Icons.badge_outlined, color: Colors.teal),
                                        helperText: 'الدخول يتم بالكود فقط',
                                        helperStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.teal, fontWeight: FontWeight.bold),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                        filled: true,
                                        fillColor: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _loginPasswordController,
                                      decoration: InputDecoration(
                                        labelText: 'كلمة المرور (Password) *',
                                        prefixIcon: const Icon(Icons.lock_outline, color: Colors.teal),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                        filled: true,
                                        fillColor: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              CheckboxListTile(
                                value: _sendSmsOnSave,
                                onChanged: (v) => setState(() => _sendSmsOnSave = v ?? true),
                                contentPadding: EdgeInsets.zero,
                                controlAffinity: ListTileControlAffinity.leading,
                                title: const Text(
                                  'إرسال رسالة SMS للممرض ببيانات الدخول ورابط النظام فور الحفظ',
                                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 11. Additional Notes
                      TextFormField(
                        controller: _notesController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: 'ملاحظات إضافية عن مقدم الخدمة',
                          prefixIcon: const Icon(Icons.note_alt_outlined),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: Colors.grey.shade50,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const Divider(height: 24),

              // Action Buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo', color: Color(0xFF334155), fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _handleSave,
                    icon: _isSaving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.save),
                    label: Text(
                      isEdit ? 'حفظ التعديلات' : 'تسجيل وحفظ مقدم الخدمة',
                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
