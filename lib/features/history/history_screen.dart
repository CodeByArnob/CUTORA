import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_controller.dart';
import '../../data/models/edit_project.dart';
import '../../shared/widgets/checkerboard_painter.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../editor/editor_screen.dart';

class HistoryScreen extends StatefulWidget {
  final AppController controller;

  const HistoryScreen({super.key, required this.controller});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _confirmClearAll() async {
    HapticFeedback.mediumImpact();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Edit History?'),
        content: const Text(
          'This removes all saved cutout projects from local device storage.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.clearHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final projects = widget.controller.recentProjects;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: LiquidAmbientBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    LiquidGlassIconButton(
                      tooltip: 'Back',
                      icon: Icons.arrow_back_ios_new_rounded,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Edit History',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    if (projects.isNotEmpty)
                      TextButton(
                        onPressed: _confirmClearAll,
                        child: const Text(
                          'Clear All',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: projects.isEmpty
                    ? Center(
                        child: LiquidGlassSurface(
                          borderRadius: 24,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 24,
                          ),
                          child: Text(
                            'No saved projects yet.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                        physics: const BouncingScrollPhysics(),
                        itemCount: projects.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, idx) {
                          final project = projects[idx];
                          return _HistoryTile(
                            project: project,
                            onOpen: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => EditorScreen(
                                  controller: widget.controller,
                                  project: project,
                                ),
                              ),
                            ),
                            onDelete: () {
                              HapticFeedback.lightImpact();
                              widget.controller.deleteProject(project.id);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final EditProject project;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  const _HistoryTile({
    required this.project,
    required this.onOpen,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = project.createdAt.toLocal().toString().substring(0, 16);

    return LiquidSpringTap(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(22),
      child: LiquidGlassSurface(
        borderRadius: 22,
        blurSigma: 16,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 68,
                height: 68,
                child: CheckerboardBackground(
                  cellSize: 8,
                  child: Image.file(
                    File(project.foregroundPath),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${project.width} × ${project.height} px',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$date • ${(project.inferenceMs / 1000).toStringAsFixed(1)}s',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            LiquidGlassIconButton(
              tooltip: 'Delete project',
              icon: Icons.delete_outline_rounded,
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
