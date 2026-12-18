import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_controller.dart';
import '../../core/constants/app_constants.dart';
import '../../data/services/native_bridge.dart';
import '../../shared/widgets/liquid_glass.dart';

class SettingsScreen extends StatefulWidget {
  final AppController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  StorageBreakdown? _storage;

  @override
  void initState() {
    super.initState();
    _loadStorage();
  }

  Future<void> _loadStorage() async {
    try {
      final info = await widget.controller.bridge.getStorageInfo();
      if (mounted) setState(() => _storage = info);
    } catch (_) {}
  }

  String _fmtBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.controller.settings;
    final modelMgr = widget.controller.modelManager;
    final maxThreads = widget.controller.deviceCpuCount.clamp(1, 8);
    final theme = Theme.of(context);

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
                    Text(
                      'Settings',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    const _SectionHeader('Export & Performance'),
                    LiquidGlassSurface(
                      borderRadius: 22,
                      blurSigma: 16,
                      child: Column(
                        children: [
                          ListTile(
                            title: const Text(
                              'Default Output Format',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            trailing: DropdownButton<String>(
                              value: settings.defaultFormat,
                              underline: const SizedBox.shrink(),
                              items: const [
                                DropdownMenuItem(
                                  value: 'png',
                                  child: Text('PNG (Alpha)'),
                                ),
                                DropdownMenuItem(
                                  value: 'jpg',
                                  child: Text('JPG'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  HapticFeedback.selectionClick();
                                  widget.controller.updateSettings(
                                    settings.copyWith(defaultFormat: v),
                                  );
                                }
                              },
                            ),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            title: const Text(
                              'Default JPEG Quality',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Slider(
                              value: settings.defaultQuality.toDouble(),
                              min: 50,
                              max: 100,
                              divisions: 10,
                              label: '${settings.defaultQuality}%',
                              onChanged: (v) =>
                                  widget.controller.updateSettings(
                                settings.copyWith(defaultQuality: v.round()),
                              ),
                            ),
                            trailing: Text(
                              '${settings.defaultQuality}%',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            title: const Text(
                              'CPU Inference Threads',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Slider(
                              value: settings.cpuThreads
                                  .clamp(1, maxThreads)
                                  .toDouble(),
                              min: 1,
                              max: maxThreads.toDouble(),
                              divisions: maxThreads > 1 ? maxThreads - 1 : 1,
                              label: '${settings.cpuThreads}',
                              onChanged: (v) =>
                                  widget.controller.updateSettings(
                                settings.copyWith(cpuThreads: v.round()),
                              ),
                            ),
                            trailing: Text(
                              '${settings.cpuThreads}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const _SectionHeader('AI Model & Storage'),
                    LiquidGlassSurface(
                      borderRadius: 22,
                      blurSigma: 16,
                      child: Column(
                        children: [
                          ListTile(
                            title: const Text(
                              AppConstants.modelName,
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              modelMgr.isInstalled
                                  ? 'Installed (${modelMgr.installedVersion})'
                                  : 'Not installed',
                            ),
                            trailing: modelMgr.isInstalled
                                ? TextButton(
                                    onPressed: () async {
                                      await modelMgr.removeModel();
                                      await _loadStorage();
                                    },
                                    child: const Text('Remove'),
                                  )
                                : null,
                          ),
                          if (_storage != null) ...[
                            const Divider(height: 1),
                            ListTile(
                              title: const Text(
                                'Storage Usage',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                'Model: ${_fmtBytes(_storage!.modelsBytes)} • '
                                'Projects: ${_fmtBytes(_storage!.projectsBytes)} • '
                                'Temp: ${_fmtBytes(_storage!.tempBytes)}\n'
                                'Free space: ${_fmtBytes(_storage!.availableBytes)}',
                              ),
                            ),
                          ],
                          const Divider(height: 1),
                          ListTile(
                            title: const Text(
                              'Clear Temporary Files',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            trailing: const Icon(Icons.cleaning_services_outlined),
                            onTap: () async {
                              HapticFeedback.lightImpact();
                              final freed = await widget.controller.bridge
                                  .clearTempFiles();
                              await _loadStorage();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Freed ${_fmtBytes(freed)}'),
                                  ),
                                );
                              }
                            },
                          ),
                          const Divider(height: 1),
                          ListTile(
                            title: const Text(
                              'Clear Edit History',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            trailing: const Icon(Icons.delete_sweep_outlined),
                            onTap: () async {
                              HapticFeedback.lightImpact();
                              await widget.controller.clearHistory();
                              await _loadStorage();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Edit history cleared'),
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const _SectionHeader('Privacy & About'),
                    LiquidGlassSurface(
                      borderRadius: 22,
                      blurSigma: 16,
                      child: Column(
                        children: [
                          const ListTile(
                            leading: Icon(Icons.lock_outline_rounded),
                            title: Text(
                              '100% Local & Private',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              'No accounts, no analytics, no cloud uploads. Network is used only for downloading the official BEN3 model from Hugging Face.',
                            ),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.description_outlined),
                            title: const Text(
                              'Open-Source Licenses',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: const Text(
                              'BEN3 (PramaLLC, MIT subject to third-party DINOv3 terms), ONNX Runtime (MIT), Flutter & packages',
                            ),
                            onTap: () => showLicensePage(
                              context: context,
                              applicationName: AppConstants.appName,
                              applicationVersion: '1.0.0',
                              applicationLegalese:
                                  '${AppConstants.creatorCredit}\n\nPowered by PramaLLC/BEN3 (MIT License, subject to Meta DINOv3 and third-party terms).',
                            ),
                          ),
                          const Divider(height: 1),
                          const ListTile(
                            leading: Icon(Icons.info_outline_rounded),
                            title: Text(
                              'About CUTORA',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              '${AppConstants.creatorCredit}\nPersonal, non-commercial offline AI background remover.',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              letterSpacing: 1.0,
              fontWeight: FontWeight.w800,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }
}
