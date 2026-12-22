import '../../../auth/presentation/widgets/password_form.dart';
import '../../../../core/utils/account_validation.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../providers/student_portal_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/image_upload_service.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _ageController = TextEditingController();
  String? _selectedSex;
  String? _photoUrl;
  Uint8List? _profileImageBytes;
  bool _isEditing = false;
  bool _isSaving = false;
  final _picker = ImagePicker();
  late final _imageUploadService = ImageUploadService();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  void _loadData() {
    final s = ref.read(studentPortalProvider).currentStudent;
    if (s != null) {
      _nameController.text = s.fullName;
      _phoneController.text = s.phone ?? '';
      _ageController.text = s.age?.toString() ?? '';
      _selectedSex = s.sex;
      _photoUrl = s.photoUrl;
    }
  }

  Future<void> _takeCameraPhoto() async {
    try {
      final img = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 512,
        maxHeight: 512,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (img != null) {
        final bytes = await img.readAsBytes();
        if (!mounted) return;
        if (profileImageType(bytes) == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Choose a JPEG, PNG or WebP up to 5 MB.'),
            ),
          );
          return;
        }
        setState(() => _profileImageBytes = bytes);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Camera is not available. Try the gallery instead.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final img = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (img != null) {
        final bytes = await img.readAsBytes();
        if (!mounted) return;
        if (profileImageType(bytes) == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Choose a JPEG, PNG or WebP up to 5 MB.'),
            ),
          );
          return;
        }
        setState(() => _profileImageBytes = bytes);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to open gallery. Please try again.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _showPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Change Photo',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.info.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    color: AppColors.info,
                  ),
                ),
                title: const Text('Take Photo'),
                subtitle: const Text('Uses device camera'),
                onTap: () {
                  Navigator.pop(context);
                  _takeCameraPhoto();
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.photo_library_rounded,
                    color: AppColors.success,
                  ),
                ),
                title: const Text('Choose from Gallery'),
                subtitle: const Text('Browse photo library'),
                onTap: () {
                  Navigator.pop(context);
                  _pickFromGallery();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      final p = ref.read(studentPortalProvider);
      final notifier = ref.read(studentPortalProvider.notifier);
      final studentId = p.currentStudent?.studentId;
      if (studentId == null) throw StateError('Session expired');
      String? finalPhotoUrl = _photoUrl;

      // Step 1: Upload new image if one was picked
      if (_profileImageBytes != null) {
        final uploadedUrl = await _imageUploadService.uploadImageBytes(
          imageBytes: _profileImageBytes!,
          studentId: studentId,
        );
        if (uploadedUrl == null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Image upload failed. Please try again.'),
                backgroundColor: AppColors.error,
              ),
            );
          }
          if (mounted) setState(() => _isSaving = false);
          return;
        }
        finalPhotoUrl = uploadedUrl;
        if (!mounted) return;
      }

      // Step 2: Save profile data to Firestore
      await notifier.updateStudentProfile(
        sex: _selectedSex,
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        age: _ageController.text.trim().isEmpty
            ? null
            : int.tryParse(_ageController.text.trim()),
        photoUrl: _profileImageBytes == null ? null : finalPhotoUrl,
      );

      // Step 3: Clear local state on success
      if (!mounted) return;
      _profileImageBytes = null;
      _photoUrl = finalPhotoUrl;
      setState(() {
        _isEditing = false;
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated successfully!'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Profile could not be saved. Check your connection and try again.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = ref.watch(studentPortalProvider);
    final student = provider.currentStudent;
    return Scaffold(
          backgroundColor: const Color(0xfff6f7f9),
          appBar: AppBar(
            backgroundColor: const Color(0xff0b50bf),
            foregroundColor: Colors.white,
            titleSpacing: 0,
            title: const Text(
              'Student Profile',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            actions: [
              if (!_isEditing)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () {
                    _loadData();
                    setState(() => _isEditing = true);
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit', style: TextStyle(fontSize: 14)),
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 704),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(
                    MediaQuery.sizeOf(context).width < 400 ? 12 : 20,
                  ),
                  child: AbsorbPointer(
                    absorbing: _isSaving,
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: AppTheme.whiteCard,
                            child: Column(
                              children: [
                                GestureDetector(
                                  onTap: _isEditing ? _showPicker : null,
                                  child: Container(
                                    width: 100,
                                    height: 100,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.grey.shade100,
                                      border: Border.all(
                                        color: AppColors.primary,
                                        width: 3,
                                      ),
                                    ),
                                    child: _profileImageBytes != null
                                        ? ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              50,
                                            ),
                                            child: Image.memory(
                                              _profileImageBytes!,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) =>
                                                  const Icon(
                                                    Icons.person,
                                                    size: 40,
                                                    color: Colors.grey,
                                                  ),
                                            ),
                                          )
                                        : _photoUrl != null &&
                                              _photoUrl!.isNotEmpty
                                        ? ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              50,
                                            ),
                                            child: Image.network(
                                              _photoUrl!,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) =>
                                                  const Icon(
                                                    Icons.person,
                                                    size: 40,
                                                    color: Colors.grey,
                                                  ),
                                            ),
                                          )
                                        : const Icon(
                                            Icons.person_rounded,
                                            size: 44,
                                            color: Colors.grey,
                                          ),
                                  ),
                                ),
                                if (_isEditing)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      'Tap to change photo',
                                      style: AppTextStyles.caption,
                                    ),
                                  ),
                                const SizedBox(height: 16),
                                if (!_isEditing) ...[
                                  Text(
                                    student?.fullName ?? 'Student Name',
                                    style: AppTextStyles.h2,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'ID: ${student?.studentId ?? 'N/A'}',
                                    style: AppTextStyles.bodySmall,
                                  ),
                                ],
                                if (_isEditing)
                                  TextFormField(
                                    controller: _nameController,
                                    readOnly: true,
                                    decoration: InputDecoration(
                                      labelText: 'Full Name',
                                      prefixIcon: const Icon(
                                        Icons.person_outline,
                                        color: AppColors.primary,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      filled: true,
                                      fillColor: Colors.grey.shade50,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: AppTheme.whiteCard,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Academic Information',
                                  style: AppTextStyles.h3,
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    _academicItem(
                                      'GPA',
                                      (provider.selectedGPA?.toStringAsFixed(
                                            2,
                                          ) ??
                                          'N/A'),
                                      Icons.grade_rounded,
                                      AppColors.success,
                                    ),
                                    const SizedBox(width: 10),
                                    _academicItem(
                                      'CGPA',
                                      (provider.cgpa?.toStringAsFixed(2) ??
                                          'N/A'),
                                      Icons.school_rounded,
                                      AppColors.info,
                                    ),
                                    const SizedBox(width: 10),
                                    _academicItem(
                                      'Courses',
                                      '${provider.grades.length}',
                                      Icons.book_rounded,
                                      AppColors.warning,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade50,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.calendar_today_rounded,
                                        color: AppColors.primary,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'Current Semester',
                                              style: AppTextStyles.caption,
                                            ),
                                            Text(
                                              provider
                                                      .selectedSemester
                                                      .isNotEmpty
                                                  ? provider.selectedSemester
                                                  : 'Not Selected',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: AppTheme.whiteCard,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Personal Information',
                                  style: AppTextStyles.h3,
                                ),
                                const SizedBox(height: 16),
                                if (!_isEditing) ...[
                                  _infoRow(
                                    'Phone',
                                    student?.phone ?? 'Not provided',
                                  ),
                                  _infoRow(
                                    'Age',
                                    student?.age?.toString() ?? '-',
                                  ),
                                  _infoRow(
                                    'Gender',
                                    student?.sex ?? 'Not provided',
                                  ),
                                ],
                                if (_isEditing) ...[
                                  TextFormField(
                                    controller: _phoneController,
                                    validator: phoneError,
                                    decoration: InputDecoration(
                                      labelText: 'Phone',
                                      prefixIcon: const Icon(
                                        Icons.phone_rounded,
                                        color: AppColors.primary,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      filled: true,
                                      fillColor: Colors.grey.shade50,
                                    ),
                                    keyboardType: TextInputType.phone,
                                  ),
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    controller: _ageController,
                                    validator: ageError,
                                    decoration: InputDecoration(
                                      labelText: 'Age',
                                      prefixIcon: const Icon(
                                        Icons.cake_rounded,
                                        color: AppColors.primary,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      filled: true,
                                      fillColor: Colors.grey.shade50,
                                    ),
                                    keyboardType: TextInputType.number,
                                  ),
                                  const SizedBox(height: 14),
                                  DropdownButtonFormField<String>(
                                    initialValue: _selectedSex,
                                    decoration: InputDecoration(
                                      labelText: 'Gender',
                                      prefixIcon: const Icon(
                                        Icons.person_outline_rounded,
                                        color: AppColors.primary,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      filled: true,
                                      fillColor: Colors.grey.shade50,
                                    ),
                                    isExpanded: true,
                                    items:
                                        {
                                              'Male',
                                              'Female',
                                              'Other',
                                              ?_selectedSex,
                                            }
                                            .map(
                                              (g) => DropdownMenuItem(
                                                value: g,
                                                child: Text(g),
                                              ),
                                            )
                                            .toList(),
                                    onChanged: (v) =>
                                        setState(() => _selectedSex = v),
                                  ),
                                  const SizedBox(height: 20),
                                  const Divider(),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    icon: const Icon(Icons.key),
                                    label: const Text('Change Password'),
                                    onPressed: _isSaving
                                        ? null
                                        : () => showDialog<void>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              scrollable: true,
                                              title: const Text(
                                                'Change Password',
                                              ),
                                              content: const SizedBox(
                                                width: 360,
                                                child: PasswordForm(),
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(ctx),
                                                  child: const Text('Close'),
                                                ),
                                              ],
                                            ),
                                          ),
                                  ),
                                  const SizedBox(height: 12),
                                  const Divider(),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _isSaving
                                              ? null
                                              : () {
                                                  setState(() {
                                                    _isEditing = false;
                                                    _profileImageBytes = null;
                                                    _loadData();
                                                  });
                                                },
                                          style: OutlinedButton.styleFrom(
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 16,
                                            ),
                                            side: const BorderSide(
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          child: const Text(
                                            'Cancel',
                                            style: TextStyle(
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: ElevatedButton(
                                          onPressed: _isSaving ? null : _save,
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.primary,
                                            foregroundColor: Colors.white,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 16,
                                            ),
                                            elevation: 0,
                                          ),
                                          child: _isSaving
                                              ? const SizedBox(
                                                  width: 20,
                                                  height: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: Colors.white,
                                                      ),
                                                )
                                              : const Text('Save Updates'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
  }

  Widget _academicItem(String title, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(title, style: TextStyle(fontSize: 10, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, c) {
          final key = Text(label, style: AppTextStyles.bodySmall);
          final data = Text(
            value.trim().isEmpty ? 'Not provided' : value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Color(0xff101828),
            ),
          );
          if (c.maxWidth < 240 ||
              MediaQuery.textScalerOf(context).scale(14) > 19) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [key, const SizedBox(height: 4), data],
            );
          }
          return Row(
            children: [
              SizedBox(width: 88, child: key),
              Expanded(child: data),
            ],
          );
        },
      ),
    );
  }
}
