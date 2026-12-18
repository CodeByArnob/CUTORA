import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/app_controller.dart';
import '../../core/constants/app_constants.dart';
import '../../data/models/edit_project.dart';
import '../../shared/widgets/checkerboard_painter.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/model_download_motion_card.dart';
import '../background_removal/processing_screen.dart';
import '../editor/editor_screen.dart';
import '../export/export_screen.dart';
import '../history/history_screen.dart';
import '../settings/settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppController controller;

  const HomeScreen({super.key, required this.controller});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ImagePicker _picker = ImagePicker();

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

  Future<void> _pickAndProcess() async {
    HapticFeedback.mediumImpact();
    final modelMgr = widget.controller.modelManager;
    if (!modelMgr.isInstalled) {
      _showSnack(
        'Install the BEN3 engine first to remove backgrounds offline.',
        isError: true,
      );
      return;
    }

    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: true,
      );
      if (picked == null || !mounted) return;

      final project = await Navigator.of(context).push<EditProject>(
        MaterialPageRoute(
          builder: (_) => ProcessingScreen(
            controller: widget.controller,
            imagePath: picked.path,
          ),
        ),
      );

      if (project != null && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EditorScreen(
              controller: widget.controller,
              project: project,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        _showSnack('Could not open image: $e', isError: true);
      }
    }
  }

  void _openProject(EditProject project) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditorScreen(
          controller: widget.controller,
          project: project,
        ),
      ),
    );
  }

  Future<void> _confirmDeleteProject(EditProject project) async {
    HapticFeedback.mediumImpact();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Edit?'),
        content: const Text(
          'This will permanently remove this edited project from your device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.deleteProject(project.id);
      if (mounted) {
        _showSnack('Project deleted');
      }
    }
  }

  void _showSnack(String text, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final modelMgr = widget.controller.modelManager;
    final projects = widget.controller.recentProjects;

    return Scaffold(
      body: LiquidAmbientBackdrop(
        child: SafeArea(
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              // Floating Liquid Glass Header Bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.28),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.auto_awesome_rounded,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppConstants.appName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                          Text(
                            'On-Device AI Studio',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      LiquidGlassIconButton(
                        tooltip: 'Edit History',
                        icon: Icons.history_rounded,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                HistoryScreen(controller: widget.controller),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      LiquidGlassIconButton(
                        tooltip: 'Settings',
                        icon: Icons.tune_rounded,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                SettingsScreen(controller: widget.controller),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Editorial Studio Hero Composition
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: LiquidGlassSurface(
                    borderRadius: 28,
                    blurSigma: 20,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                modelMgr.isInstalled
                                    ? Icons.offline_bolt_rounded
                                    : Icons.memory_rounded,
                                size: 14,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                modelMgr.isInstalled
                                    ? 'OFFLINE READY • BEN3'
                                    : 'BEN3 ENGINE',
                                style: TextStyle(
                                  color: scheme.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Studio Cutouts.\nZero Cloud.',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            height: 1.12,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Powered exclusively by PramaLLC BEN3 at 1024×1024. Preserves fine hair, fur, and intricate outlines locally on your device.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 22),
                        _HeroPrimaryButton(
                          isLight: theme.brightness == Brightness.light,
                          onPressed: _pickAndProcess,
                        ),
                        const SizedBox(height: 10),
                        _HeroSecondaryButton(
                          isLight: theme.brightness == Brightness.light,
                          onPressed: _pickAndProcess,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Liquid Glass Motion-Graphics Model Card
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: ModelDownloadMotionCard(modelManager: modelMgr),
                ),
              ),

              // Editorial Recent Edits Header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 26, 20, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Recent Edits',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (projects.isNotEmpty)
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  HistoryScreen(controller: widget.controller),
                            ),
                          ),
                          child: const Text(
                            'See All',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              if (projects.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                    child: LiquidGlassSurface(
                      borderRadius: 24,
                      blurSigma: 16,
                      padding: const EdgeInsets.symmetric(
                        vertical: 38,
                        horizontal: 24,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.photo_filter_outlined,
                            size: 38,
                            color: scheme.primary.withValues(alpha: 0.7),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No Edits Yet',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Pick any photo to generate a precision cutout or custom background composite.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: 0.88,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final project = projects[index];
                        return _RecentProjectCard(
                          project: project,
                          onTap: () => _openProject(project),
                          onDelete: () => _confirmDeleteProject(project),
                          onExport: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ExportScreen(
                                controller: widget.controller,
                                project: project,
                              ),
                            ),
                          ),
                        );
                      },
                      childCount: projects.length.clamp(0, 6),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroPrimaryButton extends StatelessWidget {
  final bool isLight;
  final VoidCallback onPressed;

  const _HeroPrimaryButton({
    required this.isLight,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: isLight
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF087CFF).withValues(alpha: 0.28),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            )
          : null,
      child: FilledButton.icon(
        style: isLight
            ? FilledButton.styleFrom(
                backgroundColor: const Color(0xFF087CFF),
                foregroundColor: Colors.white,
                iconColor: Colors.white,
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              )
            : null,
        onPressed: onPressed,
        icon: const Icon(Icons.layers_clear_rounded),
        label: const Text('Remove Background'),
      ),
    );
  }
}

class _HeroSecondaryButton extends StatelessWidget {
  final bool isLight;
  final VoidCallback onPressed;

  const _HeroSecondaryButton({
    required this.isLight,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: isLight
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0D1B3E).withValues(alpha: 0.06),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            )
          : null,
      child: OutlinedButton.icon(
        style: isLight
            ? OutlinedButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.92),
                foregroundColor: const Color(0xFF0D1117),
                iconColor: const Color(0xFF0D1117),
                side: const BorderSide(color: Color(0xFFD0D8E4), width: 1.1),
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              )
            : null,
        onPressed: onPressed,
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Choose from Photos'),
      ),
    );
  }
}

