import '../../../core/utils/debug_log.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:typed_data';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

class ImageUploadService {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImagePicker _imagePicker = ImagePicker();

  // Upload image bytes (works on all platforms including web)
  Future<String?> uploadImageBytes({
    required Uint8List imageBytes,
    required String studentId,
    String folder = 'profile_pictures',
  }) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final type = profileImageType(imageBytes);
      if (uid == null || type == null) return null;
      final fileName = '${DateTime.now().microsecondsSinceEpoch}.$type';
      final ref = _storage.ref().child('$folder/$uid/$fileName');
      final uploadTask = ref.putData(
        imageBytes,
        SettableMetadata(contentType: 'image/$type'),
      );
      final snapshot = await uploadTask;
      final downloadUrl = await snapshot.ref.getDownloadURL();
      return downloadUrl;
    } catch (e) {
      debugLog('Error uploading image: $e');
      return null;
    }
  }

  // Pick image from gallery (returns bytes for web compatibility)
  Future<Uint8List?> pickImageFromGallery() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (image != null) {
        return await image.readAsBytes();
      }
      return null;
    } catch (e) {
      debugLog('Error picking image from gallery: $e');
      return null;
    }
  }

  // Capture image from camera (returns bytes for web compatibility)
  Future<Uint8List?> captureImageFromCamera() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (image != null) {
        return await image.readAsBytes();
      }
      return null;
    } catch (e) {
      debugLog('Error capturing image from camera: $e');
      return null;
    }
  }

  // Delete image from Firebase Storage
  Future<bool> deleteImage(String imageUrl) async {
    try {
      final ref = _storage.refFromURL(imageUrl);
      await ref.delete();
      return true;
    } catch (e) {
      debugLog('Error deleting image: $e');
      return false;
    }
  }

  // Upload profile picture with validation
  Future<String?> uploadProfilePicture({
    required Uint8List imageBytes,
    required String studentId,
  }) async {
    try {
      final downloadUrl = await uploadImageBytes(
        imageBytes: imageBytes,
        studentId: studentId,
        folder: 'profile_pictures',
      );
      return downloadUrl;
    } catch (e) {
      debugLog('Error uploading profile picture: $e');
      rethrow;
    }
  }

  // Get profile image URL for student from Firestore (via photoUrl field)
  // The photoUrl is stored on the student document after upload
}

String? profileImageType(Uint8List bytes) {
  if (bytes.length < 12 || bytes.length > 5 * 1024 * 1024) return null;
  if (bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255) return 'jpeg';
  if (bytes[0] == 137 && String.fromCharCodes(bytes, 1, 4) == 'PNG') {
    return 'png';
  }
  if (String.fromCharCodes(bytes, 0, 4) == 'RIFF' &&
      String.fromCharCodes(bytes, 8, 12) == 'WEBP') {
    return 'webp';
  }
  return null;
}
