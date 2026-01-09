import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:supabase_flutter/supabase_flutter.dart';

class UserService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// Sync Firebase user to Supabase user table
  Future<void> syncFirebaseUserToSupabase(firebase_auth.User firebaseUser) async {
    try {
      // Check if user already exists in Supabase
      final existingUser = await _supabase
          .from('users')
          .select()
          .eq('firebase_uid', firebaseUser.uid)
          .maybeSingle();

      final userData = {
        'firebase_uid': firebaseUser.uid,
        'email': firebaseUser.email,
        'display_name': firebaseUser.displayName ?? '',
        'photo_url': firebaseUser.photoURL ?? '',
        'phone': firebaseUser.phoneNumber ?? '',
        'email_verified': firebaseUser.emailVerified,
        'last_sign_in': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      if (existingUser == null) {
        // Create new user
        userData['created_at'] = DateTime.now().toIso8601String();
        await _supabase.from('users').insert(userData);
      } else {
        // Update existing user
        await _supabase
            .from('users')
            .update(userData)
            .eq('firebase_uid', firebaseUser.uid);
      }
    } catch (e) {
      throw 'Error syncing user to Supabase: $e';
    }
  }

  /// Get user profile from Supabase
  Future<Map<String, dynamic>?> getUserProfile(String firebaseUid) async {
    try {
      final user = await _supabase
          .from('users')
          .select()
          .eq('firebase_uid', firebaseUid)
          .maybeSingle();
      return user;
    } catch (e) {
      throw 'Error fetching user profile: $e';
    }
  }

  /// Update user profile
  Future<void> updateUserProfile({
    required String firebaseUid,
    String? displayName,
    String? phone,
    String? photoUrl,
  }) async {
    try {
      final updates = <String, dynamic>{
        'updated_at': DateTime.now().toIso8601String(),
      };

      // Always update if provided (including empty strings)
      if (displayName != null) {
        updates['display_name'] = displayName;
      }
      if (phone != null) {
        updates['phone'] = phone.isEmpty ? '' : phone;
      }
      if (photoUrl != null) {
        updates['photo_url'] = photoUrl;
      }

      // Check if user exists first
      final existingUser = await _supabase
          .from('users')
          .select()
          .eq('firebase_uid', firebaseUid)
          .maybeSingle();

      if (existingUser == null) {
        throw 'User not found in Supabase. Please sign in again.';
      }

      // Update the user profile
      final response = await _supabase
          .from('users')
          .update(updates)
          .eq('firebase_uid', firebaseUid)
          .select();

      if (response.isEmpty) {
        throw 'Failed to update profile. No rows were updated.';
      }
    } catch (e) {
      throw 'Error updating user profile: $e';
    }
  }

  /// Delete user from Supabase
  Future<void> deleteUser(String firebaseUid) async {
    try {
      await _supabase
          .from('users')
          .delete()
          .eq('firebase_uid', firebaseUid);
    } catch (e) {
      throw 'Error deleting user: $e';
    }
  }
}

