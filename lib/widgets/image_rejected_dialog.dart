import 'package:flutter/material.dart';

/// Мини-окно с правилами: показывается, когда Cloud Vision забраковал фото.
Future<void> showImageRejectedDialog(
  BuildContext context, {
  String? reason,
}) {
  final scheme = Theme.of(context).colorScheme;
  const rules = [
    'Порнография и откровенный контент',
    'Обнажённое тело и интимные сцены',
    'Сцены насилия и жестокости',
    'Шокирующие и медицинские снимки',
    'Оскорбления, мат и запрещённые жесты на изображении',
    'Чужие фото и контент без разрешения',
  ];

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFFF4D6D).withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.block_rounded,
                color: Color(0xFFFF4D6D), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Фото не принято',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            reason != null
                ? 'Причина: $reason.\n\nНа фото профиля нельзя загружать:'
                : 'Это изображение нарушает правила. Нельзя загружать:',
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: scheme.onSurface.withOpacity(0.75),
            ),
          ),
          const SizedBox(height: 12),
          ...rules.map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.close_rounded,
                      size: 16, color: Color(0xFFFF4D6D)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      r,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.3,
                        color: scheme.onSurface.withOpacity(0.85),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Выберите другое изображение.',
            style: TextStyle(
              fontSize: 13,
              color: scheme.onSurface.withOpacity(0.55),
            ),
          ),
        ],
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Понятно'),
          ),
        ),
      ],
    ),
  );
}
