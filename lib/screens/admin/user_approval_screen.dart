// P-8.2 – Birleşik kullanıcı yönetimi ekranına (Onay Bekleyenler filtresiyle) yönlendirme
import 'package:flutter/material.dart';

import 'user_management_screen.dart';

class UserApprovalScreen extends StatelessWidget {
  const UserApprovalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const UserManagementScreen(initialPendingFilter: true);
  }
}