

import 'package:dating_app/pages/admin/admin_ml_monitor_panel.dart';
import 'package:dating_app/pages/admin/admin_moderation_panel.dart';
import 'package:dating_app/pages/admin/admin_reports_panel.dart';
import 'package:dating_app/pages/admin/admin_users_panel.dart';
import 'package:dating_app/pages/admin/admin_verification_panel.dart';
import 'package:dating_app/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AdminShell extends StatelessWidget {
  const AdminShell({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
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
                    icon: Icon(Icons.insights_rounded, size: 18),
                    text: 'Мониторинг',
                  ),
                  Tab(
                    icon: Icon(Icons.image_search_rounded, size: 18),
                    text: 'Модерация фото',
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
                  AdminModerationPanel(),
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
}