class _RecentProjectCard extends StatelessWidget {
  final EditProject project;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onExport;

  const _RecentProjectCard({
    required this.project,
    required this.onTap,
    required this.onDelete,
    required this.onExport,
  });

  Widget _buildThumbnailBg() {
    final bg = project.background;
    switch (bg.type) {
      case BackgroundType.solid:
        return ColoredBox(color: Color(bg.solidColor));
      case BackgroundType.gradient:
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: bg.gradientRadial
                ? RadialGradient(
                    colors: [
                      Color(bg.gradientColors[0]),
                      Color(bg.gradientColors.last),
                    ],
                  )
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(bg.gradientColors[0]),
                      Color(bg.gradientColors.last),
                    ],
                  ),
          ),
        );
      case BackgroundType.image:
        if (bg.bgImagePath != null && File(bg.bgImagePath!).existsSync()) {
          return Image.file(File(bg.bgImagePath!), fit: BoxFit.cover);
        }
        return const CheckerboardBackground(cellSize: 10);
      case BackgroundType.transparent:
        return const CheckerboardBackground(cellSize: 10);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LiquidSpringTap(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: LiquidGlassSurface(
        borderRadius: 22,
        blurSigma: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildThumbnailBg(),
                  Image.file(
                    File(project.foregroundPath),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(Icons.broken_image_outlined),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: LiquidGlassIconButton(
                      tooltip: 'Delete edit',
                      icon: Icons.delete_outline_rounded,
                      onPressed: onDelete,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${project.width} × ${project.height}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    iconSize: 18,
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      color: scheme.onSurface,
                    ),
                    onSelected: (value) {
                      if (value == 'edit') {
                        onTap();
                      } else if (value == 'export') {
                        onExport();
                      } else if (value == 'delete') {
                        onDelete();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text('Customize & Edit'),
                      ),
                      PopupMenuItem(
                        value: 'export',
                        child: Text('Export'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
