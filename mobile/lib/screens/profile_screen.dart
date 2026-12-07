import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/media_picker_service.dart';
import '../services/media_service.dart';
import '../services/session_recovery_service.dart';

import '../services/api_service.dart';
import 'edit_profile_screen.dart';
import 'user_ratings_screen.dart';
import 'moderation/my_reports_screen.dart';
import 'moderation/blocked_users_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<Map<String, dynamic>> _profileFuture;
  bool _mediaBusy = false;

  Future<void> _changePicture(Map<String, dynamic> user) async {
    if (_mediaBusy) return;
    setState(() => _mediaBusy = true);
    try {
      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(sheetContext, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(sheetContext, 'camera'),
              ),
              if ((user['profileImageUrl']?.toString() ?? '').isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Remove picture'),
                  onTap: () => Navigator.pop(sheetContext, 'remove'),
                ),
            ],
          ),
        ),
      );

      if (!mounted || action == null) return;

      String? url;

      if (action == 'remove') {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Remove profile picture?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Remove'),
              ),
            ],
          ),
        );

        if (!mounted || confirmed != true) return;

        await MediaService.deleteProfileImage();
      } else {
        final media = await MediaPickerService.pickImage(
          source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
        );

        if (!mounted || media == null) return;

        url = await MediaService.uploadProfileImage(media);
      }

      if (!mounted) return;

      setState(() {
        _profileFuture = Future.value({...user, 'profileImageUrl': url});
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            action == 'remove'
                ? 'Profile picture removed.'
                : 'Profile picture updated.',
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;

      if (error.statusCode == 401 ||
          error.code == 'EMAIL_VERIFICATION_REQUIRED') {
        await SessionRecoveryService.recover(
          context: context,
          code: error.code ?? 'INVALID_AUTH_TOKEN',
          message: error.message,
        );
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to update profile picture. Please try again.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _mediaBusy = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _profileFuture = ApiService.getCurrentUser();
  }

  String _formatDate(dynamic value) {
    if (value == null) return 'Not available';

    final date = DateTime.tryParse(value.toString());

    if (date == null) return 'Not available';

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  Future<void> _editProfile(Map<String, dynamic> user) async {
    final updatedUser = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (context) => EditProfileScreen(user: user)),
    );

    if (!mounted) return;

    if (updatedUser != null) {
      setState(() {
        _profileFuture = Future.value(updatedUser);
      });
    }
  }

  Future<void> _openMyReports() async {
    if (_mediaBusy) return;

    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const MyReportsScreen()),
    );
  }

  Future<void> _openBlockedUsers() async {
    if (_mediaBusy) return;

    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const BlockedUsersScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_mediaBusy,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8FC),
        appBar: AppBar(
          title: const Text(
            'My Profile',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
        ),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _profileFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: Colors.red,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Unable to load your profile.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () {
                          setState(() {
                            _profileFuture = ApiService.getCurrentUser();
                          });
                        },
                        child: const Text('Try Again'),
                      ),
                    ],
                  ),
                ),
              );
            }

            final user = snapshot.data!;

            final userId = user['id']?.toString() ?? '';

            final fullName = user['fullName']?.toString() ?? 'User';

            final username = user['username']?.toString() ?? '';

            final email = user['email']?.toString() ?? 'Not available';

            final phone = user['phone']?.toString() ?? 'Not provided';

            final role = user['role']?.toString() ?? 'User';

            final emailVerified = user['isEmailVerified'] == true;

            final phoneVerified = user['isPhoneVerified'] == true;

            final createdAt = _formatDate(user['createdAt']);

            return RefreshIndicator(
              onRefresh: () async {
                if (_mediaBusy) return;

                setState(() {
                  _profileFuture = ApiService.getCurrentUser();
                });

                await _profileFuture;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                children: [
                  // Profile header.
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            CircleAvatar(
                              radius: 48,
                              backgroundColor: const Color(0xFFE8EDFF),
                              child: ClipOval(
                                child: SizedBox.square(
                                  dimension: 96,
                                  child:
                                      (user['profileImageUrl']?.toString() ??
                                              '')
                                          .isNotEmpty
                                      ? Image.network(
                                          user['profileImageUrl'].toString(),
                                          fit: BoxFit.cover,
                                          errorBuilder: (
                                            context,
                                            error,
                                            stackTrace,
                                          ) => _avatarInitial(fullName),
                                        )
                                      : _avatarInitial(fullName),
                                ),
                              ),
                            ),
                            if (_mediaBusy) const CircularProgressIndicator(),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: _mediaBusy
                              ? null
                              : () => _changePicture(user),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Change profile picture'),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          fullName,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '@$username',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8EDFF),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            role.toUpperCase(),
                            style: const TextStyle(
                              color: Color(0xFF3157D5),
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Edit Profile button.
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _mediaBusy
                                ? null
                                : () => _editProfile(user),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Edit Profile'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF3157D5),
                              side: const BorderSide(color: Color(0xFF3157D5)),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Collaborator rating summary.
                  if (userId.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    RatingSummaryCard(key: ValueKey(userId), userId: userId),
                  ],

                  const SizedBox(height: 24),

                  // Personal information.
                  const Text(
                    'Personal Information',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  _buildInfoCard(
                    icon: Icons.person_outline,
                    label: 'Full Name',
                    value: fullName,
                  ),

                  _buildInfoCard(
                    icon: Icons.alternate_email,
                    label: 'Username',
                    value: '@$username',
                  ),

                  _buildInfoCard(
                    icon: Icons.email_outlined,
                    label: 'Email Address',
                    value: email,
                  ),

                  _buildInfoCard(
                    icon: Icons.phone_outlined,
                    label: 'Phone Number',
                    value: phone,
                  ),

                  const SizedBox(height: 24),

                  // Account information.
                  const Text(
                    'Account Information',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  _buildStatusCard(
                    icon: Icons.mark_email_read_outlined,
                    label: 'Email Verification',
                    verified: emailVerified,
                  ),

                  _buildStatusCard(
                    icon: Icons.verified_user_outlined,
                    label: 'Phone Verification',
                    verified: phoneVerified,
                  ),

                  _buildInfoCard(
                    icon: Icons.calendar_month_outlined,
                    label: 'Member Since',
                    value: createdAt,
                  ),

                  // Safety and privacy.
                  const SizedBox(height: 24),

                  const Text(
                    'Safety & Privacy',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  _buildNavigationCard(
                    icon: Icons.flag_outlined,
                    title: 'My Reports',
                    subtitle: 'View your reports and their review status',
                    onTap: _openMyReports,
                  ),

                  _buildNavigationCard(
                    icon: Icons.block_outlined,
                    title: 'Blocked Users',
                    subtitle: 'Manage users you have blocked',
                    onTap: _openBlockedUsers,
                  ),

                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _avatarInitial(String fullName) => Center(
    child: Text(
      fullName.isNotEmpty ? fullName[0].toUpperCase() : 'U',
      style: const TextStyle(
        fontSize: 36,
        fontWeight: FontWeight.bold,
        color: Color(0xFF3157D5),
      ),
    ),
  );

  Widget _buildInfoCard({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF3157D5), size: 23),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCard({
    required IconData icon,
    required String label,
    required bool verified,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF3157D5), size: 23),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          Icon(
            verified ? Icons.check_circle : Icons.cancel,
            color: verified ? Colors.green : Colors.orange,
            size: 18,
          ),
          const SizedBox(width: 6),
          Text(
            verified ? 'Verified' : 'Not verified',
            style: TextStyle(
              color: verified ? Colors.green : Colors.orange,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _mediaBusy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8EDFF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: const Color(0xFF3157D5), size: 23),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF172033),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF687386),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
