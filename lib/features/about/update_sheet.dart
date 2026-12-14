import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/updater.dart';
import '../../core/i18n.dart';

/// "New version": its notes, then download progress and the system installer.
Future<void> showUpdateSheet(BuildContext context, AppRelease release, {String? current}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _UpdateSheet(release: release, current: current),
  );
}

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet({required this.release, this.current});
  final AppRelease release;
  final String? current;

  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  double? _progress;
  String? _message;

  Future<void> _install() async {
    setState(() {
      _progress = 0;
      _message = null;
    });
    try {
      final r = await Updater.install(widget.release, (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted) return;
      setState(() {
        _progress = null;
        _message = r == 'permission'
            ? tr('Autorise JoSport à installer des applications, reviens ici puis touche « Installer ».')
            : null;
      });
    } on Object {
      if (mounted) {
        setState(() {
          _progress = null;
          _message = tr('Téléchargement impossible. Vérifie ta connexion et réessaie.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.release;
    final mb = r.size > 0 ? tr(' · {0} Mo', [decimal(r.size / 1048576, 1)]) : '';
    final busy = _progress != null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.system_update_rounded, color: AppColors.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Nouvelle version'),
                        style: TextStyle(color: AppColors.text, fontSize: 19, fontWeight: FontWeight.w900),
                      ),
                      Text(
                        '${widget.current == null ? '' : '${widget.current} → '}${r.version}$mb',
                        style: const TextStyle(color: AppColors.textDim, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (r.notes.isNotEmpty) ...[
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: Text(r.notes, style: const TextStyle(color: AppColors.text, fontSize: 14, height: 1.45)),
                ),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 14),
              Text(_message!, style: const TextStyle(color: AppColors.yellow, fontSize: 13, height: 1.35)),
            ],
            const SizedBox(height: 18),
            if (busy) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: _progress == 0 ? null : _progress,
                  minHeight: 8,
                  color: AppColors.accent,
                  backgroundColor: AppColors.surface3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('Téléchargement… {0} %', [((_progress ?? 0) * 100).round()]),
                style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
              ),
            ] else
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.bg,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: _install,
                  child: Text(
                    _message == null ? tr('Mettre à jour') : tr('Installer'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            if (!busy)
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(tr('Plus tard'), style: TextStyle(color: AppColors.textDim)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
