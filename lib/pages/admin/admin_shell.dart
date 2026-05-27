

import 'package:dating_app/pages/admin/admin_ml_monitor_panel.dart';
import 'package:dating_app/pages/admin/admin_reports_panel.dart';
import 'package:dating_app/pages/admin/admin_users_panel.dart';
import 'package:dating_app/pages/admin/admin_verification_panel.dart';
import 'package:dating_app/pages/main_navigation_page.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AdminShell extends StatelessWidget {
  const AdminShell({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            const _AdminHeaderBar(),
            Container(
              color: AppColors.surface,
              child: const TabBar(
                indicatorColor: AppColors.brand,
                indicatorWeight: 2.5,
                labelColor: AppColors.textPrimary,
                unselectedLabelColor: AppColors.textSecondary,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                tabs: [
                  Tab(
                    icon: Icon(Icons.verified_user_rounded, size: 18),
                    text: 'Верификация',
                  ),
                  Tab(
                    icon: Icon(Icons.report_rounded, size: 18),
                    text: 'Жалобы',
                  ),
                  Tab(
                    icon: Icon(Icons.people_alt_rounded, size: 18),
                    text: 'Пользователи',
                  ),
                  Tab(
                    icon: Icon(Icons.smart_toy_rounded, size: 18),
                    text: 'ML Мониторинг',
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            const Expanded(
              child: TabBarView(
                physics: NeverScrollableScrollPhysics(),
                children: [
                  AdminVerificationPanel(),
                  AdminReportsPanel(),
                  AdminUsersPanel(),
                  AdminMlMonitorPanel(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminHeaderBar extends StatelessWidget {
  const _AdminHeaderBar();

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Container(
      padding: EdgeInsets.fromLTRB(
          12, 10 + MediaQuery.of(context).padding.top, 6, 10),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        // На узких экранах (<420px) прячем подпись у кнопки и email,
        // оставляем только иконки — иначе вылезают желто-чёрные полосы.
        final compact = constraints.maxWidth < 420;
        return Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: AppColors.brand,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.shield_rounded,
                  color: Colors.white, size: 14),
            ),
            const SizedBox(width: 8),
            const Flexible(
              child: Text(
                'Spark · Admin',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const Spacer(),
            if (!compact && user?.email != null) ...[
              Flexible(
                child: Text(
                  user!.email!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (compact)
              IconButton(
                tooltip: 'Открыть как пользователь',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.swap_horiz_rounded,
                    color: AppColors.textPrimary, size: 20),
                onPressed: () => _openAsUser(context),
              )
            else
              TextButton.icon(
                onPressed: () => _openAsUser(context),
                icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                label: const Text(
                  'Как пользователь',
                  style:
                      TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 6),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            IconButton(
              tooltip: 'Выйти',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.logout_rounded,
                  size: 18, color: AppColors.textSecondary),
              onPressed: () => FirebaseAuth.instance.signOut(),
            ),
          ],
        );
      }),
    );
  }

  void _openAsUser(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const _AdminViewAsUserWrapper(),
      ),
    );
  }
}

class _AdminViewAsUserWrapper extends StatelessWidget {
  const _AdminViewAsUserWrapper();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: const MainNavigationPage(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).pop(),
        backgroundColor: AppColors.brand,
        icon: const Icon(Icons.shield_rounded, color: Colors.white, size: 18),
        label: const Text(
          'Вернуться в Admin',
          style: TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
