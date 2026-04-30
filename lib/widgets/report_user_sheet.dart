
import 'package:dating_app/services/moderation_service.dart';
import 'package:flutter/material.dart';

class ReportPick {
  final ReportReason reason;
  final String? comment;
  const ReportPick({required this.reason, this.comment});
}

class ReportUserSheet extends StatefulWidget {
  const ReportUserSheet({super.key});

  @override
  State<ReportUserSheet> createState() => _ReportUserSheetState();
}

class _ReportUserSheetState extends State<ReportUserSheet> {
  ReportReason _selected = ReportReason.spam;
  final _commentCtrl = TextEditingController();

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: scheme.onSurface.withOpacity(0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Row(
            children: [
              Icon(Icons.flag_rounded, color: scheme.error),
              const SizedBox(width: 8),
              Text(
                'Пожаловаться',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Выберите причину. Жалоба попадёт к модератору.',
            style: TextStyle(
              fontSize: 13.5,
              color: scheme.onSurface.withOpacity(0.65),
            ),
          ),
          const SizedBox(height: 14),
          ...ReportReason.values.map((r) => RadioListTile<ReportReason>(
                value: r,
                groupValue: _selected,
                title: Text(r.displayName),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _selected = v);
                },
                contentPadding: EdgeInsets.zero,
                dense: true,
              )),
          const SizedBox(height: 8),
          TextField(
            controller: _commentCtrl,
            maxLines: 3,
            maxLength: 500,
            decoration: InputDecoration(
              hintText: 'Комментарий (необязательно)',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Отмена'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  ),
                  onPressed: () => Navigator.pop(
                    context,
                    ReportPick(
                      reason: _selected,
                      comment: _commentCtrl.text.trim().isEmpty
                          ? null
                          : _commentCtrl.text.trim(),
                    ),
                  ),
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: const Text('Отправить'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
